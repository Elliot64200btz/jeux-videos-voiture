"""Les mêmes voitures vues de loin : silhouette soudée puis simplifiée, roues comprises, en deux matières seulement.
De près, une voiture demande plus de cent objets à la carte graphique ; de loin, elle n'en demande plus que deux.

Usage : python3 voitures_loin.py <dossier des voitures> <sortie.glb>
« <voiture> » : au-delà de 30 m. « <voiture>_fond » : au-delà de 80 m. « <voiture>_ombre » : ne sert qu'à porter l'ombre.
Matière « paint » : tôle peinte (mêmes couleurs de sommets que les voitures).
Matière « reste » : tout le reste. Couleur (racine carrée) et ombre dans la couleur du sommet ; dans l'UV, x : métal,
y : 0 mat, 1 verre, 2 phare, 3 feu arrière, 4 jante, 5 clignotant.
"""
import glob
import json
import os
import sys
from multiprocessing import Pool

import bpy  # noqa: F401  (fournit mathutils)
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

import carcasses
from carcasses import light, read

PARTS = ["body", "hood", "trunk", "door_l", "door_r", "door_rl", "door_rr", "fender_l", "fender_r", "bumper_f", "bumper_r",
         "headlight_l", "headlight_r", "taillight_l", "taillight_r", "floor"]
SKIP = {"needle", "dial", "screen", "tire_letters", "bulb", "tag_yellow", "cable_red", "headliner", "lamp_shell", "caliper", "brake_disc"}
KIND = {"glass": 1.0, "frit": 1.0, "lens": 2.0, "reflector": 2.0, "lamp_white": 2.0, "taillight": 3.0, "indicator": 5.0}
COLORS = {"glass": [0.040, 0.050, 0.055], "lens": [0.50, 0.52, 0.54], "reflector": [0.50, 0.52, 0.54], "plate": [0.62, 0.62, 0.60],
          "indicator": [0.55, 0.22, 0.02], "mirror": [0.25, 0.27, 0.30]}


def wheel(info, side, steps=18):
    """Roue simple : bande de roulement, flanc bombé, jante creuse et moyeu."""
    r, w, rim = info["tire_radius"], info["tire_width"] * 0.5, info["rim_radius"] * 1.02
    # profil : (demi-largeur, rayon, matière) de l'intérieur vers l'extérieur
    rubber, metal, dark = ([0.012] * 3, 0.0, 0.0), ([0.6] * 3, 0.85, 4.0), ([0.008] * 3, 0.0, 0.0)
    rings = [((-w * 0.92, r * 0.90), (-w * 0.80, r), rubber), ((-w * 0.80, r), (w * 0.80, r), rubber), ((w * 0.80, r), (w, r * 0.88), rubber),
             ((w, r * 0.88), (w * 0.93, rim), rubber), ((w * 0.93, rim), (w * 0.86, rim * 0.90), metal), ((w * 0.86, rim * 0.90), (w * 0.55, rim * 0.80), dark),
             ((w * 0.55, rim * 0.80), (w * 0.72, rim * 0.22), metal), ((w * 0.72, rim * 0.22), (w * 0.72, 0.0), metal)]
    if steps < 12:                       # très loin : une bande, un flanc, un disque
        rings = [((-w * 0.9, r), (w * 0.85, r), rubber), ((w * 0.85, r), (w * 0.95, rim), rubber), ((w * 0.72, rim), (w * 0.72, 0.0), metal)]
    pos, nor, col, tri = [], [], [], []
    at = 0
    a = np.arange(steps + 1) / steps * 2 * np.pi
    turn = np.stack([np.zeros_like(a), np.cos(a), np.sin(a)], 1)
    for (x0, r0), (x1, r1), (tint, shine, kind) in rings:
        n = np.array([r0 - r1, x1 - x0])
        n = n / np.linalg.norm(n)
        for x, rr in ((x0, r0), (x1, r1)):
            pos.append(turn * rr + [x, 0, 0])
            nor.append(turn * n[1] + [n[0], 0, 0])
            col.append(np.tile(np.sqrt(np.array(tint)).tolist() + [0.62 if kind != 4.0 else 0.85, shine, kind], (steps + 1, 1)))
        i = np.arange(steps)
        quad = np.stack([i, i + 1, i + steps + 1, i + 1, i + steps + 2, i + steps + 1], 1).reshape(-1, 3) + at
        tri.append(quad)
        at += 2 * (steps + 1)
    pos, nor, col, tri = np.concatenate(pos), np.concatenate(nor), np.concatenate(col), np.concatenate(tri)
    # sens des facettes : vers l'extérieur
    face = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    flip = (face * nor[tri[:, 0]]).sum(1) < 0
    tri[flip] = tri[flip][:, ::-1]
    if side < 0:
        pos, nor, tri = pos * [-1, 1, 1], nor * [-1, 1, 1], tri[:, ::-1]
    return pos, np.concatenate([nor, col], 1), tri


