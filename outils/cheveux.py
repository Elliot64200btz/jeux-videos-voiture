"""Cheveux, barbes, sourcils et cils des personnages : de vraies mèches, en rubans fins plantés dans la peau.

Chaque mèche part d'une racine, suit le sens de la coiffure (épi, raie, queue de cheval…), retombe sous son poids et ne
traverse ni la tête ni les épaules. Elle devient un ruban de quelques facettes, habillé par la planche de mèches
(textures/meches.png). Un fichier par coiffure, chargé seulement quand on s'en sert : cheveux/<sexe>_<coiffure>.glb, avec
« pres » (de tout près), « moyen » (quelques mètres), « plus » (mèches en plus pour les images les plus belles) et
« ombre » (volume simple qui porte l'ombre).

Usage : python3 cheveux.py <dossier des personnages (male.glb, female.glb, textures)> [--only male:short02] [--planche]
"""
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

COLUMNS = 16                                  # mèches différentes sur la planche
DENSE, MEDIUM, LIGHT, FLY, EDGE, CURL, BRISTLE, LASH = (0, 1, 2, 3), (4, 5, 6), (7, 8), (9, 10), (11,), (12, 13), (14,), (15,)
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
dot = lambda a, b: (a * b).sum(-1, keepdims=True)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def log(*a):
    print("[cheveux]", *a, flush=True)


# ---------------------------------------------------------------------------
# Lecture et écriture des modèles
# ---------------------------------------------------------------------------
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Model:
    """Un personnage fabriqué par make_people.py."""

    def __init__(self, path):
        raw = open(path, "rb").read()
        n = struct.unpack_from("<I", raw, 12)[0]
        self.doc = json.loads(raw[20:20 + n])
        self.blob = raw[28 + n:]
        self.nodes = {q["name"]: q["mesh"] for q in self.doc["nodes"] if "mesh" in q}

    def read(self, i):
        a = self.doc["accessors"][i]
        t, k = np.dtype(TYPES[a["componentType"]]), WIDTH[a["type"]]
        out = np.zeros((a["count"], k), t)
        if "bufferView" in a:
            v = self.doc["bufferViews"][a["bufferView"]]
            out = np.frombuffer(self.blob, t, a["count"] * k, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, k).copy()
        if "sparse" in a:
            s = a["sparse"]
            v = self.doc["bufferViews"][s["indices"]["bufferView"]]
            where = np.frombuffer(self.blob, np.dtype(TYPES[s["indices"]["componentType"]]), s["count"], v.get("byteOffset", 0) + s["indices"].get("byteOffset", 0))
            v = self.doc["bufferViews"][s["values"]["bufferView"]]
            out[where] = np.frombuffer(self.blob, t, s["count"] * k, v.get("byteOffset", 0) + s["values"].get("byteOffset", 0)).reshape(-1, k)
        if a.get("normalized"):
            out = out.astype(np.float32) / np.iinfo(t).max
        return out

    def mesh(self, name):
        m = self.doc["meshes"][self.nodes[name]]
        names = m.get("extras", {}).get("targetNames", [])
        parts, base = [], 0
        for p in m["primitives"]:
            a = p["attributes"]
            q = {"X": self.read(a["POSITION"]).astype(np.float64), "N": self.read(a["NORMAL"]).astype(np.float64), "UV": self.read(a["TEXCOORD_0"]),
                 "T": self.read(p["indices"]).reshape(-1, 3).astype(np.int64) + base}
            q["M"] = {names[i]: self.read(t["POSITION"]).astype(np.float64) for i, t in enumerate(p.get("targets", []))}
            parts.append(q)
            base += len(q["X"])
        out = {k: np.concatenate([p[k] for p in parts]) for k in ("X", "N", "UV", "T")}
        out["M"] = {k: np.concatenate([p["M"][k] for p in parts]) for k in parts[0]["M"]}
        return out


def write_model(path, source, meshes):
    """Écrit des maillages accrochés au même squelette que le personnage. « meshes » : nom -> tableaux."""
    doc = source.doc
    chunks, views, accessors = [], [], []
    size = 0

    def store(a, kind, target=None, bounds=False, normalized=False):
        nonlocal size
        a = np.ascontiguousarray(a)
        code = {np.dtype(v): k for k, v in TYPES.items()}[a.dtype]
        data = a.tobytes()
        view = {"buffer": 0, "byteOffset": size, "byteLength": len(data)}
        if target:
            view["target"] = target
        views.append(view)
        chunks.append(data + b"\0" * (-len(data) % 4))
        size += len(chunks[-1])
        entry = {"bufferView": len(views) - 1, "componentType": code, "count": len(a), "type": kind}
        if bounds:
            entry["min"], entry["max"] = a.min(0).tolist(), a.max(0).tolist()
        if normalized:
            entry["normalized"] = True
        accessors.append(entry)
        return len(accessors) - 1

    skin = doc["skins"][0]
    keep = [i for i, q in enumerate(doc["nodes"]) if "mesh" not in q]
    index = {old: new for new, old in enumerate(keep)}
    nodes = []
    for old in keep:
        q = {k: v for k, v in doc["nodes"][old].items() if k in ("name", "translation", "rotation", "scale", "matrix")}
        kids = [index[c] for c in doc["nodes"][old].get("children", []) if c in index]
        if kids:
            q["children"] = kids
        nodes.append(q)
    root = index[doc["scenes"][doc.get("scene", 0)]["nodes"][0]]
    out_meshes, materials = [], []
    for name, m in meshes.items():
        a = {"POSITION": store(m["X"].astype(np.float32), "VEC3", 34962, True), "NORMAL": store(m["N"].astype(np.float32), "VEC3", 34962),
             "TEXCOORD_0": store(m["UV"].astype(np.float32), "VEC2", 34962), "JOINTS_0": store(m["J"].astype(np.uint8), "VEC4", 34962),
             "WEIGHTS_0": store(m["W"].astype(np.float32), "VEC4", 34962)}
        if "TAN" in m:
            a["TANGENT"] = store(m["TAN"].astype(np.float32), "VEC4", 34962)
        if "C" in m:
            a["COLOR_0"] = store((np.clip(m["C"], 0, 1) * 255 + 0.5).astype(np.uint8), "VEC4", 34962, normalized=True)
        prim = {"attributes": a, "indices": store(m["T"].astype(np.uint32).ravel()[:, None], "SCALAR", 34963), "material": len(materials)}
        materials.append({"name": m.get("role", "hair"), "doubleSided": True})
        mesh = {"name": name, "primitives": [prim]}
        if m.get("M"):
            prim["targets"] = [{"POSITION": store(d.astype(np.float32), "VEC3", None, True)} for d in m["M"].values()]
            mesh["extras"] = {"targetNames": list(m["M"])}
            mesh["weights"] = [0.0] * len(m["M"])
        out_meshes.append(mesh)
        nodes.append({"name": name, "mesh": len(out_meshes) - 1, "skin": 0})
        nodes[root].setdefault("children", []).append(len(nodes) - 1)
    binds = store(source.read(skin["inverseBindMatrices"]).astype(np.float32), "MAT4")
    out = {"asset": {"version": "2.0", "generator": "cheveux.py"}, "scene": 0, "scenes": [{"nodes": [root]}], "nodes": nodes, "meshes": out_meshes,
           "materials": materials, "skins": [{"inverseBindMatrices": binds, "joints": [index[j] for j in skin["joints"]], "name": skin.get("name", "Armature")}],
           "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": size}]}
    text = json.dumps(out, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob = b"".join(chunks)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob)) + struct.pack("<II", len(text), 0x4E4F534A) + text
                + struct.pack("<II", len(blob), 0x004E4942) + blob)


