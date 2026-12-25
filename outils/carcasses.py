"""Carcasses de la casse : les vraies voitures du jeu, dépouillées, cabossées, puis réunies en deux matières et allégées.
Une voiture complète demande plus de cent objets à la carte graphique ; une carcasse n'en demande que deux.

Usage : python3 carcasses.py <dossier des voitures> <sortie.glb>
Matière « paint » : tôle peinte (mêmes couleurs de sommets que les voitures).
Matière « reste » : tout le reste. Couleur (racine carrée) et ombre dans la couleur du sommet, métal et rouille dans l'UV.
« loin_… » : la même en dix fois plus léger, au-delà de 25 m. « ombre_… » : forme très simple, qui ne sert qu'à porter l'ombre. « aplatie_… » : voiture passée à la presse. « tas_… » : pièces en vrac.
"""
import ctypes
import json
import struct
import sys

import numpy as np
from meshoptimizer._loader import lib

LIGHT = lib.meshopt_simplifyWithAttributes
LIGHT.restype = ctypes.c_size_t
U, F, N = ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_float), ctypes.c_size_t
LIGHT.argtypes = [U, U, N, F, N, N, F, N, F, N, ctypes.POINTER(ctypes.c_ubyte), N, ctypes.c_float, ctypes.c_uint, F]
ABSOLUTE, PRUNE = 4, 8
SLOPPY = lib.meshopt_simplifySloppy
SLOPPY.restype = N
SLOPPY.argtypes = [U, U, N, F, N, N, N, ctypes.c_float, F]

TYPES = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
MODELS = ["citadine", "berline", "coupe", "kompakt", "sechs", "moineau", "fourgon", "griffe", "levant", "rallye"]
SKIP = {"glass", "lens", "mirror", "frit", "needle", "dial", "screen", "plate", "plate_band", "tire_letters", "bulb", "tag_yellow", "cable_red"}
RUSTY = {"bay_paint", "cast_iron", "chrome", "radiator_metal", "rim_dark", "caliper", "engine_cover"}
PANELS = {"hood": 0.45, "trunk": 0.65, "door_l": 0.6, "door_r": 0.6, "door_rl": 0.65, "door_rr": 0.65, "fender_l": 0.7, "fender_r": 0.7,
          "bumper_f": 0.4, "bumper_r": 0.5, "headlight_l": 0.25, "headlight_r": 0.25, "taillight_l": 0.4, "taillight_r": 0.4}


