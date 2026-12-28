"""Pneus, freins et jantes. Les jantes sont dessinées pour un rayon et une largeur de 1 :
le jeu les met à l'échelle de chaque voiture.

Usage : python3 jantes.py <fichier.glb>
"""
import math
import sys
import warnings

warnings.filterwarnings("ignore")

import bpy  # doit être importé avant bmesh
import numpy as np
from mathutils import Matrix, Vector

from pieces import Part

TAU = 2 * math.pi


def rim_radius(c):
    return c["wheel_r"] * (0.70 if c["wheel_r"] > 0.30 else 0.655)


def revolve(part, profile, mat, seg=48, weld=True):
    """Surface de révolution autour de l'axe X : profil [(x, r)] parcouru de l'extérieur vers l'intérieur."""
    verts, faces = [], []
    m = len(profile)
    for s in range(seg):
        a = TAU * s / seg
        for x, r in profile:
            verts.append((x, r * math.cos(a), r * math.sin(a)))
    for s in range(seg):
        t = (s + 1) % seg
        for k in range(m - 1):
            faces.append([s * m + k, s * m + k + 1, t * m + k + 1, t * m + k])
    part.add(verts, faces, mat, weld=weld)


def build_tire(car):
    """Pneu (flanc bombé, rainures, lettrage), disque de frein et moyeu : tournent avec la roue."""
    c = car.c
    R, W = c["wheel_r"], c["tire_w"]
    rr = rim_radius(c)
    side = R - rr
    prof = [(-W * 0.40, rr - 0.004), (-W * 0.46, rr + 0.006), (-W * 0.515, rr + side * 0.28),
            (-W * 0.535, rr + side * 0.50), (-W * 0.525, rr + side * 0.68), (-W * 0.50, R - side * 0.17),
            (-W * 0.465, R - 0.0075), (-W * 0.425, R - 0.002)]
    for g in (-0.27, -0.09, 0.09, 0.27):
        gx = g * W
        prof += [(gx - 0.0065, R - 0.0003), (gx - 0.0045, R - 0.0085), (gx + 0.0045, R - 0.0085), (gx + 0.0065, R - 0.0003)]
    prof += [(-x, r) for x, r in reversed(prof[:8])]
    tire = Part("tire")
    seg = 64
    verts, faces = [], []
    m = len(prof)
    for s in range(seg):
        a = TAU * s / seg
        for x, r in prof:
            verts.append((x, r * math.cos(a), r * math.sin(a)))
    for s in range(seg):
        t = (s + 1) % seg
        for q in range(m - 1):
            faces.append([s * m + q, t * m + q, t * m + q + 1, s * m + q + 1])
    tire.add(verts, faces, "tire", weld=True)
    # nervures et relief du flanc
    for f, w in ((0.20, 0.0022), (0.62, 0.0018)):
        tire.torus((W * (0.507 if f < 0.4 else 0.531), 0, 0), rr + side * f, w, "tire", axis="x", seg=64, sub=5)
    for block in (0.35, 0.35 + math.pi):
        for q in range(9):
            a = block + (q - 4) * 0.085
            r = rr + side * 0.42
            tire.box((W * 0.532, math.cos(a) * r, math.sin(a) * r), (0.0016, 0.012 if q % 3 else 0.007, side * 0.20),
                     "tire_letters", rot=Matrix.Rotation(a - math.pi / 2, 3, "X"))
    # disque ventilé et moyeu
    disc = rr * 0.80
    for x in (0.02, 0.12):
        tire.cylinder((W * x, 0, 0), disc, 0.007, "brake_disc", axis="x", segments=48)
    tire.cylinder((W * 0.07, 0, 0), disc * 0.94, 0.012, "rim_dark", axis="x", segments=40)
    tire.cylinder((W * 0.17, 0, 0), rr * 0.38, 0.026, "brake_disc", axis="x", segments=32)
    tire.cylinder((W * 0.22, 0, 0), rr * 0.17, 0.030, "rim_dark", axis="x", segments=24)
    tire.cylinder((-W * 0.20, 0, 0), rr * 0.90, 0.008, "rim_dark", axis="x", segments=40)
    return tire