# ---------------------------------------------------------------------------
# La tête
# ---------------------------------------------------------------------------
class Head:
    def __init__(self, folder, gender, seed=5):
        self.gender = gender
        self.model = Model(f"{folder}/{gender}.glb")
        b = self.model.mesh("body")
        self.X, self.N, self.T, self.UV, self.M = b["X"], unit(b["N"]), b["T"], b["UV"], b["M"]
        names = [self.model.doc["nodes"][j]["name"] for j in self.model.doc["skins"][0]["joints"]]
        self.bone = {n: i for i, n in enumerate(names)}
        eyes = self.model.mesh("eyes")["X"]
        self.eye = eyes[eyes[:, 0] > 0].mean(0)
        top = self.X[:, 1].max()
        skull = self.X[self.X[:, 1] > self.eye[1] + 0.03]
        self.C = np.array([0.0, self.eye[1] + 0.030, (skull[:, 2].min() + skull[:, 2].max()) / 2])
        self.top = top
        # le cuir chevelu, et la barbe, se lisent sur les poils peints par make_people.py
        self.scalp = self.sample(f"{folder}/textures/poils_{gender}_ras.png", 5.0)
        self.chin = self.X[(np.abs(self.X[:, 0]) < 0.008) & (self.X[:, 1] > self.eye[1] - 0.16) & (self.X[:, 2] > self.C[2] + 0.02)][:, 1].min()
        # surface de contact : la peau, un peu plus loin sur les épaules où il y a un vêtement
        rng = np.random.default_rng(seed)
        high = self.X[self.T][:, :, 1].min(1) > top - 0.75
        arms = np.abs(self.X[self.T][:, :, 0]).max(1) > 0.30
        P, n, _, _ = self.scatter(np.nonzero(high & ~arms)[0], 60000, rng)
        soft = cKDTree(P)
        _, near = soft.query(P, k=220, workers=4)
        n = unit(n[near].mean(1))
        cloth = smooth(self.chin - 0.045, self.chin - 0.10, P[:, 1])[:, None]
        self.P, self.n = P + n * cloth * 0.017, n
        self.tree = cKDTree(self.P)
        # la tête seule, lissée : repère pour le sens de coiffage (sans les oreilles ni le nez)
        self.vertex = cKDTree(self.X)

    def sample(self, path, blur=0.0, channel=0):
        """Valeur d'une image de la tête en chaque point de la peau (0 hors de la tête)."""
        a = np.asarray(Image.open(path).convert("RGB"), np.float32)[..., channel] / 255.0
        if blur:
            a = gaussian_filter(a, blur)
        h, w = a.shape
        inside = self.UV[:, 0] < 0.375
        v = map_coordinates(a, [np.clip(self.UV[:, 1], 0, 1) * h - 0.5, np.clip(self.UV[:, 0] / 0.375, 0, 1) * w - 0.5], order=1, mode="nearest")
        return np.where(inside, v, 0.0)

    def scatter(self, faces, count, rng, weight=None):
        """Points au hasard sur la peau : position, normale, face, poids des sommets."""
        t = self.T[faces]
        a, b, c = (self.X[t[:, k]] for k in range(3))
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
        if weight is not None:
            area = area * weight[faces]
        pick = rng.choice(len(faces), count, p=area / area.sum())
        r1, r2 = np.sqrt(rng.random(count)), rng.random(count)
        w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
        t = t[pick]
        P = (self.X[t] * w[..., None]).sum(1)
        return P, unit((self.N[t] * w[..., None]).sum(1)), faces[pick], w

    def spread(self, mask, count, rng, uneven=None, over=7):
        """Racines réparties régulièrement là où « mask » (par point de peau) est fort."""
        level = mask[self.T].mean(1)
        faces = np.nonzero((level > 0.02) & (self.X[self.T][:, :, 1].min(1) > self.chin - 0.13))[0]
        weight = np.zeros(len(self.T))
        weight[faces] = np.clip(level[faces], 0, 1)
        P, n, f, w = self.scatter(faces, count * over, rng, weight)
        area = (np.linalg.norm(np.cross(self.X[self.T[faces, 1]] - self.X[self.T[faces, 0]], self.X[self.T[faces, 2]] - self.X[self.T[faces, 0]]), axis=1) / 2
                * np.clip(level[faces] * 1.4, 0, 1)).sum()
        gap = 0.72 * math.sqrt(area / count)
        want = np.full(len(P), gap) if uneven is None else gap * uneven(P)
        cell = {}
        kept = []
        key = np.floor(P / (gap * 1.5)).astype(int)
        for i in range(len(P)):
            k = tuple(key[i])
            free = True
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for j in cell.get((k[0] + dx, k[1] + dy, k[2] + dz), ()):
                            if ((P[i] - P[j]) ** 2).sum() < want[i] ** 2:
                                free = False
                                break
                        if not free:
                            break
                    if not free:
                        break
                if not free:
                    break
            if free:
                cell.setdefault(k, []).append(i)
                kept.append(i)
                if len(kept) >= count:
                    break
        kept = np.array(kept)
        return P[kept], n[kept], f[kept], w[kept]

    def near(self, P):
        """Distance signée à la peau (ou au vêtement), et normale lissée."""
        d, i = self.tree.query(P, k=4, workers=4)
        w = 1.0 / (d + 1e-4)
        w /= w.sum(1, keepdims=True)
        n = unit((self.n[i] * w[..., None]).sum(1))
        foot = (self.P[i] * w[..., None]).sum(1)
        return dot(P - foot, n)[:, 0], n

    def follow(self, X, names=None, least=0.0008):
        """Déplacement de chaque point avec les curseurs du visage : celui de la peau la plus proche, et de moins en moins loin d'elle."""
        d, i = self.vertex.query(X, k=6, workers=4)
        w = 1.0 / (d + 0.002) ** 2
        w = w / w.sum(1, keepdims=True)
        out = {}
        for name, move in self.M.items():
            if names is not None and name not in names:
                continue
            m = (move[i] * w[..., None]).sum(1) * np.clip(1.25 - d[:, :1] / 0.12, 0, 1)
            if np.abs(m).max() > least:
                out[name] = m
        return out


# ---------------------------------------------------------------------------
# Les coiffures
# ---------------------------------------------------------------------------
def around(u, pole):
    """Direction, sur une boule, qui s'éloigne de « pole »."""
    return unit(u * dot(u, pole) - pole)


class Style:
    """Une coiffure : où ça pousse, dans quel sens, de quelle longueur, à quelle hauteur."""
    count = 1100
    width = (0.0085, 0.013)
    segments = 5
    steps = 22
    gravity = 0.0
    stiff = 0.42
    lift = (14.0, 40.0)                       # angle de sortie du crâne, dessous et dessus
    clump = 0.45
    clumps = 130
    frizz = 0.10
    wave = 0.0
    wave_len = 0.05
    fly = 0.05
    dense = 0.55                              # part de mèches épaisses
    curl = False
    roll = 24.0
    tight = 1.0                               # facettes plus serrées près de la racine (cheveux longs)

    def __init__(self, head):
        self.h = head
        self.rng = np.random.default_rng(11)

    def rel(self, P):
        return P - self.h.C

    def flow(self, P, n):
        whorl = unit(np.array([0.10, 0.80, -0.62]))
        u = unit(self.rel(P))
        f = around(u, whorl)
        turn = 1.0 * np.exp(-(np.arccos(np.clip(u @ whorl, -1, 1)) / 0.42) ** 2)[:, None]
        return f * np.cos(turn) + np.cross(u, f) * np.sin(turn)

    def length(self, P):
        return np.full(len(P), 0.04)

    def height(self, P):
        return np.full(len(P), 0.012)

    def mask(self):
        return self.h.scalp

    def uneven(self, P):
        """Écart entre les racines : moins de 1, plus serrées."""
        return np.ones(len(P))

    def coords(self, P):
        """Haut du crâne (1) ou côtés (0), devant (1) ou derrière (0), distance à la lisière."""
        r = self.rel(P)
        return smooth(0.035, 0.085, r[:, 1]), smooth(-0.03, 0.07, r[:, 2])