def read(path):
    raw = open(path, "rb").read()
    n, = struct.unpack("<I", raw[12:16])
    doc, blob = json.loads(raw[20:20 + n]), raw[28 + n:]

    def acc(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        t, k = np.dtype(TYPES[a["componentType"]]), SIZES[a["type"]]
        off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        assert v.get("byteStride", t.itemsize * k) == t.itemsize * k
        out = np.frombuffer(blob, t, a["count"] * k, off).reshape(-1, k)
        return out.astype(np.float64) / np.iinfo(t).max if a.get("normalized") else out

    parts = {}
    for node in doc["nodes"]:
        if "mesh" not in node:
            continue
        shift = np.array(node.get("translation", [0, 0, 0]), float)
        q = node.get("rotation", [0, 0, 0, 1])
        x, y, z, w = q
        turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        for p in doc["meshes"][node["mesh"]]["primitives"]:
            m = doc["materials"][p["material"]]
            at = p["attributes"]
            pbr = m.get("pbrMetallicRoughness", {})
            parts.setdefault(node["name"], []).append((m["name"], acc(at["POSITION"]).astype(float) @ turn.T + shift, acc(at["NORMAL"]).astype(float) @ turn.T,
                acc(at["COLOR_0"]).astype(float), acc(p["indices"]).ravel().astype(np.uint32).reshape(-1, 3),
                pbr.get("baseColorFactor", [1, 1, 1, 1])[:3], pbr.get("metallicFactor", 1.0)))
    return parts


def noise(p, seed):
    """Bruit doux en 3D, entre 0 et 1."""
    cell = np.floor(p).astype(np.int64)
    f = p - cell
    f = f * f * (3 - 2 * f)
    out = np.zeros(len(p))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = (cell[:, 0] + dx) * 374761393 + (cell[:, 1] + dy) * 668265263 + (cell[:, 2] + dz) * 2147483647 + seed * 1274126177
                h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out += w * ((h ^ (h >> 16)) & 0xFFFF) / 65535.0
    return out


def bend(p, hits, seed):
    """Position d'un point de tôle après les chocs."""
    out = p.copy()
    if hits == "presse":
        # le toit descend jusqu'aux portes, les montants se couchent, les flancs débordent en plis
        y = p[:, 1]
        lost = np.maximum(y - 0.44, 0.0)
        wave = noise(p * [2.6, 0.0, 2.1] + 3.0, seed)
        fold = noise(p * [6.5, 9.0, 6.0] + 11.0, seed + 1) - 0.5
        out[:, 1] = 0.10 + np.minimum(y, 0.44) * 0.62 + lost * (0.11 + 0.10 * wave) + fold * 0.05 * np.clip(lost * 4 + 0.3, 0, 1)
        out[:, 0] += np.sign(p[:, 0]) * np.abs(p[:, 0]) * np.minimum(lost, 0.5) * (0.10 + 0.16 * wave) + fold * 0.09 * np.clip(y - 0.2, 0, 1)
        out[:, 2] += fold * 0.12 * np.clip(y - 0.2, 0, 1) + (noise(p * [1.7, 0.0, 1.7] + 5.0, seed + 2) - 0.5) * np.minimum(lost, 0.6) * 0.5
        return out
    for center, reach, way, depth in hits:
        d = np.linalg.norm((p - center) / reach, axis=1)
        w = np.clip(1.0 - d, 0.0, 1.0)
        w = w * w * (3 - 2 * w)
        rough = 0.62 + 0.76 * noise(p * 4.3 + 7.0, seed)
        out += way * (depth * w * rough)[:, None]
        fold = (noise(p * 11.0, seed + 1) - 0.5) * w * min(depth, 0.25)
        out += np.stack([fold * 0.35, fold * 0.30, fold * 0.35], 1)
    return out


def dented(p, n, hits, seed):
    e = 0.012
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    ref = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
    a = np.cross(n, ref)
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(n, a)
    q = bend(p, hits, seed)
    m = np.cross(bend(p + a * e, hits, seed) - q, bend(p + b * e, hits, seed) - q)
    m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-12)
    return q, m * np.sign((m * n).sum(1, keepdims=True) + 1e-9)