def build_caliper(car):
    """Étrier : fixe, ne tourne pas avec la roue."""
    c = car.c
    W, rr = c["tire_w"], rim_radius(c)
    cal = Part("caliper")
    for k in range(6):
        a = math.radians(147 + k * 11)
        r = rr * 0.66
        cal.box((W * 0.085, math.cos(a) * r, math.sin(a) * r), (0.074, rr * 0.155, rr * 0.27), "caliper", bevel=0.010,
                rot=Matrix.Rotation(a - math.pi / 2, 3, "X"))
    a = math.radians(174)
    cal.cylinder((W * 0.085 + 0.036, math.cos(a) * rr * 0.62, math.sin(a) * rr * 0.62), 0.017, 0.012, "caliper",
                 axis="x", segments=18)
    return cal


# ---------------------------------------------------------------------------
# Jantes : voile dessiné en coordonnées polaires, découpé puis épaissi
# ---------------------------------------------------------------------------

def spokes(theta, n, phase=0.0):
    """Écart angulaire au bras le plus proche."""
    p = TAU / n
    return (theta - phase + p / 2) % p - p / 2


STYLES = {}


def style(name):
    def keep(f):
        STYLES[name] = f
        return f
    return keep


def smin(a, b, k):
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * h * k / 6.0


def smax(a, b, k):
    return -smin(-a, -b, k)


@style("tole")
def steel(r, t):
    d = spokes(t, 12)
    hole = 0.062 - np.hypot(r * d, (r - 0.735) * 0.85)
    x = 0.17 + 0.10 * np.exp(-((r - 0.60) / 0.11) ** 2) - 0.13 * np.clip((r - 0.70) / 0.25, 0, 1) ** 1.5 \
        + 0.05 * np.exp(-(r / 0.20) ** 4)
    return hole, x


@style("enjoliveur")
def hubcap(r, t):
    d = spokes(t, 9)
    slot = smax(np.abs(r - 0.755) - 0.105, r * np.abs(d) - (0.055 + 0.10 * (r - 0.65)), 0.05)
    x = 0.475 - 0.10 * (r - 0.30) ** 2 - 0.05 * np.clip((r - 0.86) / 0.1, 0, 1) ** 2 \
        - 0.030 * np.exp(-((r - 0.36) / 0.022) ** 2) + 0.02 * np.exp(-(r / 0.16) ** 6)
    return -slot, x


@style("batons")
def multi(r, t):
    d = np.abs(spokes(t, 14))
    w = 0.040 + 0.030 * np.clip((r - 0.62) / 0.33, 0, 1) ** 2 + 0.05 * np.exp(-((r - 0.24) / 0.10) ** 2)
    f = r * d - w
    f = smin(f, r - 0.30, 0.10)
    f = smin(f, 0.900 - r, 0.07)
    x = 0.40 - 0.10 * (1 - np.clip((r - 0.25) / 0.65, 0, 1)) ** 2 + 0.02 * np.exp(-(r / 0.2) ** 6)
    return f, x


@style("cinq")
def five(r, t):
    d = np.abs(spokes(t, 5))
    w = 0.115 + 0.055 * np.clip((r - 0.45) / 0.5, 0, 1) ** 1.5
    f = r * np.sin(np.minimum(d, 1.2)) - w
    f = smin(f, r - 0.30, 0.16)
    f = smin(f, 0.900 - r, 0.10)
    groove = 0.035 * np.exp(-((r * d) / 0.035) ** 2) * np.clip((r - 0.38) / 0.12, 0, 1) * np.clip((0.86 - r) / 0.08, 0, 1)
    x = 0.41 - 0.11 * (1 - np.clip((r - 0.22) / 0.65, 0, 1)) ** 2 - groove
    return f, x


@style("etoile")
def star(r, t):
    d = np.abs(spokes(t, 5))
    split = np.clip((r - 0.34) / 0.56, 0, 1)
    f = r * np.abs(d - 0.235 * split ** 0.9) - (0.066 - 0.012 * split)
    f = smin(f, r - 0.33, 0.12)
    f = smin(f, 0.905 - r, 0.07)
    x = 0.42 - 0.13 * (1 - np.clip((r - 0.22) / 0.68, 0, 1)) ** 2
    return f, x