def grow(style, P, n, layer, rng, extra=0.0):
    """Fait pousser les mèches. Renvoie (nombre, pas + 1, 3)."""
    h = style.h
    L = style.length(P) * rng.uniform(0.80, 1.12, len(P)) * (1 + extra)
    H = style.height(P) * (0.10 + 0.90 * layer) * (1 + extra * 2.0)
    out = np.radians(style.lift[0] + (style.lift[1] - style.lift[0]) * layer * rng.uniform(0.7, 1.15, len(P)))[:, None]
    f = unit(style.flow(P, n) - n * dot(style.flow(P, n), n))
    # chaque touffe part un peu de travers
    way = rng.normal(0, 1, (len(P), 1)) * style.frizz
    f = unit(f * np.cos(way) + np.cross(n, f) * np.sin(way))
    D = unit(n * np.sin(out) + f * np.cos(out))
    X = P + n * 0.0004
    pts = [X]
    ds = (L / style.steps)[:, None]
    seed = rng.random((len(P), 3)) * 40
    for k in range(style.steps):
        s = (k + 1) / style.steps
        d, m = h.near(X)
        f = style.flow(X, m)
        f = f - m * dot(f, m)
        f = f + np.cross(m, f) * (np.sin(seed[:, :1] + s * 5.0) * style.frizz * 0.8)
        up = np.clip((H * smooth(0.0, 0.45, s) - d) / 0.012, -1.6, 1.6)[:, None]
        want = unit(f + m * up * 0.55 + np.array([0, -1.0, 0]) * style.gravity * s)
        D = unit(D + (want - D) * style.stiff * (0.35 + 0.65 * s))
        X = X + D * ds
        d, m = h.near(X)
        low = 0.0012 + 0.0035 * layer * s
        X = X + m * np.maximum(low - d, 0)[:, None]
        pts.append(X)
    S = np.stack(pts, 1)
    if style.wave > 0:
        S = ripple(S, style.wave, style.wave_len, L, rng)
    return S


def ripple(S, amount, period, L, rng):
    """Ondulation : plus forte vers les pointes, décalée d'une mèche à l'autre."""
    t = unit(np.gradient(S, axis=1))
    side = unit(np.cross(t, np.array([0.13, 1.0, 0.21])))
    other = np.cross(t, side)
    s = np.linspace(0, 1, S.shape[1])[None, :] * L[:, None]
    phase = rng.normal(0, 0.9, (len(S), 1)) + (S[:, :1, 0] + S[:, :1, 2]) * 30.0
    a = (2 * math.pi * s / period + phase)
    grow_ = smooth(0.0, 0.35, np.linspace(0, 1, S.shape[1]))[None, :, None]
    return S + (side * np.sin(a)[..., None] + other * np.cos(a)[..., None] * 0.6) * amount * grow_


def gather(S, roots, count, amount, rng):
    """Les mèches voisines se rejoignent vers les pointes."""
    if amount <= 0 or len(S) < count * 2:
        return S
    guide = rng.choice(len(S), count, replace=False)
    _, who = cKDTree(roots[guide]).query(roots)
    pull = (smooth(0.15, 1.0, np.linspace(0, 1, S.shape[1])) * amount)[None, :, None] * rng.uniform(0.4, 1.0, (len(S), 1, 1))
    return S + (S[guide][who] - S) * pull


def resample(S, count, tight=1.0):
    """Points à égale distance le long de chaque mèche ; plus serrés près de la racine si « tight » dépasse 1."""
    step = np.linalg.norm(np.diff(S, axis=1), axis=2)
    at = np.concatenate([np.zeros((len(S), 1)), np.cumsum(step, 1)], 1)
    at /= np.maximum(at[:, -1:], 1e-9)
    out = np.empty((len(S), count, 3))
    want = np.linspace(0, 1, count) ** tight
    for i in range(len(S)):
        for k in range(3):
            out[i, :, k] = np.interp(want, at[i], S[i, :, k])
    return out


def ribbons(head, S, width, column, layer, rng, segments, roll=24.0, bend=0.75, normals=None, v0=0.0, v1=1.0, flip=True, tight=1.0):
    """Transforme des mèches en rubans : sommets, normales, sens de la mèche, place sur la planche, couleur des points.
    Couleur : rouge = hasard de la mèche, vert = dessous (0) ou dessus (1), bleu = distance à la racine, alpha = hasard fin."""
    S = resample(S, segments + 1, tight)
    k, m = S.shape[:2]
    t = unit(np.gradient(S, axis=1))
    if normals is None:
        _, n = head.near(S.reshape(-1, 3))
        n = n.reshape(k, m, 3)
    else:
        n = normals
    n = unit(n - t * dot(n, t))
    a = np.radians(rng.normal(0, roll, (k, 1, 1)))
    face = n * np.cos(a) + np.cross(t, n) * np.sin(a)
    side = np.cross(t, face)
    s = np.linspace(0, 1, m)[None, :, None] ** tight
    w = np.asarray(width).reshape(-1, 1, 1) * (0.50 + 0.50 * smooth(0.0, 0.28, s)) * (1.0 - 0.30 * s ** 3) * 0.5
    left, right = S - side * w, S + side * w
    X = np.stack([left, right], 2).reshape(-1, 3)
    shade = unit(n * bend + face * (1 - bend))
    N = unit(np.stack([shade - side * 0.22, shade + side * 0.22], 2)).reshape(-1, 3)
    tan = np.repeat(t[:, :, None], 2, 2).reshape(-1, 3)
    TAN = np.concatenate([tan, np.ones((len(tan), 1))], 1)
    turn = rng.random(k) < 0.5 if flip else np.zeros(k, bool)
    u0 = np.where(turn, column + 0.97, column + 0.03) / COLUMNS
    u1 = np.where(turn, column + 0.03, column + 0.97) / COLUMNS
    U = np.stack([np.repeat(u0[:, None], m, 1), np.repeat(u1[:, None], m, 1)], 2)
    V = np.repeat((v0 + (v1 - v0) * np.linspace(0, 1, m) ** tight)[None, :, None], k, 0).repeat(2, 2)
    UV = np.stack([U, V], 3).reshape(-1, 2)
    red = np.clip(rng.normal(0.5, 0.17, k), 0, 1)
    C = np.empty((k, m, 2, 4))
    C[..., 0] = red[:, None, None]
    C[..., 1] = np.asarray(layer).reshape(-1, 1, 1)
    C[..., 2] = s
    C[..., 3] = rng.random(k)[:, None, None] * 0.9          # 1 est réservé aux cils, toujours noirs
    i = (np.arange(k)[:, None] * m + np.arange(m - 1)[None, :]).ravel() * 2
    T = np.stack([np.stack([i, i + 1, i + 2], 1), np.stack([i + 1, i + 3, i + 2], 1)], 1).reshape(-1, 3)
    return {"X": X, "N": N, "TAN": TAN, "UV": UV, "C": C.reshape(-1, 4), "T": T}


