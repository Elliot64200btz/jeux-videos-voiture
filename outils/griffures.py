"""Griffures de carrosserie : longues rayures presque parallèles, laissées par un mur, un poteau ou le bitume.

Usage : python3 griffures.py <image de sortie>
R : entailles qui enlèvent la peinture (plus c'est clair, plus elles apparaissent tôt)
G : fines rayures du vernis    B : traînées de matière frottée
L'image se répète sans raccord ; les rayures courent dans le sens de la largeur.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

N, K = 1024, 3                     # taille finale, suréchantillonnage
rng = np.random.default_rng(77)
W = N * K


def stroke(draw, x, y, length, slope, bow, width, value):
    """Une rayure effilée aux deux bouts, légèrement courbe, recopiée aux bords pour le raccord."""
    steps = max(6, int(length / (26 * K)))
    t = np.linspace(0, 1, steps + 1)
    px = x + t * length
    py = y + (t - 0.5) * slope * length + bow * length * (t * t - t)
    thick = width * np.clip(np.minimum(t * 7, (1 - t) * 4), 0.25, 1) * rng.uniform(0.75, 1.15, steps + 1)
    fade = np.clip(np.minimum(t * 9, (1 - t) * 5), 0.15, 1)
    for ox in (0, -W, W):
        if px[-1] + ox < 0 or px[0] + ox > W:
            continue
        for oy in (0, -W, W):
            if max(py) + oy < -20 or min(py) + oy > W + 20:
                continue
            for i in range(steps):
                # le trait saute par endroits : la tôle n'est jamais plane
                if rng.random() < 0.015:
                    continue
                v = int(255 * value * (fade[i] + fade[i + 1]) * 0.5)
                draw.line([px[i] + ox, py[i] + oy, px[i + 1] + ox, py[i + 1] + oy], fill=v, width=max(1, int(round(thick[i]))))


def layer(paint):
    im = Image.new("L", (W, W), 0)
    paint(ImageDraw.Draw(im))
    return np.asarray(im.resize((N, N), Image.LANCZOS), np.float32) / 255


def gouges(d):
    for _ in range(120):
        # un râteau : la même aspérité laisse plusieurs traits voisins
        x, y = rng.uniform(0, W, 2)
        length, slope = rng.uniform(0.18, 0.85) * W, rng.normal(0, 0.030)
        bow, value = rng.normal(0, 0.012), rng.uniform(0.35, 1.0)
        for _ in range(rng.integers(1, 9)):
            y += rng.uniform(3, 20) * K * 0.5
            stroke(d, x + rng.uniform(-0.06, 0.06) * W, y, length * rng.uniform(0.35, 1.05), slope + rng.normal(0, 0.004), bow,
                   rng.choice([1.2, 1.8, 2.8, 5.0], p=[0.42, 0.32, 0.19, 0.07]) * K, value * rng.uniform(0.6, 1.0))


def hairlines(d):
    for _ in range(1500):
        stroke(d, *rng.uniform(0, W, 2), rng.uniform(0.04, 0.42) * W, rng.normal(0, 0.05), rng.normal(0, 0.01),
               rng.uniform(0.7, 1.4) * K, rng.uniform(0.3, 1.0))


deep, fine = layer(gouges), layer(hairlines)
smear = gaussian_filter(rng.standard_normal((N, N)), (5, 70), mode="wrap")
smear += 0.8 * gaussian_filter(rng.standard_normal((N, N)), (15, 130), mode="wrap") * 3
lo, hi = np.percentile(smear, (3, 97))
smear = np.clip((smear - lo) / (hi - lo), 0, 1)
out = np.dstack([deep, fine, smear])
Image.fromarray((out * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGB").save(sys.argv[1], optimize=True)
print("entailles", (deep > 0.3).mean().round(3), "vernis", (fine > 0.3).mean().round(3))