def kinds(extra):
    """Ce qui distingue deux matières : la teinte (les noirs se valent) et la sorte. L'ombre, elle, varie d'un point à l'autre."""
    return np.concatenate([np.round(extra[:, :3] * 2.4), np.round(extra[:, 5:] * 2)], 1) if extra.shape[1] == 6 else np.zeros((len(extra), 1))


def smooth(pos, attrs, tri, cell, crease):
    """Recolle les points voisins de même couleur. Une arête ne reste vive que si ses deux faces tournent de plus de crease degrés."""
    nor, extra = attrs[:, :3] / np.maximum(np.linalg.norm(attrs[:, :3], axis=1, keepdims=True), 1e-9), attrs[:, 3:]
    key = np.concatenate([np.round(pos / cell), kinds(extra)], 1)
    _, spot = np.unique(key, axis=0, return_inverse=True)
    spot = spot.ravel()
    order, limit = np.argsort(spot, kind="stable"), np.cos(np.radians(crease))
    back = np.empty(len(pos), np.int64)
    made, last, heads = 0, -1, []
    for i in order:
        if spot[i] != last:
            last, heads = spot[i], []
        n = nor[i]
        for head in heads:
            c = head[0]
            if n[0] * c[0] + n[1] * c[1] + n[2] * c[2] > limit * head[1]:
                back[i] = head[2]
                head[0] = c + n
                head[1] = float(np.sqrt((head[0] ** 2).sum()))
                break
        else:
            heads.append([n.copy(), 1.0, made])
            back[i] = made
            made += 1
    count = np.bincount(back, minlength=made).astype(float)[:, None]
    mean = lambda a: np.stack([np.bincount(back, a[:, k], minlength=made) for k in range(a.shape[1])], 1) / count
    p, n, e = mean(pos), mean(nor), mean(extra)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    t = back[tri]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    return p, np.concatenate([n, e], 1), t


def main_pieces(pos, attrs, tri, area, thin):
    """Oublie les morceaux trop petits ou trop fins pour se voir de loin : agrafes, joints, lamelles."""
    _, spot = np.unique(np.concatenate([np.round(pos, 3), kinds(attrs[:, 3:])], 1), axis=0, return_inverse=True)
    t = spot.ravel()[tri]
    n = t.max() + 1
    links = coo_matrix((np.ones(len(t) * 2), (np.concatenate([t[:, 0], t[:, 1]]), np.concatenate([t[:, 1], t[:, 2]]))), (n, n))
    _, group = connected_components(links, directed=False)
    group = group[t[:, 0]]
    size = np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1) / 2
    total = np.bincount(group, size)
    low, high = np.full((len(total), 3), 1e9), np.full((len(total), 3), -1e9)
    for k in range(3):
        np.minimum.at(low, group, pos[tri[:, k]])
        np.maximum.at(high, group, pos[tri[:, k]])
    length = np.linalg.norm(np.maximum(high - low, 0), axis=1)
    keep = (total > area) & (total / np.maximum(length, 1e-6) > thin)
    return pos, attrs, tri[keep[group]]


def surfaces(parts, info):
    groups = {"paint": [[], [], [], 0], "reste": [[], [], [], 0]}

    def add(kind, pos, attrs, tri):
        g = groups[kind]
        g[0].append(pos)
        g[1].append(attrs)
        g[2].append(tri + g[3])
        g[3] += len(pos)

    for name in PARTS:
        for mat, pos, nor, col, tri, base, metal in parts.get(name, []):
            if mat in SKIP or not len(tri):
                continue
            if mat == "paint":
                add("paint", pos, np.concatenate([nor, col], 1), tri)
                continue
            tint = np.tile(np.sqrt(np.array(COLORS.get(mat, base), float)), (len(pos), 1))
            flag = np.tile([0.9 if mat in ("chrome", "aluminium") else 0.0, KIND.get(mat, 0.0)], (len(pos), 1))
            shade = np.maximum(col[:, 1:2], 0.92) if KIND.get(mat, 0.0) else col[:, 1:2]      # l'ombre au fond d'un phare ne compte plus
            add("reste", pos, np.concatenate([nor, tint, shade, flag], 1), tri)
    return {k: (np.concatenate(g[0]), np.concatenate(g[1]), np.concatenate(g[2])) for k, g in groups.items()}


