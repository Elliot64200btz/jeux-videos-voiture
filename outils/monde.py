"""Fabrique la région autour du village : relief, routes, champs, forêts, lointain.

Tout est calculé ici une fois pour toutes, puis lu tel quel par le jeu (scripts/world/region.gd).
Repère du jeu : x = est, z = sud, y = altitude (mètres).

Usage : python3 monde.py <dossier de sortie> [image de contrôle.png]
"""
import json
import sys

import numpy as np

X0, Z0 = -1024.0, -1224.0       # coin nord-ouest
SIZE, CELL = 2048.0, 2.0
N = int(SIZE / CELL) + 1
rng = np.random.default_rng(2026)

xs = X0 + np.arange(N) * CELL
zs = Z0 + np.arange(N) * CELL
GX, GZ = np.meshgrid(xs, zs)     # tableaux [ligne z, colonne x]


def fade(t):
    return t * t * t * (t * (6 * t - 15) + 10)


def step(a, b, x):
    return fade(np.clip((x - a) / (b - a), 0.0, 1.0))


def noise(x, z, size, seed):
    """Bruit de gradient, valeurs entre -1 et 1 environ."""
    r = np.random.default_rng(seed)
    ang = r.uniform(0, 2 * np.pi, (256, 256))
    gx, gz = np.cos(ang), np.sin(ang)
    u, v = x / size + 1000.0, z / size + 1000.0
    i, j = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = u - i, v - j
    s, t = fade(fu), fade(fv)
    dot = lambda a, b: gx[(j + b) % 256, (i + a) % 256] * (fu - a) + gz[(j + b) % 256, (i + a) % 256] * (fv - b)
    top = dot(0, 0) * (1 - s) + dot(1, 0) * s
    low = dot(0, 1) * (1 - s) + dot(1, 1) * s
    return (top * (1 - t) + low * t) * 1.5


def fractal(x, z, size, octaves, seed, gain=0.5):
    out, amp, total = 0.0, 1.0, 0.0
    for k in range(octaves):
        out = out + amp * noise(x, z, size / 2 ** k, seed + k)
        total += amp
        amp *= gain
    return out / total


