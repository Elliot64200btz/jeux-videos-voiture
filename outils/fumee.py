"""Quatre bouffées de fumée ou de vapeur (planche de 2 x 2), volutes calculées.

Usage : python3 fumee.py <image de sortie>
"""
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

N = 256
rng = np.random.default_rng(31)


def fbm(scale, octaves=5, gain=0.55):
    out = np.zeros((N, N))
    for o in range(octaves):
        s = scale / 2 ** o
        if s < 1:
            break
        layer = gaussian_filter(rng.standard_normal((N * 2, N * 2)), s)[N // 2:N // 2 + N, N // 2:N // 2 + N]
        out += gain ** o * layer / layer.std()
    return out / out.std()


y, x = np.mgrid[0:N, 0:N].astype(float)
sheet = np.zeros((N * 2, N * 2, 4))
for k in range(4):
    # des volutes : la matière est tirée et enroulée par un champ de déplacement
    wx, wy = fbm(34, 4) * 15, fbm(34, 4) * 15
    warp = lambda a: map_coordinates(a, [y + wy, x + wx], order=1, mode="reflect")
    big, fine = warp(fbm(30, 5)), warp(fbm(11, 4))
    r = np.hypot((x - N / 2) + wx * 0.55, (y - N / 2) + wy * 0.55) / (N * 0.44)
    body = np.clip(1.0 - r, 0, 1) ** 0.75
    a = np.clip(body * 1.45 + big * 0.17 + fine * 0.085 - 0.34, 0, 1)
    a = a * a * (3 - 2 * a) * np.clip((1.0 - np.hypot(x - N / 2, y - N / 2) / (N * 0.495)) * 5, 0, 1)
    # le dessus prend la lumière, les creux restent gris
    gy, gx = np.gradient(gaussian_filter(big * 0.6 + fine * 0.35 + body * 2.2, 2.5))
    lum = np.clip(0.80 + gy * 3.2 + (body - 0.5) * 0.10 + fine * 0.025, 0.62, 1.0)
    i, j = divmod(k, 2)
    sheet[i * N:(i + 1) * N, j * N:(j + 1) * N, :3] = lum[..., None]
    sheet[i * N:(i + 1) * N, j * N:(j + 1) * N, 3] = a * 0.92
Image.fromarray((sheet * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGBA").save(sys.argv[1], optimize=True)