def seen(groups, spacing=0.016):
    """Ne garde que les facettes visibles du dehors : doublures, dessous de capot et habitacle ne servent à rien de loin."""
    kinds = list(groups)
    pos = np.concatenate([groups[k][0] for k in kinds])
    start = np.cumsum([0] + [len(groups[k][0]) for k in kinds])
    tri = np.concatenate([groups[k][2] + start[i] for i, k in enumerate(kinds)])
    tree = BVHTree.FromPolygons(pos.tolist(), tri.tolist())
    votes = np.zeros(len(tri), np.int64)          # positif : vue par sa bonne face
    hit = np.zeros(len(tri), bool)
    for up, turns in ((-6, 12), (4, 24), (18, 16), (42, 10), (75, 4)):
        for k in range(turns):
            a, e = 2 * np.pi * (k + 0.37) / turns, np.radians(up)
            back = np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)])
            side = np.array([np.cos(a), 0.0, -np.sin(a)])
            top = np.cross(back, side)
            u, v = pos @ side, pos @ top
            way = Vector(-back)
            far = back * ((pos @ back).max() + 0.5)
            for x in np.arange(u.min() + spacing * 0.5, u.max(), spacing):
                for y in np.arange(v.min() + spacing * 0.5, v.max(), spacing):
                    _, normal, found, _ = tree.ray_cast(Vector(side * x + top * y + far), way)
                    if found is not None:
                        hit[found] = True
                        votes[found] += 1 if normal.dot(way) < 0 else -1
    # les petites facettes prises entre deux rayons : gardées quand tous leurs sommets sont vus
    _, spot = np.unique(np.round(pos, 4), axis=0, return_inverse=True)
    spot = spot.ravel()
    shown = np.zeros(spot.max() + 1, bool)
    shown[spot[tri[hit]].ravel()] = True
    hit |= shown[spot[tri]].all(1)
    out, at = {}, 0
    for k in kinds:
        n = len(groups[k][2])
        t = groups[k][2].copy()
        wrong = votes[at:at + n] < 0
        t[wrong] = t[wrong][:, ::-1]
        out[k] = (groups[k][0], groups[k][1], t[hit[at:at + n]])
        at += n
    return out


def wheels(info, steps):
    x, f = info["track"] * 0.5, -info["front_axle"]
    out, at = ([], [], []), 0
    for px, pz in ((-x, f), (x, f), (-x, f + info["wheelbase"]), (x, f + info["wheelbase"])):
        p, a, t = wheel(info, np.sign(px), steps)
        out[0].append(p + [px, info["tire_radius"], pz])
        out[1].append(a)
        out[2].append(t + at)
        at += len(p)
    return [np.concatenate(o) for o in out]


def join(a, b):
    return np.concatenate([a[0], b[0]]), np.concatenate([a[1], b[1]]), np.concatenate([a[2], b[2] + len(a[0])]).astype(np.uint32)