# ---------------------------------------------------------------------------
# Routes : x, z, altitude
# ---------------------------------------------------------------------------
ROADS = {
    "col": {"label": "Route du col", "width": 6.6, "surface": "road", "line": 1, "points": [
        (-80, -96, 0.02), (-80, -118, 0.02), (-82, -140, 0.1), (-98, -190, 2), (-150, -240, 6), (-235, -268, 11), (-320, -290, 17), (-385, -335, 24),
        (-420, -385, 31), (-470, -422, 37), (-545, -436, 43), (-592, -452, 46), (-606, -477, 48.5), (-588, -500, 51), (-540, -508, 54), (-480, -512, 59), (-425, -520, 64),
        (-392, -536, 67.5), (-382, -560, 70), (-396, -584, 72.5), (-430, -596, 75.5), (-490, -602, 80), (-550, -608, 85), (-590, -622, 88.5), (-604, -646, 91), (-588, -670, 93.5),
        (-545, -682, 97), (-490, -690, 101), (-435, -706, 106), (-400, -745, 111), (-404, -805, 117), (-432, -865, 121), (-428, -925, 120), (-385, -975, 115),
        (-320, -1004, 110), (-245, -1012, 103), (-160, -992, 93), (-85, -948, 82), (-10, -895, 72), (70, -850, 62), (160, -818, 52), (255, -800, 43),
        (345, -765, 34), (405, -705, 27), (437, -625, 21), (472, -545, 17), (520, -480, 15), (566, -428, 14)]},
    "zone": {"label": "Route de la zone", "width": 7.6, "surface": "road", "line": 1, "points": [
        (134, 12, 0.02), (160, 12, 0.02), (190, 11, 0.15), (240, 0, 1), (300, -35, 4), (365, -90, 8), (430, -155, 11), (490, -225, 13), (535, -310, 14), (562, -380, 14),
        (580, -430, 14), (615, -446, 14), (645, -448, 14)]},
    "nationale": {"label": "Nationale 107", "width": 8.4, "surface": "road", "line": 2, "points": [
        (800, -342, 14), (804, -315, 14), (815, -270, 13), (848, -190, 12), (878, -90, 10), (890, 30, 8), (880, 150, 6), (845, 260, 4), (770, 345, 2.5),
        (650, 390, 1.6), (500, 401, 0.9), (300, 401, 0.5), (40, 400, 0.4), (-200, 400, 0.9), (-400, 396, 2), (-560, 378, 4), (-690, 330, 7), (-778, 250, 10),
        (-812, 160, 12), (-790, 85, 13), (-735, 38, 14), (-670, 12, 14.5), (-600, -12, 14.5), (-520, -20, 13), (-450, 5, 11), (-380, 34, 8), (-310, 42, 5),
        (-240, 24, 2), (-190, 13, 0.4), (-160, 12, 0.02), (-134, 12, 0.02)]},
    "sud": {"label": "Avenue de la Gare", "width": 7.2, "surface": "road", "line": 1, "points": [
        (58, 94, 0.02), (58, 120, 0.02), (58, 150, 0.02), (56, 200, 0.1), (50, 280, 0.25), (43, 345, 0.35), (40, 394, 0.4)]},
    "piste": {"label": "Piste des Charbonniers", "width": 4.8, "surface": "dirt", "line": 0, "points": [
        (-452, 0, 11), (-456, -25, 11.5), (-472, -70, 13), (-520, -125, 17), (-580, -190, 22), (-640, -262, 29), (-668, -335, 36), (-640, -396, 41), (-590, -426, 44.5), (-560, -434, 44)]},
    "carriere": {"label": "Chemin de la carrière", "width": 5.5, "surface": "dirt", "line": 0, "points": [
        (-300, 398, 0.95), (-300, 370, 1.3), (-300, 345, 1.6), (-300, 318, 1.6)]},
    "belvedere": {"label": "", "width": 6.0, "surface": "road", "line": 0, "points": [
        (-429, -896, 120.7), (-440, -897, 120.9), (-452, -898, 121.0), (-468, -900, 121.0)]},
    "hameau": {"label": "Les Granges", "width": 4.6, "surface": "road", "line": 0, "points": [
        (-634, 0, 14.5), (-636, 12, 14.5), (-639, 26, 14.45), (-640, 48, 14.4)]},
    # accès de Grandval ; chacun finit au bord du boulevard qui fait le tour de la ville (scripts/world/city_plan.gd)
    "ville_n": {"label": "Route de Grandval", "width": 7.6, "surface": "road", "line": 1, "points": [
        (365, -90, 8), (384, -72, 7.6), (404, -46, 6.8), (420, -14, 5.6), (428, 18, 4.5), (430, 40, 4.05), (430, 55, 4.0)]},
    "ville_e": {"label": "Avenue de l'Est", "width": 8.4, "surface": "road", "line": 1, "points": [
        (866.5, 202, 5.1), (840, 202, 4.9), (800, 202, 4.5), (760, 202, 4.1), (712, 202, 4.0)]},
    "ville_s": {"label": "Avenue du Sud", "width": 8.4, "surface": "road", "line": 1, "points": [
        (525, 400.4, 0.95), (525, 385, 1.5), (525, 365, 2.9), (525, 350, 3.8), (525, 341, 4.0)]},
    # chemins des lieux abandonnés (scripts/world/ruins.gd)
    "autodrome": {"label": "Ancien autodrome", "width": 6.4, "surface": "road", "line": 0, "points": [
        (-170, 400, 0.88), (-170, 414, 1.3), (-170, 430, 2.6), (-170, 444, 3.9), (-170, 456, 4.4)]},
    "chateau": {"label": "Allée du château", "width": 4.4, "surface": "dirt", "line": 0, "points": [
        (-320, -290, 17), (-321, -304, 18), (-316, -322, 20.6), (-303, -338, 23.6), (-286, -349, 26.2), (-272, -358, 28.0), (-264, -368, 28.5)]},
    "ancienne": {"label": "", "width": 6.8, "surface": "road", "line": 0, "points": [
        (-812, 160, 12), (-820, 160.5, 12.2), (-830, 161, 12.7), (-842, 161.5, 13.0)]},
}
# ordre de priorité aux carrefours : la première route passe au-dessus et garde son marquage
PRIORITY = ["nationale", "zone", "col", "sud", "piste", "carriere", "belvedere", "hameau", "ville_n", "ville_e", "ville_s", "autodrome", "chateau", "ancienne"]
# Aires planes : centre, demi-tailles (ou rayon), altitude
PADS = [("zone", 760.0, -440.0, 128.0, 108.0, 14.0), ("station", 320.0, 432.0, 46.0, 24.0, 0.55), ("belvedere", -474.0, -900.0, 27.0, 27.0, 121.0),
        ("carriere", -300.0, 262.0, 62.0, 62.0, 1.6), ("hameau", -640.0, 60.0, 40.0, 34.0, 14.4), ("casse", 158.0, 272.0, 90.0, 72.0, 0.30),
        ("ville", 527.5, 198.0, 199.5, 158.0, 4.0),
        ("autodrome", -170.0, 512.0, 122.0, 60.0, 4.5), ("chateau", -262.0, -396.0, 44.0, 34.0, 28.6), ("ancienne", -864.0, 162.0, 26.0, 23.0, 13.1)]