def join(parts):
    out, base = {k: [] for k in ("X", "N", "TAN", "UV", "C", "T")}, 0
    for p in parts:
        for k in out:
            out[k].append(p[k] + base if k == "T" else p[k])
        base += len(p["X"])
    return {k: np.concatenate(v) for k, v in out.items()}


def tidy(S, limit=70.0):
    """Mèches qui ne se replient pas sur elles-mêmes (près des oreilles, le sens de la peau tourne trop vite)."""
    S = resample(S, 6)
    t = unit(np.diff(S, axis=1))
    return (dot(t[:, 1:], t[:, :-1])[..., 0].min(1) > math.cos(math.radians(limit)))


def bury(head, parts, around_=None):
    """Profondeur de chaque point dans la chevelure (couleur verte) : 0 contre le crâne, 1 en surface, là où la lumière arrive."""
    X = np.concatenate([p["X"] for p in (around_ or parts)])
    d, _ = head.near(X)
    tree = cKDTree(X)
    for p in parts:
        own, _ = head.near(p["X"])
        far, i = tree.query(p["X"], k=48, workers=4)
        high = np.percentile(np.where(far < 0.016, d[i], 0.0), 88, axis=1)
        p["C"][:, 1] = smooth(-0.15, 0.92, own / np.maximum(high, 0.0035))


def attach(head, m, morphs=True, loose=True):
    """Accroche à la tête ; les longueurs suivent un peu le buste."""
    bone = head.bone
    y = m["X"][:, 1]
    low = smooth(head.chin - 0.01, head.chin - 0.20, y) * 0.62 if loose else np.zeros(len(y))
    m["J"] = np.tile(np.array([bone["Head"], bone["Spine1"], 0, 0]), (len(y), 1))
    m["W"] = np.stack([1 - low, low, low * 0, low * 0], 1)
    if morphs:
        m["M"] = head.follow(m["X"])
    return m


# --- coiffures --------------------------------------------------------------
class Crop(Style):
    """Courts, homme : naturels, un peu ébouriffés, plus courts sur les côtés."""
    count = 1080
    width = (0.0080, 0.0125)
    segments = 4
    clump, clumps, frizz, wave, wave_len = 0.38, 260, 0.16, 0.0009, 0.060

    def flow(self, P, n):
        f = super().flow(P, n)
        r = self.rel(P)
        front = smooth(0.02, 0.085, r[:, 2]) * smooth(0.03, 0.07, r[:, 1])
        # devant, les cheveux partent sur le côté
        return f + front[:, None] * np.array([-0.75, 0.10, 0.0])

    def length(self, P):
        top, front = self.coords(P)
        r = self.rel(P)
        nape = smooth(0.0, -0.06, r[:, 1])
        return 0.026 + 0.034 * top + 0.012 * top * front - 0.009 * nape

    def height(self, P):
        top, front = self.coords(P)
        nape = smooth(0.01, -0.05, self.rel(P)[:, 1])
        return 0.010 + 0.013 * top + 0.004 * top * front - 0.005 * nape


class CropWoman(Crop):
    """Courts, femme : coupe garçonne, mèches plaquées vers l'avant."""
    count = 1060
    clump, frizz, wave = 0.62, 0.12, 0.0008

    def length(self, P):
        top, front = self.coords(P)
        nape = smooth(0.0, -0.06, self.rel(P)[:, 1])
        return 0.036 + 0.030 * top + 0.012 * front - 0.012 * nape

    def height(self, P):
        top, _ = self.coords(P)
        nape = smooth(0.01, -0.05, self.rel(P)[:, 1])
        return 0.010 + 0.011 * top - 0.004 * nape


class Shaggy(Style):
    """Mi-longs, homme : épais, ondulés, raie sur le côté, qui couvrent le haut des oreilles."""
    count = 1020
    width = (0.0105, 0.016)
    segments = 4
    clump, clumps, frizz, wave, wave_len = 0.55, 150, 0.16, 0.0042, 0.055
    gravity = 0.55

    def flow(self, P, n):
        r = self.rel(P)
        part = np.stack([r[:, 0] - 0.030, r[:, 1] * 0.10 - 0.004, r[:, 2] * 0.0], 1)
        f = unit(part + 1e-6)
        back = smooth(0.0, -0.05, r[:, 2])[:, None]
        ahead = smooth(0.03, 0.09, r[:, 2])[:, None]
        w = super().flow(P, n)
        return f * (1 - back) * 0.9 + w * (0.55 + 0.45 * back) + ahead * np.array([0, -0.05, 0.10])

    def length(self, P):
        top, front = self.coords(P)
        nape = smooth(0.0, -0.06, self.rel(P)[:, 1])
        return 0.060 + 0.040 * top + 0.010 * front - 0.010 * nape

    def height(self, P):
        top, front = self.coords(P)
        return 0.014 + 0.012 * top


class Back(Style):
    """Coiffés en arrière, homme."""
    count = 1020
    width = (0.0095, 0.014)
    segments = 4
    clump, clumps, frizz, wave, wave_len = 0.50, 110, 0.06, 0.0012, 0.07
    lift = (10.0, 58.0)
    gravity = 0.12

    def flow(self, P, n):
        r = self.rel(P)
        f = np.tile(np.array([0.0, 0.05, -1.0]), (len(P), 1))
        f[:, 0] += np.sign(r[:, 0]) * -0.12 * smooth(0.0, -0.06, r[:, 2])
        low = smooth(0.06, 0.0, r[:, 1])
        f[:, 1] -= 0.40 * low + 1.1 * smooth(-0.02, -0.075, r[:, 2])
        return f

    def length(self, P):
        top, front = self.coords(P)
        nape = smooth(0.0, -0.06, self.rel(P)[:, 1])
        return 0.040 + 0.052 * top + 0.016 * front * top - 0.018 * nape

    def height(self, P):
        top, front = self.coords(P)
        nape = smooth(0.01, -0.05, self.rel(P)[:, 1])
        return 0.007 + 0.010 * top + 0.009 * top * front - 0.003 * nape


class Long(Style):
    """Longs : raie au milieu, ils tombent sur les épaules et dans le dos."""
    count = 620
    width = (0.017, 0.026)
    segments = 7
    tight = 1.75
    steps = 46
    gravity = 1.5
    stiff = 0.34
    lift = (6.0, 26.0)
    clump, clumps, frizz, wave, wave_len = 0.42, 70, 0.05, 0.0038, 0.13
    fly = 0.07
    dense = 0.62
    roll = 16.0
    part = 0.004
    long = 0.40

    def flow(self, P, n):
        r = self.rel(P)
        side = r[:, 0] - self.part
        f = np.stack([np.sign(side) * (0.25 + smooth(0.0, 0.02, np.abs(side))), np.zeros(len(P)), np.zeros(len(P))], 1)
        # sur le dessus les cheveux partent de la raie, un peu vers l'arrière ; derrière ils descendent
        f[:, 2] -= 0.42 * smooth(-0.05, 0.05, r[:, 2]) + 0.16
        f[:, 1] -= 1.6 * smooth(0.075, 0.02, r[:, 1])
        behind = smooth(-0.02, -0.075, r[:, 2])
        f[:, 0] *= 1 - behind
        f[:, 1] -= 0.9 * behind
        # devant les tempes, ils passent à côté du visage sans le couvrir
        face = smooth(0.045, 0.085, r[:, 2]) * smooth(0.05, 0.01, r[:, 1])
        f[:, 2] -= 0.9 * face
        f[:, 0] += np.sign(side) * 0.35 * face
        return f

    def length(self, P):
        r = self.rel(P)
        low = smooth(0.08, -0.05, r[:, 1])
        return self.long + 0.02 - 0.11 * low - 0.03 * smooth(0.0, 0.09, r[:, 2])

    def height(self, P):
        top, _ = self.coords(P)
        return 0.014 + 0.002 * top

    def uneven(self, P):
        # le long de la raie, on plante serré : la peau s'y devine, sans plus
        r = self.rel(P)
        return 1.0 - 0.55 * np.exp(-((r[:, 0] - self.part) / 0.012) ** 2) * smooth(0.03, 0.06, r[:, 1])