def reshade(pos, attrs, tri, source, radius):
    """Reprend l'orientation de la vraie tôle autour de chaque coin de facette : les reflets restent justes sur une forme simplifiée."""
    where, turned, faces = source
    a, b, c = (where[faces[:, k]] for k in range(3))
    flat = np.cross(b - a, c - a)
    flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-12)
    corner = faces.ravel()
    n = turned[corner]
    n = n * np.where((n * np.repeat(flat, 3, 0)).sum(1, keepdims=True) < 0, -1.0, 1.0)      # facette retournée : sa normale aussi
    tree = cKDTree(where[corner])
    a, b, c = (pos[tri[:, k]] for k in range(3))
    face = np.cross(b - a, c - a)
    keep = np.linalg.norm(face, axis=1) > 1e-9
    tri, face = tri[keep], face[keep] / np.linalg.norm(face[keep], axis=1, keepdims=True)
    ends, sides = tri.ravel(), np.repeat(face, 3, 0)
    far_, near = tree.query(pos[ends], k=48, distance_upper_bound=radius)
    found = far_ < radius
    m = n[np.where(found, near, 0)]
    w = np.where(found, (1 - far_ / radius).clip(0) + 0.02, 0) * ((m * sides[:, None, :]).sum(2) > 0.70)
    mean = (m * w[:, :, None]).sum(1)
    size = np.linalg.norm(mean, axis=1, keepdims=True)
    mean = np.where(size > 1e-6, mean / np.maximum(size, 1e-9), sides)
    key = np.concatenate([ends[:, None], np.round(mean * 14)], 1)
    _, first, back = np.unique(key, axis=0, return_index=True, return_inverse=True)
    back = back.ravel()
    count = np.bincount(back).astype(float)[:, None]
    soft = np.stack([np.bincount(back, mean[:, k]) for k in range(3)], 1) / count
    soft /= np.maximum(np.linalg.norm(soft, axis=1, keepdims=True), 1e-9)
    return pos[ends[first]], np.concatenate([soft, attrs[ends[first], 3:]], 1), back.reshape(-1, 3).astype(np.uint32)


def level(groups, info, cell, crease, error, area, thin, steps):
    out = []
    for i, kind in enumerate(("paint", "reste")):
        weights = [0.05] * 3 + [0.03] * 4 if kind == "paint" else [0.03] * 3 + [0.25] * 3 + [0.02] + [0.10, 0.20]
        pos, attrs, tri = smooth(*main_pieces(*groups[kind], area, thin), cell, crease)
        got = light(pos, attrs, weights, tri, 300, error[i])
        got = reshade(*got, (groups[kind][0], groups[kind][1][:, :3], groups[kind][2]), 0.05 if steps > 12 else 0.10)
        if kind == "reste":
            got = join(got, wheels(info, steps))
        out.append((kind, *got))
    return out


def shadow(groups):
    """Coque sans les vitres, un peu rentrée pour que l'ombre ne tache pas la tôle."""
    pos, nor, tri, at = [], [], [], 0
    for kind in ("paint", "reste"):
        p, a, t = main_pieces(*groups[kind], 0.004, 0.015)
        if kind == "reste":
            t = t[np.isin(np.round(a[t[:, 0], 8]), (0, 3, 5)) & ~((a[t[:, 0], 3] > 0.7) & (a[t[:, 0], 8] == 0))]      # ni verre, ni phare, ni plaque
        pos.append(p)
        nor.append(a[:, :3])
        tri.append(t + at)
        at += len(p)
    pos, nor, tri = np.concatenate(pos), np.concatenate(nor), np.concatenate(tri)
    _, back = np.unique(np.round(pos / 0.014), axis=0, return_inverse=True)
    back = back.ravel()
    count = np.bincount(back).astype(float)[:, None]
    pos, nor = (np.stack([np.bincount(back, a[:, k]) for k in range(3)], 1) / count for a in (pos, nor))
    nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 0.35)
    tri = back[tri]
    tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]
    pos, nor, tri = light(pos, nor, [0.004] * 3, tri, 300, 0.012)
    return ("ombre", pos - nor * 0.024, np.zeros((len(pos), 1)), tri)


def one(path):
    name = os.path.basename(path)[:-5]
    info = json.load(open(path))
    groups = surfaces(read(path[:-5] + ".glb"), info)
    kept = seen(groups)
    near = level(kept, info, 0.010, 42, (0.011, 0.018), 0.0015, 0.008, 14)
    deep = level(kept, info, 0.030, 62, (0.032, 0.040), 0.010, 0.030, 8)
    text = "%-10s %d facettes, %d visibles ; " % (name, sum(len(g[2]) for g in groups.values()), sum(len(g[2]) for g in kept.values()))
    cast = [shadow(kept)]
    return [(name, near), (name + "_fond", deep), (name + "_ombre", cast)], text + " ; ".join(" ".join(f"{k} {len(t)}/{len(p)}" for k, p, a, t in s) for s in (near, deep, cast))


if __name__ == "__main__":
    folder, target = sys.argv[1:3]
    only = sys.argv[3:]
    paths = [p for p in sorted(glob.glob(f"{folder}/*.json")) if not only or os.path.basename(p)[:-5] in only]
    shells = []
    with Pool(min(3, len(paths))) as pool:
        for made, text in pool.imap(one, paths):
            print(text, flush=True)
            shells += made
    carcasses.write(target, shells)