@style("nid")
def mesh(r, t):
    twist = 0.42 * (r - 0.30) / 0.55
    a = r * np.abs(spokes(t - twist, 14)) - 0.022
    b = r * np.abs(spokes(t + twist, 14)) - 0.022
    f = smin(a, b, 0.022)
    f = smin(f, r - 0.27, 0.06)
    f = smin(f, 0.800 - r, 0.03)
    x = 0.33 - 0.05 * (1 - np.clip((r - 0.25) / 0.5, 0, 1)) ** 2
    x = np.where(r > 0.835, 0.33 - 0.20 * np.clip((r - 0.835) / 0.03, 0, 1), x)
    return f, x


@style("turbine")
def fan(r, t):
    d = spokes(t, 8)
    hole = smax(np.abs(r - 0.70) - 0.125, r * np.abs(d - 0.10 * (r - 0.7) / 0.2) - 0.105, 0.09)
    x = 0.43 - 0.05 * np.clip((0.55 - r) / 0.3, 0, 1) - 0.05 * np.exp(-((r - 0.32) / 0.05) ** 2) \
        + 0.05 * (spokes(t, 8) / 0.39) * np.exp(-((r - 0.70) / 0.16) ** 2)
    return -hole, x


@style("lames")
def blades(r, t):
    """Cinq paires de lames fines jusqu'au bord : la jante des voitures d'aujourd'hui."""
    d = spokes(t, 5)
    split = np.clip((r - 0.24) / 0.70, 0, 1)
    f = r * np.abs(np.abs(d) - (0.300 - 0.120 * split)) - (0.036 + 0.010 * split)
    f = smin(f, r - 0.27, 0.07)
    f = smin(f, 0.915 - r, 0.04)
    x = 0.445 - 0.17 * (1 - np.clip((r - 0.20) / 0.72, 0, 1)) ** 2
    return f, x