class Bob(Long):
    """Carré : au menton, avec une frange légère sur le côté."""
    count = 620
    width = (0.015, 0.023)
    segments = 6
    steps = 34
    part = 0.026
    clump, clumps, wave, wave_len = 0.38, 80, 0.0020, 0.12

    def length(self, P):
        # les pointes s'alignent sous le menton
        r = P[:, 1] - (self.h.chin - 0.012)
        top, _ = self.coords(P)
        return np.clip(r + 0.030 + 0.045 * top, 0.05, 0.30)

    def height(self, P):
        top, _ = self.coords(P)
        return 0.016 + 0.003 * top


class Tied(Style):
    """Cheveux tirés vers une attache (queue de cheval, tresse)."""
    count = 600
    width = (0.012, 0.019)
    segments = 5
    steps = 26
    lift = (4.0, 16.0)
    clump, clumps, frizz, wave = 0.25, 60, 0.03, 0.0
    fly = 0.09
    dense = 0.7
    roll = 13.0
    stiff = 0.5

    def tie(self):
        return self.h.C + np.array([0.0, 0.012, -0.112])

    def flow(self, P, n):
        return unit(self.tie() - P)

    def length(self, P):
        # le long du crâne jusqu'à l'attache
        u, v = unit(self.rel(P)), unit(self.tie() - self.h.C)
        return np.arccos(np.clip(u @ v, -1, 1)) * np.linalg.norm(self.rel(P), axis=1) * 0.94 + 0.004

    def height(self, P):
        return np.full(len(P), 0.0075)


class Pony(Tied):
    tail = 0.27

    def tail_path(self):
        """Axe de la queue de cheval : sort du crâne, puis tombe dans la nuque."""
        s = np.linspace(0, 1, 40)
        a = self.tie()
        out = np.array([0, 0.008, -0.048])
        p = a + out * np.sin(np.minimum(s * 3.2, 1.0) * math.pi / 2)[:, None] - np.array([0, 1, 0]) * (self.tail * np.maximum(s - 0.06, 0) ** 1.12)[:, None]
        p[:, 2] += 0.030 * smooth(0.25, 1.0, s)
        return p


class Braided(Tied):
    def tie(self):
        return self.h.C + np.array([0.0, -0.052, -0.088])


class Curly(Style):
    """Frisés : des boucles serrées, en boule autour de la tête."""
    count = 1360
    width = (0.017, 0.026)
    segments = 3
    steps = 8
    lift = (52.0, 82.0)
    clump, frizz, wave = 0.0, 0.9, 0.0
    fly = 0.10
    curl = True
    roll = 80.0

    def length(self, P):
        top, _ = self.coords(P)
        nape = smooth(0.01, -0.05, self.rel(P)[:, 1])
        return 0.030 + 0.012 * top - 0.012 * nape

    def height(self, P):
        top, _ = self.coords(P)
        nape = smooth(0.01, -0.05, self.rel(P)[:, 1])
        return 0.026 + 0.010 * top - 0.012 * nape


class Under(Crop):
    """Sous une casquette ou un chapeau : seulement ce qui dépasse."""
    count = 620

    def mask(self):
        r = self.rel(self.h.X)
        line = 0.030 - 0.10 * smooth(0.0, 0.09, r[:, 2]) * 0.0
        return self.h.scalp * smooth(line + 0.020, line, r[:, 1])

    def height(self, P):
        r = self.rel(P)
        return super().height(P) * smooth(0.045, 0.0, r[:, 1]) * 0.9 + 0.001


class UnderLong(Long):
    """Cheveux longs qui sortent de sous la casquette ou le chapeau."""
    count = 420
    long = 0.30
    lift = (2.0, 8.0)

    def mask(self):
        r = self.rel(self.h.X)
        return self.h.scalp * smooth(0.050, 0.030, r[:, 1])

    def height(self, P):
        r = self.rel(P)
        return 0.003 + 0.013 * smooth(0.035, -0.02, r[:, 1])

    def length(self, P):
        return super().length(P)


STYLES = {"male": {"short02": Crop, "short01": Shaggy, "short04": Back, "long01": Long, "ponytail01": Pony, "afro01": Curly, "dessous": Under},
          "female": {"short03": CropWoman, "bob01": Bob, "long01": Long, "ponytail01": Pony, "braid01": Braided, "afro01": Curly, "dessous": UnderLong}}


def tail_strands(path, count, radius, rng, spread=0.35):
    """Mèches réparties dans une gerbe autour d'un axe."""
    t = unit(np.gradient(path, axis=0))
    side = unit(np.cross(t, np.array([1.0, 0.0, 0.02])))
    other = np.cross(t, side)
    a = rng.random(count) * 2 * math.pi
    q = np.sqrt(rng.random(count))
    s = np.linspace(0, 1, len(path))
    r = np.interp(s, *radius)[None, :]
    drift = rng.normal(0, spread, (count, 1)) * smooth(0.2, 1.0, s)[None, :]
    ca, sa = np.cos(a[:, None] + drift), np.sin(a[:, None] + drift)
    off = side[None] * (ca * q[:, None] * r)[..., None] + other[None] * (sa * q[:, None] * r)[..., None]
    out = unit(side[None] * ca[..., None] + other[None] * sa[..., None])
    return path[None] + off, out, q


