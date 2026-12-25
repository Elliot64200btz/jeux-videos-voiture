"""Matières des épaves et des accidents : corrosion, mousse, tôle froissée, verre brisé.

Usage : python3 -I matieres_epave.py <dossier ambientCG> <dossier_de_sortie>
Toutes les images se répètent sans raccord, sauf fissures.png (une étoile centrée sur le choc).
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

AMB, OUT = sys.argv[1:3]
rng = np.random.default_rng(12)


def load(name, kind="Color", size=1024):
    im = Image.open(glob.glob(f"{AMB}/{name}/*_{kind}.*")[0])
    im = im.convert("RGB" if kind == "Color" else "F" if im.mode.startswith("I") else "L")
    a = np.asarray(im.resize((size, size), Image.LANCZOS) if im.size[0] != size else im, np.float32)
    return a / (255.0 if a.max() <= 255.5 else 65535.0)


def norm(a, lo=1.0, hi=99.0):
    x, y = np.percentile(a, (lo, hi))
    return np.clip((a - x) / (y - x), 0, 1)


def blur(a, s):
    return ndimage.gaussian_filter(a, s, mode="wrap")


def distance(mask, reach):
    """Distance signée au bord des écailles, sans raccord, ramenée à -1..1."""
    n = mask.shape[0]
    m = np.tile(mask, (3, 3))
    d = ndimage.distance_transform_edt(m) - ndimage.distance_transform_edt(~m)
    return np.clip(d[n:2 * n, n:2 * n] / reach, -1, 1)


def fractal(n, base, octaves=5, stretch=1.0, gain=0.55):
    """Bruit fractal parfaitement répétable, filtré dans le domaine des fréquences ; stretch étire à la verticale."""
    fy, fx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, indexing="ij")
    f = np.hypot(fy * stretch, fx)
    power = np.zeros_like(f)
    for o in range(octaves):
        c = base * 2.0 ** o
        power += gain ** o * np.exp(-(((f - c * 0.6) / (c * 0.45)) ** 2)) / c
    power[0, 0] = 0
    noise = np.fft.fft2(rng.standard_normal((n, n)))
    return norm(np.fft.ifft2(noise * power).real.astype(np.float32), 0.2, 99.8)


# --- Corrosion : R étendue des plaques, G piqûres et écailles, B coulures, A craquelures du vernis -------------
c9, c6, c8, c14 = (load(n) for n in ("PaintedMetal009", "PaintedMetal006", "PaintedMetal008", "PaintedMetal014"))
big = blur(c9[..., 1], 1.2) < 0.42
mid = blur(c6[..., 0] - c6[..., 1], 1.0) > -0.02
small = blur(c8[..., 0], 1.0) < 0.62
print("couverture", big.mean().round(2), mid.mean().round(2), small.mean().round(2))
field = np.maximum(distance(big, 110), distance(np.roll(mid, 300, 0), 90) * 0.85 - 0.12)
field = np.maximum(field, distance(np.roll(small, 170, 1), 46) * 0.45 - 0.28)
field = 0.5 + 0.5 * np.clip(field, -1, 1)
pits = norm(load("Rust006", "Displacement") * 0.5 + load("Rust004", "Displacement") * 0.5 + 0.25 * (fractal(1024, 48, 3) - 0.5))
runs = norm(0.62 * fractal(1024, 34, 4, 16.0) + 0.38 * fractal(1024, 90, 2, 20.0))


def cells(n, count, seed, warp=0.0):
    """Cellules de Voronoï répétables : distances au premier et au second germe, numéro du germe."""
    r = np.random.default_rng(seed)
    p = r.random((count, 2)) * n
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    if warp:
        x = x + warp * (fractal(n, 6, 4) - 0.5) * n * 0.12
        y = y + warp * (fractal(n, 6, 4) - 0.5) * n * 0.12
    from scipy.spatial import cKDTree
    all_p = np.concatenate([p + np.array([i, j]) * n for i in (-1, 0, 1) for j in (-1, 0, 1)])
    d, k = cKDTree(all_p).query(np.stack([x.ravel(), y.ravel()], 1), k=2, workers=4)
    return d[:, 0].reshape(n, n), d[:, 1].reshape(n, n), (k[:, 0] % count).reshape(n, n)


f1, f2, _ = cells(1024, 900, 3, 1.0)
g1, g2, _ = cells(1024, 160, 5, 1.0)
crackle = np.maximum(1 - np.clip((f2 - f1) / 2.2, 0, 1), 1 - np.clip((g2 - g1) / 3.0, 0, 1))
Image.fromarray((np.dstack([field, pits, runs, crackle]) * 255).clip(0, 255).astype(np.uint8), "RGBA").save(f"{OUT}/corrosion.png", optimize=True)

# --- Couleur de rouille : brun profond, orange vif par plaques ----------------------------------------------------
old, mean, fresh = load("Rust004") * 1.05, load("Rust005"), load("Rust009")
t = fractal(1024, 5, 5)[..., None]
u = fractal(1024, 14, 4)[..., None]
rust = old * (1 - t) + mean * t
k = np.clip((u - 0.52) * 3.2, 0, 1) * 0.75
rust = rust * (1 - k) + fresh * k * 0.92
Image.fromarray((rust * 255).clip(0, 255).astype(np.uint8)).save(f"{OUT}/rouille.jpg", quality=90)

# --- Mousse : couleur, avec des touffes sèches ----------------------------------------------------------------------
m3, m2 = load("Moss003", size=512), load("Moss002", size=512)
t = fractal(512, 6, 4)[..., None]
moss = m3 * 0.95 * (1 - t) + m2 * t * np.array([1.12, 0.98, 0.80], np.float32)
dry = np.clip((fractal(512, 9, 4)[..., None] - 0.66) * 4, 0, 1)
moss = moss * (1 - dry * 0.6) + np.array([0.36, 0.30, 0.14], np.float32) * dry * 0.6 * (0.6 + 0.8 * moss.mean(axis=2, keepdims=True) / moss.mean())
grey = moss.mean(axis=2, keepdims=True)                     # une mousse de carrosserie est sombre, vert olive, jamais vert pomme
moss = (grey + (moss - grey) * 0.62) * np.array([0.86, 0.76, 0.78], np.float32)
Image.fromarray((moss * 255).clip(0, 255).astype(np.uint8)).save(f"{OUT}/mousse.jpg", quality=90)

# --- Tôle froissée : RG pente, B hauteur, A arête vive -------------------------------------------------------------------
n = 512
h = np.zeros((n, n), np.float32)
for count, amp, seed, sign in ((9, 1.0, 21, 1), (30, 0.46, 22, -1), (110, 0.15, 23, 1), (420, 0.035, 24, -1)):
    a, b, who = cells(n, count, seed, 1.1)
    ridge = (b - a) / np.sqrt(n * n / count)                      # 0 sur l'arête, monte vers le germe
    tilt = np.random.default_rng(seed + 50).uniform(-1, 1, count)[who]
    h += amp * sign * (np.minimum(ridge, 0.9) + 0.25 * tilt * np.clip(ridge * 3, 0, 1))
h = norm(h, 0.1, 99.9)
soft = blur(h, 0.9)
gx = (np.roll(soft, -1, 1) - np.roll(soft, 1, 1)) * n / 2
gy = (np.roll(soft, -1, 0) - np.roll(soft, 1, 0)) * n / 2
print("pentes", np.percentile(np.hypot(gx, gy), (50, 90, 99)).round(2))
scale = 1 / 16.0
bend = np.abs(ndimage.laplace(blur(h, 1.4), mode="wrap"))
crease = norm(bend, 50, 99.2)
Image.fromarray((np.dstack([0.5 + gx * scale, 0.5 + gy * scale, h, crease]) * 255).clip(0, 255).astype(np.uint8), "RGBA").save(f"{OUT}/froisse.png", optimize=True)

# --- Pare-brise feuilleté : R fissures, G verre écrasé, B éclat propre à chaque morceau --------------------------------------
N = 2048
im = Image.new("L", (N, N), 0)
dr = ImageDraw.Draw(im)
C = N / 2
rays = []
count = 23
for i in range(count):
    a = 2 * np.pi * (i + rng.uniform(-0.36, 0.36)) / count
    reach = rng.uniform(0.45, 0.98) * C if i % 3 else rng.uniform(0.80, 0.99) * C
    pts, r, bent = [], C * 0.018, a
    while r < reach:
        pts.append((C + np.cos(bent) * r, C + np.sin(bent) * r, r, bent))
        r += rng.uniform(18, 62)
        bent += rng.normal(0, 0.020)
    rays.append(pts)
    for (x0, y0, r0, _), (x1, y1, *_ ) in zip(pts, pts[1:]):
        dr.line([(x0, y0), (x1, y1)], fill=255, width=max(2, int(6 * (1 - r0 / C) + 2)))
    if rng.random() < 0.55 and len(pts) > 8:                       # fourche
        x, y, r, bent = pts[rng.integers(4, len(pts) - 3)]
        bent += rng.choice((-1, 1)) * rng.uniform(0.25, 0.6)
        for _ in range(rng.integers(3, 9)):
            q = (x + np.cos(bent) * 46, y + np.sin(bent) * 46)
            dr.line([(x, y), q], fill=215, width=3)
            x, y = q
            bent += rng.normal(0, 0.06)


def at(ray, r):
    rs = [p[2] for p in ray]
    if r > rs[-1]:
        return None
    a = np.interp(r, rs, [p[3] for p in ray])
    return C + np.cos(a) * r, C + np.sin(a) * r


r = 0.030 * C
while r < 0.86 * C:                                              # cercles brisés, de rayon en rayon
    keep = 1.0 if r < 0.22 * C else np.clip(1.05 - r / C, 0.12, 0.85)
    for i in range(count):
        if rng.random() < keep:
            p, q = at(rays[i], r * rng.uniform(0.88, 1.12)), at(rays[(i + 1) % count], r * rng.uniform(0.88, 1.12))
            if p and q:
                mx, my = (p[0] + q[0]) / 2, (p[1] + q[1]) / 2
                pull = rng.uniform(0.00, 0.07)
                m = (mx + (mx - C) * pull, my + (my - C) * pull)
                dr.line([p, m, q], fill=int(235 - 90 * r / C), width=max(2, int(5 - 3 * r / C)))
    r *= rng.uniform(1.16, 1.36)
lines = np.asarray(im.filter(ImageFilter.GaussianBlur(0.8)).resize((1024, 1024), Image.LANCZOS), np.float32) / 255
y, x = np.mgrid[0:1024, 0:1024]
rad = np.hypot(x - 512, y - 512) / 512
grit = fractal(1024, 90, 3)
crushed = np.clip((0.085 + 0.05 * (fractal(1024, 12, 3) - 0.5) - rad) * 26, 0, 1) * (0.45 + 0.75 * grit)
halo = np.clip(0.30 - rad, 0, 1) * 1.1 * (fractal(1024, 40, 3) > 0.62)
lab, k = ndimage.label(np.asarray(im.resize((1024, 1024), Image.LANCZOS)) < 60)
shade = np.random.default_rng(4).random(k + 1).astype(np.float32)
shade[0] = 0.5
piece = blur(shade[lab], 0.7)
fade = np.clip((1.0 - rad) * 7, 0, 1)
Image.fromarray((np.dstack([lines * fade, np.maximum(crushed, halo), 0.5 + (piece - 0.5) * fade]) * 255).clip(0, 255).astype(np.uint8), "RGB").save(f"{OUT}/fissures.png", optimize=True)

# --- Verre trempé : petits dés, R joints, G teinte du morceau, B bord plus épais --------------------------------------------------
a, b, who = cells(512, 620, 9)
edge = 1 - np.clip((b - a - 0.4) / 1.8, 0, 1)
tone = np.random.default_rng(2).random(620)[who]
Image.fromarray((np.dstack([edge, tone, np.clip((b - a) / 9, 0, 1)]) * 255).clip(0, 255).astype(np.uint8), "RGB").save(f"{OUT}/verre_trempe.png", optimize=True)

# --- Aperçu -----------------------------------------------------------------------------------------------------------------------
light = np.array([0.5, 0.45, 0.74])
nz = 1 / np.sqrt(1 + (gx * 0.28) ** 2 + (gy * 0.28) ** 2)
lit = np.clip((-gx * 0.28 * light[0] - gy * 0.28 * light[1] + light[2]) * nz, 0, 1)
tile = lambda a: np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).convert("RGB").resize((440, 440)))
row1 = [tile(field), tile((field + 0.10 * (pits - 0.5) > 0.60).astype(float)), tile(pits), tile(runs)]
row2 = [tile(rust), tile(moss), tile(np.tile(lit, (2, 2))), tile(crease)]
row3 = [tile(lines), tile(np.maximum(crushed, halo)), tile(piece), tile(edge)]
Image.fromarray(np.vstack([np.hstack(r) for r in (row1, row2, row3)])).save(os.path.join(os.environ.get("ATELIER", "/home/user/atelier"), "matieres.png"))