def light(pos, attrs, weights, tri, target, error):
    """Soude les points identiques puis simplifie sans abîmer les arêtes ni les couleurs."""
    key = np.concatenate([np.round(pos, 4), np.round(attrs, 2)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    pos, attrs, tri = pos[first], attrs[first], back.ravel()[tri]
    tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
    index = tri.astype(np.uint32).ravel()
    dest = np.zeros_like(index)
    at, more, weigh = pos.astype(np.float32), attrs.astype(np.float32).copy(), np.array(weights, np.float32)
    n = LIGHT(dest.ctypes.data_as(U), index.ctypes.data_as(U), len(index), at.ctypes.data_as(F), len(at), 12,
              more.ctypes.data_as(F), 4 * more.shape[1], weigh.ctypes.data_as(F), len(weigh), None, target * 3, error, ABSOLUTE | PRUNE, None)
    index = dest[:n]
    used, index = np.unique(index, return_inverse=True)
    return pos[used], attrs[used], index.reshape(-1, 3).astype(np.uint32)


def far(surfaces):
    """La même carcasse vue de loin : on recolle les facettes voisines, puis on simplifie franchement."""
    out = []
    for kind, pos, attrs, tri in surfaces:
        nor, extra = attrs[:, :3], attrs[:, 3:]
        key = np.concatenate([np.round(pos / 0.018), np.round(nor * 0.95), np.round(extra * 3)], 1)
        _, back = np.unique(key, axis=0, return_inverse=True)
        back = back.ravel()
        count = np.bincount(back).astype(float)[:, None]
        mean = lambda a: np.stack([np.bincount(back, a[:, k]) for k in range(a.shape[1])], 1) / count
        p, n, e = mean(pos), mean(nor), mean(extra)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        weights = [0.05] * 3 + ([0.04] * 4 if kind == "paint" else [0.10] * 3 + [0.02] + [0.06] * 2)
        out.append((kind, *light(p, np.concatenate([n, e], 1), weights, back[tri], 1300 if kind == "paint" else 1500, 0.06)))
    return out


def shadow(surfaces):
    """Forme très simple de l'ensemble, un peu rentrée pour que l'ombre ne tache pas la tôle."""
    pos, tri, at = [], [], 0
    for _, p, a, t in surfaces:
        pos.append(p - a[:, :3] * 0.02)
        tri.append(t + at)
        at += len(p)
    pos, index = np.concatenate(pos).astype(np.float32), np.concatenate(tri).astype(np.uint32).ravel()
    dest = np.zeros_like(index)
    n = SLOPPY(dest.ctypes.data_as(U), index.ctypes.data_as(U), len(index), pos.ctypes.data_as(F), len(pos), 12, 420 * 3, 1.0, None)
    used, index = np.unique(dest[:n], return_inverse=True)
    return ("ombre", pos[used], np.zeros((len(used), 1)), index.reshape(-1, 3).astype(np.uint32))


def dye(mat, base, metal, count):
    """Couleur, métal et rouille d'une matière du modèle."""
    tint = [0.10, 0.075, 0.06] if mat == "bay_paint" else base
    return np.tile(np.sqrt(np.array(tint, float)), (count, 1)), np.tile([metal, 1.0 if mat in RUSTY else 0.0], (count, 1))


def build(parts, rng, seed, pressed=False):
    keep = ["body", "floor"] + (["interior", "bay"] if not pressed or seed % 2 else [])
    for slot, chance in PANELS.items():
        if slot not in parts:
            continue
        if rng.random() < (chance * 0.9 if pressed else chance):
            keep.append(slot)
        elif "sous_" + slot in parts and not pressed:
            keep.append("sous_" + slot)
    if "hood" not in keep and not pressed and rng.random() < 0.4:
        keep.append("engine")
    body = np.concatenate([p[1] for p in parts["body"]])
    half, wide = body[:, 2].max(), body[:, 0].max()
    high = np.concatenate([p[1] for p in parts["body"] if p[0] == "paint"])[:, 1].max()
    front, side = -1.0 if rng.random() < 0.65 else 1.0, rng.choice([-1.0, 1.0])
    # un gros choc à un bout, un flanc enfoncé, le toit écrasé
    hits = "presse" if pressed else [
        (np.array([side * wide * rng.uniform(0.1, 0.8), 0.60, front * half]), np.array([1.15, 0.85, 0.95]), np.array([-side * 0.22, 0.10, -front]), rng.uniform(0.16, 0.42)),
        (np.array([-side * wide, 0.62, rng.uniform(-0.7, 0.9)]), np.array([0.8, 0.62, 0.75]), np.array([side, 0.0, 0.1]), rng.uniform(0.05, 0.20)),
        (np.array([side * wide * rng.uniform(0.0, 0.7), high, rng.uniform(0.0, 0.5)]), np.array([1.25, 0.62, 1.45]), np.array([-side * 0.10, -1.0, 0.0]), rng.uniform(0.06, 0.26))]
    groups = {"paint": [[], [], [], 0], "reste": [[], [], [], 0]}
    for name in keep:
        for mat, pos, nor, col, tri, base, metal in parts[name]:
            if mat in SKIP:
                continue
            tri = tri[~(pos[tri][:, :, 1].min(1) > high + 0.008)]          # pas d'antenne : elle fausserait la hauteur des piles
            pos = np.where((pos[:, 1] > high + 0.008)[:, None], pos * [1, 0, 1] + [0, high + 0.008, 0], pos)
            if not len(tri):
                continue
            g = groups["paint" if mat == "paint" else "reste"]
            extra = col
            if mat != "paint":
                tint, flag = dye(mat, base, metal, len(pos))
                extra = np.concatenate([tint, col[:, 1:2], flag], 1)
            q, m = dented(pos, nor, hits, seed)
            g[0].append(q)
            g[1].append(np.concatenate([m, extra], 1))
            g[2].append(tri + g[3])
            g[3] += len(pos)
    out = []
    share = 0.7 if pressed else 1.0
    for name, target, error, weights in (("paint", 9000, 0.010, [0.35] * 3 + [0.15] * 4), ("reste", 8000, 0.016, REST)):
        g = groups[name]
        out.append((name, *light(np.concatenate(g[0]), np.concatenate(g[1]), weights, np.concatenate(g[2]), int(target * share), error)))
    return out, keep


REST = [0.20] * 3 + [0.45] * 3 + [0.10] + [0.5] * 2
TINTS = [[0.42, 0.05, 0.04], [0.10, 0.16, 0.30], [0.62, 0.61, 0.56], [0.10, 0.22, 0.15], [0.32, 0.33, 0.34], [0.05, 0.05, 0.055], [0.55, 0.40, 0.08]]


def turn(yaw, pitch=0.0, roll=0.0):
    cy, sy, cx, sx, cz, sz = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch), np.cos(roll), np.sin(roll)
    return np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]) @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])