def dress(head, name, kind):
    """Toutes les mèches d'une coiffure, pour les trois finesses."""
    style = kind(head)
    rng = np.random.default_rng(abs(hash((head.gender, name))) % 1000 if False else sum(map(ord, head.gender + name)))
    mask = style.mask()
    # près de la lisière, on plante plus serré : c'est là que l'œil regarde
    out = {}
    bald = cKDTree(head.X[(mask < 0.03) & (head.X[:, 1] > head.chin - 0.1)])

    def plant(count, seed_layer, columns, width, segments, extra=0.0, roll=None, clump=True):
        P, n, _, _ = head.spread(np.clip(mask * 3.2, 0, 1), count, rng, style.uneven)
        k = len(P)
        layer = np.clip(rng.beta(*seed_layer, k), 0.02, 1.0)
        edge = bald.query(P)[0]
        S = grow(style, P, n, layer, rng, extra)
        good = tidy(S) if not style.curl else np.ones(k, bool)
        if isinstance(style, Long):
            # rien devant le visage : les mèches passent à côté
            good &= ~((np.abs(S[..., 0]) < 0.060) & (S[..., 1] < head.eye[1] + 0.050) & (S[..., 2] > head.C[2] + 0.040)).any(1)
        P, S, layer, edge, k = P[good], S[good], layer[good], edge[good], int(good.sum())
        thin = smooth(0.016, 0.003, edge)
        if style.tight > 1:
            for _ in range(4):                                     # longues mèches : pas de coude
                S[:, 1:-1] = (S[:, :-2] + S[:, 1:-1] * 2 + S[:, 2:]) / 4
        if clump:
            S = gather(S, P, style.clumps, style.clump, rng)
        col = rng.choice(columns, k)
        rare = rng.random(k) < thin * 1.3
        if not style.curl:
            col = np.where(rare, rng.choice(LIGHT + EDGE, k), col)
        w = rng.uniform(*width, k) * (1 - 0.30 * thin)
        return ribbons(head, S, w, col, layer, rng, segments, style.roll if roll is None else roll, tight=style.tight)

    n = style.count
    thick = CURL if style.curl else DENSE
    fine = CURL if style.curl else MEDIUM
    wide = style.width
    near = [plant(int(n * style.dense), (1.6, 2.6), thick, wide, style.segments),
            plant(int(n * (1 - style.dense)), (3.0, 1.4), fine, (wide[0] * 0.85, wide[1] * 0.9), style.segments),
            plant(int(n * style.fly), (5.0, 1.2), FLY if not style.curl else CURL, (wide[0] * 0.6, wide[1] * 0.7), style.segments, 0.16, 50.0, False)]
    far = [plant(int(n * 0.42), (2.2, 1.6), thick, (wide[0] * 1.5, wide[1] * 1.6), max(2, style.segments // 2 + 1))]
    more = [plant(int(n * 0.85), (2.6, 1.4), fine + (() if style.curl else LIGHT), (wide[0] * 0.55, wide[1] * 0.65), style.segments + 1),
            plant(int(n * 0.16), (5.0, 1.2), FLY if not style.curl else CURL, (wide[0] * 0.4, wide[1] * 0.5), style.segments + 1, 0.20, 60.0, False)]
    if isinstance(style, Pony):
        path = style.tail_path()
        radius = ([0, 0.05, 0.25, 0.7, 1.0], [0.0095, 0.013, 0.026, 0.024, 0.007])
        for bag, count, w, seg, col in ((near, 165, (0.013, 0.021), 7, DENSE + MEDIUM), (far, 80, (0.020, 0.030), 5, DENSE), (more, 170, (0.007, 0.012), 10, MEDIUM + LIGHT)):
            S, o, q = tail_strands(path, count, radius, rng)
            S = ripple(S, 0.0030, 0.11, np.full(count, style.tail), rng)
            S = resample(S, seg + 1)
            o = o[:, np.linspace(0, o.shape[1] - 1, seg + 1).round().astype(int)]
            bag.append(ribbons(head, S, rng.uniform(*w, count), rng.choice(col, count), 0.15 + 0.85 * q, rng, seg, 18.0, 0.8, o))
        near.append(band(head, path, rng, 0.0112))
        far.append(band(head, path, rng, 0.0112))
    if isinstance(style, Braided):
        for bag, count, w, seg, col in ((near, 38, (0.0105, 0.0145), 17, DENSE), (far, 15, (0.017, 0.021), 11, DENSE), (more, 40, (0.004, 0.007), 22, MEDIUM + LIGHT)):
            bag.append(braid(head, style, count, w, seg, col, rng))
    for bag, around_ in ((far, far), (more, near), (near, near)):
        bury(head, bag, around_)
    for key, bag in (("pres", near), ("moyen", far), ("plus", more)):
        out[key] = attach(head, join(bag))
    return out


def band(head, path, rng, r):
    """Élastique : un petit anneau sombre autour de l'attache."""
    t = unit(path[4] - path[2])
    a = unit(np.cross(t, np.array([1.0, 0, 0.02])))
    b = np.cross(t, a)
    X, N, UV, C, T = [], [], [], [], []
    for i in range(12):
        w = i / 12 * 2 * math.pi
        o = a * math.cos(w) + b * math.sin(w)
        for k, (lift, along) in enumerate(((0, -0.0035), (0.0022, 0.0), (0, 0.0035))):
            X.append(path[3] + o * (r + lift) + t * along)
            N.append(unit(o + t * along * 120))
    for i in range(12):
        j = (i + 1) % 12
        for k in range(2):
            T += [[i * 3 + k, j * 3 + k, i * 3 + k + 1], [j * 3 + k, j * 3 + k + 1, i * 3 + k + 1]]
    X, N = np.array(X), np.array(N)
    C = np.tile(np.array([0.5, 0.0, 0.0, 0.0]), (len(X), 1))
    return {"X": X, "N": N, "TAN": np.concatenate([np.tile(t, (len(X), 1)), np.ones((len(X), 1))], 1), "UV": np.tile(np.array([0.5 / COLUMNS, 0.02]), (len(X), 1)), "C": C, "T": np.array(T)}


def braid(head, style, count, width, segments, columns, rng):
    """Tresse à trois brins, qui tombe dans le dos."""
    a = style.tie()
    s = np.linspace(0, 1, 160)
    long = 0.36
    axis = np.stack([np.zeros(160), a[1] - long * s, np.full(160, a[2] - 0.004)], 1)
    axis[:, 2] -= 0.018 * np.sin(np.minimum(s * 4, 1) * math.pi / 2)
    d, n = head.near(axis)
    axis += n * np.maximum(0.017 - d, 0)[:, None]
    for _ in range(30):
        axis[1:-1] = (axis[:-2] + axis[1:-1] * 2 + axis[2:]) / 4
    t = unit(np.gradient(axis, axis=0))
    side = np.array([1.0, 0, 0]) - t * t[:, :1]
    side = unit(side)
    out = np.cross(side, t)
    if out[80, 2] > 0:
        out = -out
    size = np.interp(s, [0, 0.1, 0.75, 0.92, 1.0], [0.9, 1.0, 0.72, 0.42, 0.25])
    bits = []
    turns = 7.5
    end = s < 0.93
    for k in range(3):
        w = s * turns * 2 * math.pi + k * 2 * math.pi / 3
        line = axis + side * (np.sin(w) * 0.0125 * size)[:, None] + out * (np.sin(2 * w) * 0.0062 * size)[:, None]
        S, o, q = tail_strands(line[end], count, ([0, 1], [0.0082, 0.0052]), rng, 0.6)
        S = resample(S, segments + 1)
        o = o[:, np.linspace(0, o.shape[1] - 1, segments + 1).round().astype(int)]
        bits.append(ribbons(head, S, rng.uniform(*width, count), rng.choice(columns, count), 0.35 + 0.65 * q, rng, segments, 14.0, 0.85, o))
    # le pinceau du bout
    last = axis[int(0.90 * 160):]
    S, o, q = tail_strands(last, max(10, count // 2), ([0, 0.3, 1], [0.0035, 0.0075, 0.004]), rng)
    bits.append(ribbons(head, S, rng.uniform(*width, len(S)), rng.choice(columns, len(S)), 0.35 + 0.65 * q, rng, 4, 20.0, 0.85, resample(o, 5)))
    path = axis[int(0.90 * 160) - 3:]
    bits.append(band(head, path, rng, 0.0050))
    return join(bits)


def shadow_shell(head, name):
    """Volume simple qui porte l'ombre des cheveux : l'ancienne coque, resserrée vers le crâne."""
    if "hair_" + name not in head.model.nodes:
        return None
    m = head.model.mesh("hair_" + name)
    d, n = head.near(m["X"])
    X = m["X"] - n * np.clip(d * 0.55 + 0.002, 0, 0.03)[:, None]
    out = {"X": X, "N": unit(m["N"]), "UV": m["UV"], "T": m["T"], "role": "ombre"}
    bone = head.bone
    low = smooth(head.chin - 0.01, head.chin - 0.20, X[:, 1]) * 0.62
    out["J"] = np.tile(np.array([bone["Head"], bone["Spine1"], 0, 0]), (len(X), 1))
    out["W"] = np.stack([1 - low, low, low * 0, low * 0], 1)
    return out


# ---------------------------------------------------------------------------
# Planche de mèches
# ---------------------------------------------------------------------------
def hair_sheet(path, column=128, tall=1024, over=2):
    """Rouge : clarté de chaque cheveu ; vert : dessous (sombre) ou dessus de la mèche ; bleu : hasard ; alpha : épaisseur.
    Les cheveux sont groupés en petites touffes nettes : de loin, la planche réduite montre encore des mèches, pas une feuille."""
    rng = np.random.default_rng(21)
    W, H = column * over, tall * over
    sheet = np.zeros((tall, column * COLUMNS, 4), np.float32)

    def draw(col, tufts, hairs, thick, spread, tips, sway=0.05, curls=0.0, start=(0.0, 0.085), light=(0.40, 1.0), fan=0.055):
        layers = [Image.new("L", (W, H), 0) for _ in range(4)]
        pens = [ImageDraw.Draw(i) for i in layers]
        order = rng.permutation(tufts)
        for rank, q in enumerate(order):
            place = (q + 0.5) / tufts - 0.5
            x0 = 0.5 + place * spread[0] + rng.normal(0, 0.012)
            x1 = 0.5 + place * spread[1] + rng.normal(0, 0.045)
            end = rng.uniform(*tips)
            tone = rng.uniform(*light)
            bend, ph = sway * rng.uniform(0.5, 1.3), rng.random() * 6.28
            turn, r = curls * rng.uniform(0.85, 1.2), rng.uniform(0.09, 0.20)
            deep = (rank + 0.5) / tufts
            for _ in range(hairs):
                off = rng.normal(0, 1) * fan
                v0, v1 = rng.uniform(*start), min(0.996, end * rng.uniform(0.90, 1.04))
                v = np.linspace(v0, v1, 48)
                k = (v - v0) / max(v1 - v0, 1e-6)
                x = x0 + (x1 - x0) * k ** 1.3 + off * (1.0 - 0.72 * k) + bend * np.sin(k * 3.4 + ph) * k
                y = v
                if curls:
                    x = x + r * (np.sin(k * turn * 6.28 + ph) - math.sin(ph) * (1 - k)) * smooth(0, 0.12, k)
                    y = v + 0.030 * np.cos(k * turn * 6.28 + ph) * smooth(0, 0.12, k)
                w = thick * rng.uniform(0.7, 1.3) * over
                c = int(255 * np.clip(tone * rng.uniform(0.80, 1.18), 0.03, 1))
                z = int(255 * np.clip(0.25 + 0.75 * deep + rng.normal(0, 0.06), 0.02, 1))
                luck = int(255 * np.clip(0.15 + 0.7 * ((q * 0.618) % 1.0) + rng.normal(0, 0.08), 0.02, 1))
                for i in range(len(v) - 1):
                    f = 1.0 - smooth(0.60, 1.0, k[i])
                    a = (x[i] * W, y[i] * H, x[i + 1] * W, y[i + 1] * H)
                    ww = max(1, int(round(w * (0.30 + 0.70 * f))))
                    for pen, fill in zip(pens, (c, z, luck, int(255 * (0.60 + 0.40 * f)))):
                        pen.line(a, fill=fill, width=ww)
        full = np.stack([np.asarray(i, np.float32) / 255.0 for i in layers], 2)
        a = full[..., 3]
        # la couleur déborde sous les bords, sinon un liseré apparaît
        soft = gaussian_filter(a, 5) + 1e-4
        for ch in range(3):
            spill = gaussian_filter(full[..., ch] * a, 5) / soft
            full[..., ch] = np.where(a > 0.3, full[..., ch], np.where(soft > 2e-3, spill, 0.5))
        full = full.reshape(tall, over, column, over, 4).mean((1, 3))
        sheet[:, col * column:(col + 1) * column] = full

    for i, c in enumerate(DENSE):
        draw(c, 11 - i, 9, 1.9, (0.90, 0.92), (0.60 + 0.04 * i, 1.0), 0.030)
    for i, c in enumerate(MEDIUM):
        draw(c, 7 - i, 7, 1.8, (0.74, 0.90), (0.58, 1.0), 0.05, fan=0.040)
    for i, c in enumerate(LIGHT):
        draw(c, 4 - i, 5, 1.7, (0.66, 0.86), (0.60, 1.0), 0.08, fan=0.030)
    for i, c in enumerate(FLY):
        draw(c, 2 - i, 3, 1.8, (0.30, 0.70), (0.75, 1.0), 0.16, fan=0.022)
    draw(EDGE[0], 6, 3, 1.7, (0.86, 0.94), (0.45, 1.0), 0.07, start=(0.0, 0.10), fan=0.030)
    for i, c in enumerate(CURL):
        draw(c, 7 - i, 5, 1.9, (0.46, 0.56), (0.72, 0.97), 0.03, 3.0 + i * 1.3, fan=0.030)
    draw(BRISTLE[0], 3, 2, 8.0, (0.66, 0.80), (0.70, 1.0), 0.04, fan=0.05, start=(0.0, 0.02))
    draw(LASH[0], 1, 1, 30.0, (0.0, 0.0), (0.98, 0.99), 0.0, fan=0.0, start=(0.0, 0.01))
    img = (np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(path, optimize=True)
    log("planche", img.shape, path)


# ---------------------------------------------------------------------------
# Barbe, sourcils, cils
# ---------------------------------------------------------------------------
def bristles(head, mask, count, length, width, flow, rng, lift=22.0, segments=2, columns=BRISTLE, layer=0.8, gravity=0.0):
    """Petits poils raides plantés dans la peau."""
    P, n, _, _ = head.spread(mask, count, rng)
    k = len(P)
    f = flow(P, n)
    f = unit(f - n * dot(f, n))
    way = rng.normal(0, 0.24, (k, 1))
    f = unit(f * np.cos(way) + np.cross(n, f) * np.sin(way))
    a = np.radians(lift * rng.uniform(0.6, 1.4, (k, 1)))
    L = length(P) * rng.uniform(0.7, 1.15, k) if callable(length) else rng.uniform(*length, k)
    S = [P - n * 0.0004]
    D = unit(n * np.sin(a) + f * np.cos(a))
    for i in range(segments):
        S.append(S[-1] + D * (L / segments)[:, None])
        D = unit(D - n * 0.28 + np.array([0, -1.0, 0]) * gravity)
    S = np.stack(S, 1)
    N = np.repeat(n[:, None], segments + 1, 1)
    return ribbons(head, S, rng.uniform(*width, k), rng.choice(columns, k), np.full(k, layer), rng, segments, 24.0, 0.8, N)


def beard(head, folder, kind, rng):
    """Barbe : mêmes endroits que les poils peints sur la peau, en relief."""
    zone = head.sample(f"{folder}/textures/poils_{head.gender}_{kind}.png", 4.0)
    zone = np.clip((zone - 0.10) / 0.30, 0, 1) * (head.scalp < 0.05)
    mouth = head.C * 0 + np.array([0, head.chin + 0.052, 0])

    def flow(P, n):
        x = P[:, 0]
        lip = smooth(mouth[1] - 0.012, mouth[1] + 0.004, P[:, 1]) * smooth(0.040, 0.024, np.abs(x))
        f = np.tile(np.array([0.0, -1.0, 0.10]), (len(P), 1))
        f[:, 0] += np.sign(x) * (0.15 + 0.85 * lip) * smooth(0.0, 0.006, np.abs(x))
        return f

    full = {"barbe": (690, (0.0085, 0.0145)), "bouc": (400, (0.0085, 0.0150)), "moustache": (280, (0.0080, 0.0125))}[kind]
    near = bristles(head, zone, full[0], full[1], (0.0016, 0.0029), flow, rng, 24.0, 2, BRISTLE + MEDIUM, 0.75)
    return attach(head, near, loose=False)


def brow_mask(head, index):
    """Où poussent les sourcils : sous l'ancien ruban peint."""
    m = head.model.mesh(f"brows_{index}")
    return m


def brows(head, folder, index, rng):
    """Sourcils : des poils couchés, serrés au milieu, qui montent près du nez et filent vers la tempe."""
    m = brow_mask(head, index)
    img = np.asarray(Image.open(f"{folder}/textures/brows_{head.gender}_{index}.png").convert("LA"), np.float32)[..., 1] / 255.0
    img = gaussian_filter(img, 5.0)
    hh, ww = img.shape
    t = m["T"]
    a, b, c = (m["X"][t[:, k]] for k in range(3))
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    many = 9000
    pick = rng.choice(len(t), many, p=area / area.sum())
    r1, r2 = np.sqrt(rng.random(many)), rng.random(many)
    w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)[..., None]
    P = (m["X"][t[pick]] * w).sum(1)
    uv = (m["UV"][t[pick]] * w).sum(1)
    level = map_coordinates(img, [np.clip(uv[:, 1], 0, 1) * (hh - 1), np.clip(uv[:, 0], 0, 1) * (ww - 1)], order=1)
    keep = rng.random(many) < np.clip(level * 1.8, 0, 1)
    P = P[keep][:{"male": (330, 440, 270, 360), "female": (220, 250, 320, 300)}[head.gender][index]]
    d, i = head.vertex.query(P, k=4)
    n = unit((head.N[i]).mean(1))
    P = P - n * dot(P - head.X[i].mean(1), n) * 0.9 + n * 0.0002
    side = np.sign(P[:, 0])
    x = np.abs(P[:, 0])
    lo, hi = x.min(), x.max()
    s = (x - lo) / (hi - lo)
    # près du nez les poils montent, puis ils se couchent vers la tempe
    f = np.stack([side * (0.35 + 0.9 * s), 0.95 - 1.45 * s, -0.25 * s], 1)
    mid = np.interp(x, np.sort(x)[::20], gaussian_filter(P[np.argsort(x), 1], 25)[::20])
    f[:, 1] -= np.clip((P[:, 1] - mid) / 0.004, -1, 1) * 0.55
    f = unit(f - n * dot(f, n))
    k = len(P)
    turn = rng.normal(0, 0.16, (k, 1))
    f = unit(f * np.cos(turn) + np.cross(n, f) * np.sin(turn))
    a = np.radians(rng.uniform(9, 24, (k, 1)))
    L = rng.uniform(0.0055, 0.0095, k) * (0.75 + 0.45 * smooth(0.0, 0.3, s)) * (1 - 0.35 * smooth(0.7, 1.0, s))
    D = unit(n * np.sin(a) + f * np.cos(a))
    S = np.stack([P, P + D * (L * 0.5)[:, None], P + D * (L * 0.5)[:, None] + unit(D - n * 0.35) * (L * 0.5)[:, None]], 1)
    N = np.repeat(n[:, None], 3, 1)
    return ribbons(head, S, rng.uniform(0.0007, 0.0012, k), np.full(k, BRISTLE[0]), np.full(k, 0.9), rng, 2, 16.0, 0.85, N)


def lashes(head, rng):
    """Cils : fins, courbés vers le haut, plus longs vers l'extérieur. Ils partent du bord des anciens cils peints."""
    m = head.model.mesh("lashes")
    X, UV = m["X"], m["UV"]
    out = []
    for sign in (1, -1):
        own = X[:, 0] * sign > 0
        eye = head.eye * np.array([sign, 1, 1])
        up = own & (X[:, 1] > eye[1] - 0.0015)
        for which, count, long in ((up, 62, (0.0072, 0.0098)), (own & ~up, 32, (0.0032, 0.0048))):
            pts = X[which]
            r = np.linalg.norm(pts - eye, axis=1)
            # bord de la paupière : les points les plus proches de l'œil
            ang = np.arctan2(pts[:, 1] - eye[1], (pts[:, 0] - eye[0]) * sign)
            bins = np.linspace(ang.min(), ang.max(), 15)
            edge = []
            for b0, b1 in zip(bins, bins[1:]):
                j = np.nonzero((ang >= b0) & (ang <= b1))[0]
                if len(j):
                    edge.append(pts[j[r[j].argmin()]])
            edge = np.array(edge)
            edge = edge[np.argsort(edge[:, 0] * sign)]
            line = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(edge, axis=0), axis=1))])
            q = np.sort(rng.random(count)) * 0.96 + 0.02
            P = np.stack([np.interp(q * line[-1], line, edge[:, k]) for k in range(3)], 1)
            away = unit(P - eye)
            above = 1.0 if which is up else -1.0
            fan = (q - 0.45) * 0.9
            D = unit(away * 0.55 + np.array([0, 0, 0.75]) + np.stack([fan * sign, np.full(count, -0.10 * above), np.zeros(count)], 1) + rng.normal(0, 0.07, (count, 3)))
            L = rng.uniform(*long, count) * (0.70 + 0.45 * smooth(0.1, 0.8, q))
            S = [P]
            for i in range(3):
                S.append(S[-1] + D * (L / 3)[:, None])
                D = unit(D + np.array([0, 0.62 * above if above > 0 else -0.25, 0]) * (0.5 + i * 0.3))
            S = np.stack(S, 1)
            N = np.repeat(unit(away + np.array([0, 0.4, 0.6]))[:, None], 4, 1)
            rib = ribbons(head, S, rng.uniform(0.00030, 0.00046, count), np.full(count, LASH[0]), np.full(count, 0.0), rng, 3, 10.0, 0.8, N, flip=False)
            rib["C"][:, 0] = 0.5
            rib["C"][:, 3] = 1.0
            out.append(rib)
    return join(out)


def face_hair(head, folder):
    """Sourcils et cils d'un seul tenant ; les cils sont marqués par alpha = 1 dans la couleur des points."""
    out = {}
    for i in range(4):
        rng = np.random.default_rng(40 + i)
        b = brows(head, folder, i, rng)
        b["C"][:, 3] = np.minimum(b["C"][:, 3], 0.9)
        out[f"sourcils_{i}"] = attach(head, join([b, lashes(head, rng)]), loose=False)
    return out


def main():
    folder = [a for a in sys.argv[1:] if not a.startswith("--")][0].rstrip("/")
    only = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else ""
    if "--planche" in sys.argv or not only:
        hair_sheet(f"{folder}/textures/meches.png")
        if "--planche" in sys.argv:
            return
    total = {}
    for gender in ("male", "female"):
        if only and not only.startswith(gender + ":"):
            continue
        head = Head(folder, gender)
        log(gender, "yeux", head.eye.round(3), "menton %.3f, sommet %.3f" % (head.chin, head.top), "centre", head.C.round(3))
        for name, kind in STYLES[gender].items():
            if only and only != f"{gender}:{name}":
                continue
            meshes = dress(head, name, kind)
            shell = shadow_shell(head, name)
            if shell is not None:
                meshes["ombre"] = shell
            write_model(f"{folder}/cheveux/{gender}_{name}.glb", head.model, meshes)
            total[f"{gender}_{name}"] = {k: len(m["T"]) for k, m in meshes.items()}
            log(gender, name, total[f"{gender}_{name}"], "curseurs", len(meshes["pres"]["M"]))
        if not only or only == gender + ":visage":
            meshes = face_hair(head, folder)
            if gender == "male":
                for kind in ("barbe", "bouc", "moustache"):
                    meshes[kind] = beard(head, folder, kind, np.random.default_rng(60))
            write_model(f"{folder}/cheveux/{gender}_visage.glb", head.model, meshes)
            log(gender, "visage", {k: len(m["T"]) for k, m in meshes.items()})


if __name__ == "__main__":
    main()