TARDIVES = {"casse", "ville", "ville_n", "ville_e", "ville_s", "autodrome", "chateau", "ancienne"}      # aires et routes ajoutées après coup : elles aplanissent leur terrain sans déplacer les collines d'à côté
OUBLIES = {"autodrome", "chateau", "ancienne"}                       # lieux abandonnés : talus adoucis, l'herbe repousse
# Points de relief hors des routes
RELIEF = [(-480, -780, 128), (-520, -960, 168), (-640, -880, 165), (-700, -700, 135), (-760, -520, 105), (-560, -1130, 185), (-300, -1140, 165), (-100, -1130, 140),
          (150, -1100, 118), (400, -1080, 100), (700, -1100, 95), (1000, -1180, 120), (1000, -800, 75), (980, -500, 45), (1000, -200, 40), (1010, 100, 34), (1000, 400, 34),
          (980, 700, 46), (700, 720, 30), (400, 760, 34), (100, 740, 26), (-200, 760, 34), (-500, 740, 42), (-800, 720, 60), (-1000, 780, 80), (-990, 400, 48), (-1000, 100, 52),
          (-980, -250, 78), (-1000, -600, 120), (-1000, -1000, 170), (-1010, -1200, 190), (-150, -520, 44), (80, -480, 30), (120, -640, 48), (-60, -720, 72), (-200, -780, 96),
          (280, -420, 22), (300, -260, 10), (-250, -480, 46), (-250, -640, 82), (-300, -860, 112), (180, -330, 14), (0, -330, 14), (650, -650, 30), (640, -850, 52), (400, -940, 74),
          (0, -1010, 100), (640, 100, 14), (500, 200, 8), (350, 150, 3), (300, 280, 2), (-500, 200, 9), (-400, 150, 7), (-650, 170, 13), (-150, 270, 2), (180, 280, 2),
          (650, -150, 18), (560, 0, 12), (420, 60, 6), (-380, -120, 14), (-340, -200, 16), (-720, -120, 26), (-820, -60, 32), (-850, 380, 26), (500, 560, 9), (0, 560, 5), (-420, 560, 13)]
for vx in (-220, -110, 0, 110, 220):
    RELIEF += [(vx, -172, 0), (vx, 172, 0)]
for vz in (-85, 0, 85):
    RELIEF += [(-222, vz, 0), (222, vz, 0)]


def spline(points, spacing=4.0):
    """Courbe lisse (Catmull-Rom centripète) échantillonnée à pas constant."""
    p = np.array(points, float)
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        t = [0.0]
        for u, v in ((a, b), (b, c), (c, d)):
            t.append(t[-1] + max(1e-6, np.linalg.norm(v[:2] - u[:2])) ** 0.5)
        s = np.linspace(t[1], t[2], 40, endpoint=False)[:, None]
        a1 = (t[1] - s) / (t[1] - t[0]) * a + (s - t[0]) / (t[1] - t[0]) * b
        a2 = (t[2] - s) / (t[2] - t[1]) * b + (s - t[1]) / (t[2] - t[1]) * c
        a3 = (t[3] - s) / (t[3] - t[2]) * c + (s - t[2]) / (t[3] - t[2]) * d
        b1 = (t[2] - s) / (t[2] - t[0]) * a1 + (s - t[0]) / (t[2] - t[0]) * a2
        b2 = (t[3] - s) / (t[3] - t[1]) * a2 + (s - t[1]) / (t[3] - t[1]) * a3
        out.append((t[2] - s) / (t[2] - t[1]) * b1 + (s - t[1]) / (t[2] - t[1]) * b2)
    dense = np.vstack(out + [p[-1:]])
    d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(dense[:, :2], axis=0), axis=1))])
    n = int(round(d[-1] / spacing))
    at = np.linspace(0, d[-1], n + 1)
    res = np.stack([np.interp(at, d, dense[:, k]) for k in range(3)], 1)
    # profil en long adouci : ni bosses ni cassures
    h = res[:, 2]
    k = np.exp(-0.5 * (np.arange(-9, 10) / 4.0) ** 2)
    k /= k.sum()
    pad = np.pad(h, 9, mode="edge")
    smooth = np.convolve(pad, k, mode="valid")
    w = np.clip(np.minimum(np.arange(n + 1), np.arange(n + 1)[::-1]) / 8.0, 0, 1)
    res[:, 2] = h * (1 - w) + smooth * w
    return res


def curvature(line):
    a, b, c = np.roll(line, 3, 0), line, np.roll(line, -3, 0)
    u, v = b[:, :2] - a[:, :2], c[:, :2] - b[:, :2]
    cross = u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0]
    lens = np.linalg.norm(u, axis=1) * np.linalg.norm(v, axis=1) * np.linalg.norm(c[:, :2] - a[:, :2], axis=1)
    k = 2 * cross / np.maximum(lens, 1e-6)      # > 0 : tourne à droite (z vers le sud)
    k[:3] = k[3]
    k[-3:] = k[-4]
    return np.convolve(np.pad(k, 3, mode="edge"), np.ones(7) / 7, mode="valid")