def pile(cars, plan, target):
    """Pièces en vrac : [voiture, pièce, rotation, décalage, posée à cette hauteur], toutes dans la matière « reste »."""
    rng = np.random.default_rng(8)
    pos, attrs, tri, at = [], [], [], 0
    for car, slot, spin, shift, floor in plan:
        chunk, tint_of = [], TINTS[rng.integers(len(TINTS))]
        for mat, p, n, col, t, base, metal in cars[car][slot]:
            if mat in SKIP:
                continue
            tint, flag = dye(mat, base, metal, len(p))
            if mat == "paint":
                tint[:], flag[:] = np.sqrt(tint_of), [0.15, 1.0]
            chunk.append((p, n, np.concatenate([tint, col[:, 1:2], flag], 1), t))
        points = np.concatenate([c[0] for c in chunk])
        middle = (points.min(0) + points.max(0)) / 2
        spun = (points - middle) @ spin.T
        lift = np.array([shift[0], floor - spun[:, 1].min(), shift[1]])
        for p, n, extra, t in chunk:
            pos.append((p - middle) @ spin.T + lift)
            attrs.append(np.concatenate([n @ spin.T, extra], 1))
            tri.append(t + at)
            at += len(p)
    return [("reste", *light(np.concatenate(pos), np.concatenate(attrs), REST, np.concatenate(tri), target, 0.010))]


def heaps(cars):
    rng = np.random.default_rng(21)
    names = list(cars)
    engines = [(names[k], "engine", turn(rng.uniform(0, 6.28), 0.0, [0.0, 0.0, 1.45, 0.0, -1.5, 0.12][k]), at, floor)
               for k, (at, floor) in enumerate([((-0.95, -0.35), 0.0), ((-0.10, -0.45), 0.0), ((0.80, -0.30), 0.0), ((-0.50, 0.50), 0.0), ((0.45, 0.55), 0.0), ((-0.35, 0.02), 0.48)])]
    doors = [(names[k % len(names)], "door_l" if k % 3 else "door_r", turn(np.pi / 2 + rng.uniform(-0.05, 0.05), 0.0, 0.0) @ turn(0, 0, 0.23 + 0.012 * k), (rng.uniform(-0.12, 0.12), k * 0.145 - 0.7), 0.0)
             for k in range(10)]
    lids = [(names[(k * 3) % len(names)], "hood", turn(rng.uniform(-0.35, 0.35) + (np.pi if k % 4 == 0 else 0), rng.uniform(-0.04, 0.04), rng.uniform(-0.07, 0.07)),
             (rng.uniform(-0.2, 0.2), rng.uniform(-0.18, 0.18)), 0.02 + k * 0.082) for k in range(8)]
    lids += [(names[k], "fender_l" if k % 2 else "fender_r", turn(rng.uniform(-0.3, 0.3) + np.pi / 2, 0.25 * (-1) ** k, 0.2), (-1.05 + 0.12 * k, 0.1 * k - 0.2), 0.0) for k in range(3)]
    return [("tas_moteurs", pile(cars, engines, 9000)), ("tas_portes", pile(cars, doors, 9000)), ("tas_capots", pile(cars, lids, 6000))]