def face(part, shape, nr=24, nt=140, r0=0.0, r1=0.945, thick=0.12, soft=0.022, round_=0.026, mat="rim"):
    """Voile de jante : grille polaire, découpe le long du dessin, arêtes arrondies, épaisseur."""
    rs = np.concatenate([np.linspace(r0, 0.24, 6)[:-1], np.linspace(0.24, r1, nr - 5)])
    grid = [(r, TAU * j / nt) for r in rs for j in range(nt)]
    pts = np.array(grid)
    val = shape(pts[:, 0], pts[:, 1])[0]
    val = np.where(np.abs(val) < 1e-4, 1e-4, val)
    verts = [tuple(p) for p in pts]
    cache = {}

    def crossing(i, j):
        key = (min(i, j), max(i, j))
        if key not in cache:
            (ra, ta), (rb, tb) = pts[key[0]], pts[key[1]]
            if tb - ta > math.pi:
                ta += TAU
            elif ta - tb > math.pi:
                tb += TAU
            lo, hi = 0.0, 1.0
            sa = val[key[0]] > 0
            for _ in range(16):
                q = (lo + hi) / 2
                v = shape(np.array([ra + (rb - ra) * q]), np.array([ta + (tb - ta) * q]))[0][0]
                if (v > 0) == sa:
                    lo = q
                else:
                    hi = q
            q = (lo + hi) / 2
            cache[key] = len(verts)
            verts.append((ra + (rb - ra) * q, ta + (tb - ta) * q))
        return cache[key]

    faces = []
    for i in range(len(rs) - 1):
        for j in range(nt):
            a, b = i * nt + j, i * nt + (j + 1) % nt
            loop = [a, b, b + nt, a + nt] if rs[i] > 1e-6 else [a, b + nt, a + nt]
            out = []
            for u, v in zip(loop, loop[1:] + loop[:1]):
                if val[u] < 0:
                    out.append(u)
                if val[u] * val[v] < 0:
                    out.append(crossing(u, v))
            if len(out) >= 3:
                faces.append(out)
    pv = np.array(verts)

    def height(r, t):
        f, x = shape(r, t)
        d = np.maximum(-f, 0.0)
        return x - round_ * np.exp(-(d / soft) ** 1.5)

    def place(r, t):
        return np.stack([height(r, t), r * np.cos(t), r * np.sin(t)], -1)
    r, t = pv[:, 0], pv[:, 1]
    p = place(r, t)
    e = 0.004
    f0 = shape(r, t)[0]
    inside = np.minimum(1.0, 1.0)
    dr = (place(r + e, t) - place(np.maximum(r - e, 0), t))
    te = e / np.maximum(r, 0.05)
    dt = (place(r, t + te) - place(r, t - te))
    n = np.cross(dr, dt)
    n[r < 0.01] = (1.0, 0.0, 0.0)
    n *= np.sign(n[:, :1] + 1e-12)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    used = sorted({i for q in faces for i in q})
    local = {g: k for k, g in enumerate(used)}
    mesh = [[local[i] for i in q] for q in faces]
    # les faces doivent regarder vers +X
    q0 = mesh[len(mesh) // 2]
    a, b, c = (p[used][i] for i in q0[:3])
    if np.cross(b - a, c - a)[0] < 0:
        mesh = [q[::-1] for q in mesh]
    part.surface(p[used], n[used], mesh, mat)
    edges = {}
    for q in mesh:
        for a, b in zip(q, q[1:] + q[:1]):
            edges[(a, b)] = True
    pp, nn = p[used], n[used]
    for a, b in edges:
        if (b, a) in edges:
            continue
        e_ = pp[b] - pp[a]
        w = np.cross(e_, np.array([1.0, 0, 0]))
        length = np.linalg.norm(w)
        if length < 1e-9:
            continue
        w = w / length
        back = np.array([thick, 0, 0])
        part.surface([pp[b], pp[a], pp[a] - back, pp[b] - back], [w] * 4, [[0, 1, 2, 3]], mat)


def build_rim(name):
    rim = Part("rim_" + name)
    deep = name == "nid"
    # rebord, creux et tonneau
    revolve(rim, [(0.475, 0.990), (0.488, 0.978), (0.484, 0.962), (0.462, 0.952), (0.430, 0.948),
                  (0.10, 0.925), (-0.36, 0.915), (-0.44, 0.955), (-0.46, 0.985)], "rim", seg=64)
    if name == "enjoliveur":
        face(rim, STYLES[name], r1=0.965, thick=0.05, round_=0.018)
        revolve(rim, [(0.13, 0.94), (0.15, 0.55), (0.18, 0.30), (0.19, 0.0)], "rim_dark", seg=40)
    elif deep:
        face(rim, STYLES[name], nr=26, nt=196, r1=0.80, thick=0.10, soft=0.012, round_=0.018)
        revolve(rim, [(0.30, 0.845), (0.335, 0.830), (0.330, 0.795), (0.27, 0.790)], "rim", seg=64)
        revolve(rim, [(0.462, 0.950), (0.36, 0.905), (0.30, 0.845)], "chrome", seg=64)
        for q in range(28):
            a = TAU * q / 28
            rim.cylinder((0.342, math.cos(a) * 0.822, math.sin(a) * 0.822), 0.0085, 0.012, "chrome", axis="x", segments=6)
    else:
        face(rim, STYLES[name], thick=0.05 if name == "tole" else 0.13)
    # moyeu, cache et écrous
    hub_x = float(STYLES[name](np.array([0.10]), np.array([0.0]))[1][0])
    if name != "enjoliveur":
        n = 4 if name in ("tole", "turbine", "nid") else 5
        for q in range(n):
            a = TAU * (q + 0.5) / n
            y, z = math.cos(a) * 0.205, math.sin(a) * 0.205
            hx = float(STYLES[name](np.array([0.205]), np.array([a]))[1][0])
            rim.cylinder((hx + 0.004, y, z), 0.046, 0.012, "rim_dark", axis="x", segments=18)
            rim.cylinder((hx + 0.035, y, z), 0.030, 0.075, "chrome", axis="x", segments=6)
    cap = "black_plastic" if name in ("tole",) else "rim"
    rim.cylinder((hub_x + 0.012, 0, 0), 0.125, 0.05, cap, axis="x", segments=32, radius2=0.108)
    rim.torus((hub_x + 0.038, 0, 0), 0.085, 0.006, "chrome", axis="x", seg=32, sub=6)
    # valve
    rim.segment((0.38, 0, -0.93), (0.52, 0, -0.875), 0.014, "black_plastic", sides=8)
    return rim


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name in STYLES:
        ob = build_rim(name).build(sharp_angle=40)
        print(name, sum(len(p.vertices) - 2 for p in ob.data.polygons), "triangles")
    bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format="GLB", export_apply=True, export_yup=True)


if __name__ == "__main__":
    main()