def plate_spline(pts, gx, gz):
    """Grandes formes du relief : surface lisse passant près de tous les points donnés."""
    p = np.array(pts, float)
    s = 1000.0
    q = p[:, :2] / s
    n = len(p)
    r2 = ((q[:, None] - q[None]) ** 2).sum(-1)
    kern = lambda r: 0.5 * r * np.log(r + 1e-12)
    a = np.zeros((n + 3, n + 3))
    a[:n, :n] = kern(r2) + np.eye(n) * 2e-4
    a[:n, n] = a[n, :n] = 1
    a[:n, n + 1:] = q
    a[n + 1:, :n] = q.T
    w = np.linalg.solve(a, np.concatenate([p[:, 2], [0, 0, 0]]))
    out = np.zeros(gx.shape)
    for i in range(n):
        out += w[i] * kern((gx / s - q[i, 0]) ** 2 + (gz / s - q[i, 1]) ** 2)
    return out + w[n] + w[n + 1] * gx / s + w[n + 2] * gz / s


def upsample(c, n):
    """Agrandit une petite grille par interpolation lisse."""
    m = c.shape[0]
    t = np.linspace(0, m - 1, n)
    i = np.clip(np.floor(t).astype(int), 0, m - 2)
    f = t - i

    def cubic(arr):
        p = np.pad(arr, ((1, 2), (0, 0)), mode="edge")
        p0, p1, p2, p3 = p[i], p[i + 1], p[i + 2], p[i + 3]
        g = f[:, None]
        return p1 + 0.5 * g * (p2 - p0 + g * (2 * p0 - 5 * p1 + 4 * p2 - p3 + g * (3 * (p1 - p2) + p3 - p0)))
    return cubic(cubic(c).T).T


def sample(field, x, z):
    u, v = (np.asarray(x) - X0) / CELL, (np.asarray(z) - Z0) / CELL
    i, j = np.clip(u.astype(int), 0, N - 2), np.clip(v.astype(int), 0, N - 2)
    f, g = u - i, v - j
    return (field[j, i] * (1 - f) + field[j, i + 1] * f) * (1 - g) + (field[j + 1, i] * (1 - f) + field[j + 1, i + 1] * f) * g