def write(path, shells):
    blob, views, accs, meshes, nodes = b"", [], [], [], []

    def put(data, kind, target, normalized=False):
        nonlocal blob
        blob += b"\0" * (-len(blob) % 4)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        code = {np.dtype(np.float32): 5126, np.dtype(np.uint32): 5125, np.dtype(np.uint16): 5123}[data.dtype]
        a = {"bufferView": len(views) - 1, "componentType": code, "count": len(data), "type": kind}
        if normalized:
            a["normalized"] = True
        if kind == "VEC3":
            a["min"], a["max"] = data.min(0).tolist(), data.max(0).tolist()
        accs.append(a)
        blob += data.tobytes()
        return len(accs) - 1

    for name, surfaces in shells:
        prims = []
        for kind, pos, attrs, tri in surfaces:
            at = {"POSITION": put(pos.astype(np.float32), "VEC3", 34962)}
            if kind != "ombre":
                nor = attrs[:, :3] / np.maximum(np.linalg.norm(attrs[:, :3], axis=1, keepdims=True), 1e-9)
                at["NORMAL"] = put(nor.astype(np.float32), "VEC3", 34962)
                at["COLOR_0"] = put(np.rint(np.clip(attrs[:, 3:7], 0, 1) * 65535).astype(np.uint16), "VEC4", 34962, True)
            if kind == "reste":
                at["TEXCOORD_0"] = put(attrs[:, 7:9].astype(np.float32), "VEC2", 34962)
            prims.append({"attributes": at, "indices": put(tri.ravel().astype(np.uint32), "SCALAR", 34963), "material": ["paint", "reste", "ombre"].index(kind)})
        meshes.append({"name": name, "primitives": prims})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    doc = {"asset": {"version": "2.0", "generator": "carcasses.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
           "materials": [{"name": "paint"}, {"name": "reste"}, {"name": "ombre"}], "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    head = json.dumps(doc, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(blob)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


if __name__ == "__main__":
    folder, target = sys.argv[1:3]
    shells, cars = [], {}
    for k, model in enumerate(MODELS):
        cars[model] = read(f"{folder}/{model}.glb")
        for v in range(3 if k % 2 == 0 else 2):
            rng = np.random.default_rng(100 * k + v + 3)
            name = f"{model}_{v}" if v < 2 else f"aplatie_{k // 2}"
            surfaces, kept = build(cars[model], rng, 100 * k + v, v == 2)
            shells += [(name, surfaces), ("loin_" + name, far(surfaces)), ("ombre_" + name, [shadow(surfaces)])]
            print(name, " ".join(f"{n} {len(t)}" for n, p, a, t in surfaces), "; loin", " ".join(f"{n} {len(t)}" for n, p, a, t in shells[-2][1]),
                  "; ombre", len(shells[-1][1][0][3]), "; haut %.2f" % max(p[:, 1].max() for _, p, _, _ in surfaces), "sans", ",".join(s for s in PANELS if s in cars[model] and s not in kept))
    for name, surfaces in heaps(cars):
        shells += [(name, surfaces), ("loin_" + name, far(surfaces)), ("ombre_" + name, [shadow(surfaces)])]
        p = surfaces[0][1]
        print(name, len(surfaces[0][3]), "; loin", len(shells[-2][1][0][3]), "; ombre", len(shells[-1][1][0][3]), p.min(0).round(2), p.max(0).round(2))
    write(target, shells)