def main():
    out = sys.argv[1]
    lines = {name: spline(r["points"]) for name, r in ROADS.items()}
    camber, fades = {}, {}
    for name, line in lines.items():
        rank = PRIORITY.index(name)
        line[:, 2] += 0.030 - 0.005 * rank
        c = np.clip(curvature(line) * 1.1, -0.045, 0.045)
        flat, fade_ = np.ones(len(line)), np.ones(len(line))
        for other, l2 in lines.items():
            if other == name:
                continue
            for e in (l2[0], l2[-1]):               # une route finit ici : pas de dévers
                flat = np.minimum(flat, step(10, 40, np.hypot(line[:, 0] - e[0], line[:, 1] - e[1])))
            if PRIORITY.index(other) < rank:
                d = np.sqrt(((line[:, None, :2] - l2[None, :, :2]) ** 2).sum(-1)).min(1)
                fade_ = np.minimum(fade_, step(ROADS[other]["width"] / 2 + 1.0, ROADS[other]["width"] / 2 + 4.0, d))
        outside = np.maximum(np.maximum(np.abs(line[:, 0]) - 220, 0), np.maximum(np.abs(line[:, 1]) - 170, 0))
        camber[name], fades[name] = c * flat * step(0, 30, outside), fade_

    # --- relief naturel ------------------------------------------------------------
    pts = list(RELIEF)
    for name, r in ROADS.items():
        if name not in TARDIVES:
            pts += [p for p in r["points"][::2]]
    for name, x, z, hx, hz, h in PADS:
        if name in TARDIVES:
            continue
        pts += [(x, z, h), (x - hx, z - hz, h), (x + hx, z - hz, h), (x + hx, z + hz, h), (x - hx, z + hz, h)]
    m = 129
    cx, cz = np.meshgrid(np.linspace(xs[0], xs[-1], m), np.linspace(zs[0], zs[-1], m))
    H = upsample(plate_spline(pts, cx, cz), N)
    village = np.maximum(np.maximum(np.abs(GX) - 220, 0), np.maximum(np.abs(GZ) - 170, 0))
    wild = step(0, 170, village)
    rough = np.clip(H / 90.0, 0.10, 1.0)
    H = H + wild * (rough * 24.0 * fractal(GX, GZ, 330, 6, 5, 0.47) + 1.6 * fractal(GX, GZ, 60, 3, 40))
    ridge = 1 - np.abs(fractal(GX, GZ, 420, 4, 60))
    H = H + wild * step(70, 150, H) * (ridge ** 3 - 0.45) * 42
    H = np.where(H < -1.5, -1.5 + (H + 1.5) * 0.15, H)
    H = H * step(-1.0, 60.0, village)                  # le village reste plat

    # --- aires planes ------------------------------------------------------------------
    for name, x, z, hx, hz, h in PADS:
        if name in ("belvedere", "carriere"):
            d = np.hypot(GX - x, GZ - z) - hx
        else:
            d = np.hypot(np.maximum(np.abs(GX - x) - hx, 0), np.maximum(np.abs(GZ - z) - hz, 0))
        reach = np.clip(np.abs(H - h) * (4.0 if name in OUBLIES else 1.8), 10, 70 if name in OUBLIES else 60)
        t = step(0.0, 1.0, (d - 3.0) / reach)
        H = (h - 0.12) * (1 - t) + H * t
        if name == "carriere":                          # anciens déblais tout autour
            bank = np.exp(-0.5 * ((d - 13.0) / 5.5) ** 2) * (5.0 + 1.5 * noise(GX, GZ, 22, 90))
            gate = 1 - np.exp(-0.5 * ((GX - x) / 13.0) ** 2) * (GZ > z)
            H = H + bank * gate

    # --- terrassement des routes ----------------------------------------------------------
    near = np.full((N, N), 1e9)                          # distance au bord de route le plus proche
    level = np.zeros((N, N))
    reach = 44
    for name, line in lines.items():
        half = ROADS[name]["width"] / 2
        for p, q, bank in zip(line[:-1], line[1:], camber[name]):
            mid = (p + q) / 2
            i0, j0 = int((mid[0] - X0) / CELL), int((mid[1] - Z0) / CELL)
            w = int(reach / CELL) + 2
            sl = (slice(max(0, j0 - w), min(N, j0 + w + 1)), slice(max(0, i0 - w), min(N, i0 + w + 1)))
            gx, gz = GX[sl], GZ[sl]
            d = q - p
            t = np.clip(((gx - p[0]) * d[0] + (gz - p[1]) * d[1]) / (d[0] ** 2 + d[1] ** 2), 0, 1)
            dist = np.hypot(gx - p[0] - t * d[0], gz - p[1] - t * d[1]) - half
            hit = dist < near[sl]
            near[sl] = np.where(hit, dist, near[sl])
            # décalage latéral (> 0 à droite) : le terrain suit le dévers
            lat = ((gz - p[1]) * d[0] - (gx - p[0]) * d[1]) / np.hypot(d[0], d[1])
            level[sl] = np.where(hit, p[2] + t * d[2] - bank * np.clip(lat, -half - 1.5, half + 1.5), level[sl])
    close = near < reach
    spread = np.clip(np.abs(H - level) * 1.55, 7.0, 40.0)
    t = step(0.0, 1.0, (near - 2.6) / spread)
    outside = village > 0.01
    H = np.where(close & outside, (level - 0.24) * (1 - t) + H * t, H)
    # sous le sol du village, la surface est enterrée ; elle le rejoint au bord
    H = np.where(village <= 0.0, -0.6 * step(0.0, 8.0, np.minimum(220 - np.abs(GX), 170 - np.abs(GZ))) - 0.02, H)
    H = H.astype(np.float32)

    gz, gx = np.gradient(H, CELL)
    slope = np.hypot(gx, gz)

    # --- parcelles, bois, sols --------------------------------------------------------------
    cell = 95.0
    ci, cj = np.floor((GX - X0) / cell).astype(int), np.floor((GZ - Z0) / cell).astype(int)
    warp_x = GX + 16 * noise(GX, GZ, 120, 70)
    warp_z = GZ + 16 * noise(GX, GZ, 120, 71)
    r = np.random.default_rng(8)
    gn = int(SIZE / cell) + 4
    jit = r.uniform(0.15, 0.85, (gn, gn, 2))
    kind = r.uniform(0, 1, (gn, gn))
    best, second = np.full((N, N), 1e9), np.full((N, N), 1e9)
    crop = np.zeros((N, N))
    angle = np.zeros((N, N))
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            a, b = np.clip(ci + di, -1, gn - 2), np.clip(cj + dj, -1, gn - 2)
            px = X0 + (a + jit[b, a, 0]) * cell
            pz = Z0 + (b + jit[b, a, 1]) * cell
            d = np.hypot(warp_x - px, warp_z - pz)
            closer = d < best
            second = np.where(closer, best, np.minimum(second, d))
            crop = np.where(closer, kind[b, a], crop)
            best = np.where(closer, d, best)
    border = second - best
    woods = fractal(GX, GZ, 260, 4, 80) + 0.10 * fractal(GX, GZ, 45, 2, 85)
    woods += step(20, 75, H) * 0.42 - 0.02 - 0.25 * np.exp(-0.5 * ((GZ - 400) / 90.0) ** 2) * (GX > -650)
    woods -= 0.4 * step(120, 0, np.hypot(GX - 760, GZ + 440) - 130)
    forest = step(0.05, 0.12, woods) * step(8, 24, near) * (village > 14)
    for name, x, z, hx, hz, h in PADS:
        forest = forest * step(4.0, 14.0, np.hypot(np.maximum(np.abs(GX - x) - hx, 0), np.maximum(np.abs(GZ - z) - hz, 0)))
    steep = step(0.62, 1.0, slope)
    farmland = (H < 60) & (slope < 0.30) & (forest < 0.2)
    crops = np.where(farmland, crop, 0.0)
    verge = 1 - step(0.8, 2.4, near)
    pads = np.ones((N, N))
    for name, x, z, hx, hz, h in PADS:
        d = np.hypot(GX - x, GZ - z) - hx if name in ("belvedere", "carriere") else np.maximum(np.abs(GX - x) - hx, np.abs(GZ - z) - hz)
        pads = np.minimum(pads, step(-1.0, 4.0, d))
    # les lieux abandonnés sont retournés à l'herbe
    wild_pads = np.ones((N, N))
    tufts = fractal(GX, GZ, 9, 2, 140)
    for name, x, z, hx, hz, h in PADS:
        if name in OUBLIES:
            near_pad = np.maximum(np.abs(GX - x) - hx, np.abs(GZ - z) - hz)
            wild_pads = np.where(near_pad < 4.0, 0.0, wild_pads)
            crops = np.where(near_pad < 12.0, 0.0, crops)
    ring = np.abs(np.hypot(np.maximum(np.abs(GX + 170) - 60, 0), GZ - 518) - 36)          # la piste et les stands
    paved = (ring < 6) | ((np.abs(GX + 160) < 55) & (GZ > 454) & (GZ < 480)) | ((np.abs(GX + 864) < 26) & (np.abs(GZ - 162) < 23))
    paved |= (np.abs(GX + 262.5) < 23) & (np.abs(GZ + 417) < 8)
    wild_pads = np.where(paved & (tufts < 0.22), 1.0, wild_pads)
    soil = np.maximum(verge, (1 - pads) * wild_pads)
    splat = np.stack([forest, step(0.0, 5.0, border), np.clip(steep, 0, 1), soil], -1)
    splat = (np.clip(splat, 0, 1) * 255 + 0.5).astype(np.uint8)
    parcels = (np.clip(crops, 0, 1) * 255 + 0.5).astype(np.uint8)

    # --- arbres ---------------------------------------------------------------------------------
    trees = []
    clear = lambda x, z: sample(near, x, z)
    step_f = 6.6
    fx, fz = np.meshgrid(np.arange(X0 + 6, X0 + SIZE - 6, step_f), np.arange(Z0 + 6, Z0 + SIZE - 6, step_f))
    fx = fx + rng.uniform(-2.6, 2.6, fx.shape)
    fz = fz + rng.uniform(-2.6, 2.6, fz.shape)
    fx, fz = fx.ravel(), fz.ravel()
    chance = rng.uniform(0, 1, fx.shape)
    ok = (sample(forest, fx, fz) > 0.5) & (clear(fx, fz) > 4.2) & (sample(slope, fx, fz) < 0.95) & (chance < 0.86)
    high = sample(H, fx, fz)
    pick = rng.uniform(0, 1, fx.shape)
    conifer = step(45, 110, high)
    kinds = np.where(pick < conifer * 0.85, 3, np.where(pick * 7 % 1 < 0.55, 0, 1))
    size = rng.uniform(0.85, 1.55, fx.shape)
    trees.append(np.stack([fx, fz, size, kinds], 1)[ok])
    # haies entre les champs
    hx, hz = np.meshgrid(np.arange(X0 + 5, X0 + SIZE - 5, 4.0), np.arange(Z0 + 5, Z0 + SIZE - 5, 4.0))
    hx, hz = (hx + rng.uniform(-1, 1, hx.shape)).ravel(), (hz + rng.uniform(-1, 1, hz.shape)).ravel()
    u = rng.uniform(0, 1, hx.shape)
    line_ = (sample(border, hx, hz) < 3.0) & (sample(farmland.astype(float), hx, hz) > 0.5) & (clear(hx, hz) > 5.0) & (sample(village, hx, hz) > 12)
    line_ &= sample(pads, hx, hz) > 0.99
    gap = sample(fractal(GX, GZ, 70, 2, 99), hx, hz) > -0.12
    tree_h = line_ & gap & (u < 0.13)
    bush_h = line_ & gap & (u >= 0.13) & (u < 0.80)
    k = np.where(rng.uniform(0, 1, hx.shape) < 0.5, 0, 1)
    trees.append(np.stack([hx, hz, rng.uniform(0.6, 1.1, hx.shape), k], 1)[tree_h])
    bushes = np.stack([hx, hz, rng.uniform(0.8, 1.7, hx.shape), np.full(hx.shape, 4)], 1)[bush_h]
    # alignements d'arbres le long de la nationale
    rows = []
    nat = lines["nationale"]
    kk = curvature(nat)
    for i in range(0, len(nat) - 1, 4):
        d = nat[i + 1, :2] - nat[i, :2]
        d = d / np.linalg.norm(d)
        side = np.array([-d[1], d[0]])
        if not (-640 < nat[i, 0] < 700 and nat[i, 1] > 300) or abs(kk[i]) > 0.004:
            continue
        for s in (-1, 1):
            q = nat[i, :2] + side * s * (ROADS["nationale"]["width"] / 2 + 3.3)
            others = [np.min(np.hypot(line[:, 0] - q[0], line[:, 1] - q[1])) for n_, line in lines.items() if n_ != "nationale"]
            if min(others) < 13 or (260 < q[0] < 380 and q[1] > 400):
                continue
            rows.append((q[0], q[1], rng.uniform(1.15, 1.35), 2))
    trees.append(np.array(rows))
    trees = np.vstack(trees)
    bushes = bushes[sample(slope, bushes[:, 0], bushes[:, 1]) < 0.5]
    plants = np.vstack([trees, bushes])
    # les sapins sont fournis plus grands que les feuillus
    plants[:, 2] *= np.where(plants[:, 3] == 3, 1.05, 1.0)
    y = sample(H, plants[:, 0], plants[:, 1])
    plants = np.column_stack([plants[:, 0], y - 0.12, plants[:, 1], plants[:, 2], plants[:, 3]]).astype(np.float32)
    # obstacles réels : les troncs assez proches d'une route ou d'une aire
    reachable = (clear(plants[:, 0], plants[:, 2]) < 16) | (sample(pads, plants[:, 0], plants[:, 2]) < 1.0)
    solid = plants[(plants[:, 4] != 4) & reachable]

    # --- glissières, balises -----------------------------------------------------------------------
    rails, posts = [], []
    for name, line in lines.items():
        if ROADS[name]["surface"] != "road":
            continue
        half = ROADS[name]["width"] / 2
        d = np.gradient(line[:, :2], axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        side = np.stack([-d[:, 1], d[:, 0]], 1)
        k = curvature(line)
        for s in (-1, 1):
            edge = line[:, :2] + side * s * (half + 1.1)
            drop = line[:, 2] - np.minimum(sample(H, *(line[:, :2] + side * s * (half + 8)).T), sample(H, *(line[:, :2] + side * s * (half + 13)).T))
            outer = np.abs(k) > 0.022
            need = (drop > 2.2) | (outer & (drop > 0.9) & (np.sign(k) == -s))
            need = np.convolve(need.astype(float), np.ones(5), mode="same") > 0
            crossing = np.zeros(len(line), bool)
            for n_, other in lines.items():
                if n_ == name:
                    continue
                for e in (other[0], other[-1]):
                    crossing |= np.hypot(edge[:, 0] - e[0], edge[:, 1] - e[1]) < 13
            crossing |= sample(village, edge[:, 0], edge[:, 1]) < 2
            crossing |= sample(pads, edge[:, 0], edge[:, 1]) < 0.9
            need &= ~crossing
            run = []
            for i in range(len(line) + 1):
                if i < len(line) and need[i]:
                    run.append([round(float(edge[i, 0]), 2), round(float(line[i, 2]), 2), round(float(edge[i, 1]), 2)])
                else:
                    if len(run) >= 4:
                        rails.append(run)
                    run = []
            every = np.where(np.abs(k) > 0.012, 3, 10)
            last = 0
            for i in range(len(line)):
                last += 1
                if last >= every[i] and not crossing[i]:
                    last = 0
                    q = line[i, :2] + side[i] * s * (half + 1.55)
                    posts.append([round(float(q[0]), 2), round(float(sample(H, q[0], q[1])), 2), round(float(q[1]), 2), round(float(np.arctan2(d[i, 0], d[i, 1])), 3)])

    # --- lointain : montagnes au nord, collines ailleurs -----------------------------------------------
    per = 36
    t = np.linspace(0, 1, per, endpoint=False)
    ring = np.concatenate([np.stack([t * SIZE, 0 * t], 1), np.stack([0 * t + SIZE, t * SIZE], 1), np.stack([SIZE - t * SIZE, 0 * t + SIZE], 1), np.stack([0 * t, SIZE - t * SIZE], 1)])
    ring = ring + [X0, Z0]
    center = np.array([X0 + SIZE / 2, Z0 + SIZE / 2])
    scales = np.concatenate([[0.985, 1.0], np.geomspace(1.05, 5.6, 22)])
    far_v = []
    for s in scales:
        q = center + (ring - center) * s
        inside = np.clip(q, [X0, Z0], [X0 + SIZE - 0.01, Z0 + SIZE - 0.01])
        edge_h = sample(H, inside[:, 0], inside[:, 1])
        away = np.hypot(*(q - inside).T)
        north = step(500, -3200, q[:, 1])
        ridges = (1 - np.abs(fractal(q[:, 0], q[:, 1], 1500, 5, 300))) ** 2
        mount = 60 + 90 * fractal(q[:, 0], q[:, 1], 900, 4, 200) + north * (60 + 720 * ridges * step(300, 2600, away))
        blend = step(0, 900, away)
        h = edge_h * (1 - blend) + mount * blend - (6.0 if s < 1 else 0.0)
        far_v.append(np.stack([q[:, 0], h, q[:, 1]], 1))
    far_v = np.array(far_v)
    nr, nc = far_v.shape[:2]
    du = np.roll(far_v, -1, 1) - np.roll(far_v, 1, 1)
    dv = np.gradient(far_v, axis=0)
    nor = np.cross(du, dv)
    nor /= np.maximum(np.linalg.norm(nor, axis=-1, keepdims=True), 1e-9)
    nor *= np.sign(nor[..., 1:2] + 1e-9)
    idx = []
    for i in range(nr - 1):
        for j in range(nc):
            a, b = i * nc + j, i * nc + (j + 1) % nc
            idx += [a, b, b + nc, a, b + nc, a + nc]

    # --- écriture -----------------------------------------------------------------------------------------
    H.tofile(f"{out}/relief.bin")
    splat.tofile(f"{out}/sols.bin")
    parcels.tofile(f"{out}/parcelles.bin")
    up = 1.0 / np.sqrt(1 + gx * gx + gz * gz)
    np.stack([-gx * up, -gz * up], -1).astype(np.float16).tofile(f"{out}/pentes.bin")
    # plantes rangées par case de 32 m puis par espèce, au format des MultiMesh
    ci = np.clip(((plants[:, 0] - X0) / 32).astype(int), 0, 63)
    cj = np.clip(((plants[:, 2] - Z0) / 32).astype(int), 0, 63)
    key = (cj * 64 + ci) * 5 + plants[:, 4].astype(int)
    order = np.argsort(key, kind="stable")
    plants, key = plants[order], key[order]
    yaw = rng.uniform(0, 2 * np.pi, len(plants))
    co, si, sz = np.cos(yaw) * plants[:, 3], np.sin(yaw) * plants[:, 3], plants[:, 3]
    o = np.zeros(len(plants))
    buf = np.stack([co, o, si, plants[:, 0], o, sz, o, plants[:, 1], -si, o, co, plants[:, 2],
                    rng.uniform(0.72, 1.08, len(plants)), plants[:, 4], rng.uniform(0, 1, len(plants)), sz], 1)
    buf.astype(np.float32).tofile(f"{out}/plantes.bin")
    np.searchsorted(key, np.arange(64 * 64 * 5 + 1)).astype(np.int32).tofile(f"{out}/plantes_index.bin")
    solid.astype(np.float32).tofile(f"{out}/troncs.bin")
    tiles = []
    for j in range(16):
        for i in range(16):
            part = H[j * 64:j * 64 + 65, i * 64:i * 64 + 65]
            tiles += [round(float(part.min()), 1), round(float(part.max()), 1)]
    np.concatenate([far_v.reshape(-1, 3), nor.reshape(-1, 3)], 1).astype(np.float32).tofile(f"{out}/lointain.bin")
    np.array(idx, np.int32).tofile(f"{out}/lointain_faces.bin")
    data = {"x0": X0, "z0": Z0, "cell": CELL, "n": N, "roads": {}, "rails": rails, "posts": posts, "tiles": tiles,
            "pads": {p[0]: list(p[1:]) for p in PADS}}
    for name, line in lines.items():
        r = ROADS[name]
        data["roads"][name] = {"label": r["label"], "width": r["width"], "surface": r["surface"], "line": r["line"],
                               "points": [[round(float(a), 3) for a in (p[0], p[2], p[1], c, f, q)]
                                          for p, c, f, q in zip(line, camber[name], fades[name], np.abs(curvature(line)))]}
    json.dump(data, open(f"{out}/region.json", "w"), separators=(",", ":"))
    length = {n: round(float(np.linalg.norm(np.diff(l, axis=0), axis=1).sum())) for n, l in lines.items()}
    grade = {n: round(float(np.max(np.abs(np.diff(l[:, 2])) / 4.0)) * 100, 1) for n, l in lines.items()}
    print("longueurs", length, "total", sum(length.values()))
    print("pentes max %", grade)
    print("arbres", len(trees), "buissons", len(bushes), "troncs solides", len(solid), "glissières", len(rails), sum(len(q) for q in rails), "balises", len(posts))
    print("altitudes", float(H.min()), float(H.max()), "rayon mini", {n: round(float(1 / np.abs(curvature(l)).max()), 1) for n, l in lines.items()})

    if len(sys.argv) > 2:
        from PIL import Image
        light = np.clip(0.55 + (gx * -0.6 + gz * -0.5), 0.15, 1.2)
        img = np.zeros((N, N, 3))
        base = np.where(forest[..., None] > 0.5, [34, 66, 30], [112, 138, 66])
        c = crops[..., None]
        base = np.where((c > 0.45) & (c < 0.64), [186, 158, 84], base)
        base = np.where((c >= 0.64) & (c < 0.80), [120, 92, 62], base)
        img = base * light[..., None]
        img = np.where(steep[..., None] > 0.5, [128, 122, 114], img)
        img = np.where(soil[..., None] > 0.5, [140, 128, 108], img)
        for line in lines.values():
            for p in line:
                i, j = int((p[0] - X0) / CELL), int((p[1] - Z0) / CELL)
                img[max(0, j - 1):j + 2, max(0, i - 1):i + 2] = [235, 235, 230]
        for q in plants[plants[:, 4] == 2]:
            img[int((q[2] - Z0) / CELL), int((q[0] - X0) / CELL)] = [255, 255, 0]
        for run in rails:
            for q in run:
                img[int((q[2] - Z0) / CELL), int((q[0] - X0) / CELL)] = [255, 60, 60]
        img[(village <= 0)] = img[(village <= 0)] * 0.3 + 120
        Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(sys.argv[2])


if __name__ == "__main__":
    main()
