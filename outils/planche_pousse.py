"""Planche de textures des plantes qui poussent sur les épaves (pousse.png, 2048 x 1024).

Usage : python3 -I planche_pousse.py <dossier ambientCG> <dossier Poly Haven> <sortie.png>
Moitié gauche : seize feuilles (lierre, feuilles mortes). Moitié droite : ortie, pissenlit, ficaire, brins d'herbe.
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

AMB, PH, OUT = sys.argv[1:4]
atlas = np.zeros((1024, 2048, 4), np.float32)


def leafset(n):
    c = np.asarray(Image.open(glob.glob(f"{AMB}/LeafSet{n}/*Color*")[0]).convert("RGB"), np.float32)
    a = np.asarray(Image.open(glob.glob(f"{AMB}/LeafSet{n}/*Opacity*")[0]).convert("L"), np.float32)
    lab, k = ndimage.label(ndimage.binary_dilation(a > 110, iterations=2))
    boxes = [(lab == i + 1, s) for i, s in enumerate(ndimage.find_objects(lab)) if (lab[s] == i + 1).sum() > 2500]
    boxes.sort(key=lambda q: (round((q[1][0].start) / 200), q[1][1].start))
    out = []
    for m, s in boxes:
        crop = np.dstack([c[s], a[s] * m[s]])
        out.append(Image.fromarray(crop.astype(np.uint8), "RGBA"))
    return out


def bleed(img):
    """Prolonge la couleur sous la transparence : pas de liseré clair autour des feuilles."""
    a = np.asarray(img, np.float32).copy()
    solid = a[..., 3] > 90
    if solid.any():
        idx = ndimage.distance_transform_edt(~solid, return_distances=False, return_indices=True)
        a[..., :3] = a[idx[0], idx[1], :3]
    return a


def put(img, x, y, w, h, turn=0, tint=(1, 1, 1), sat=1.0, pad=6, stretch=False):
    img = img.rotate(turn, expand=True) if turn else img
    box = img.getchannel("A").getbbox()
    img = img.crop(box)
    if stretch:
        size = (w - 2 * pad, h - 2 * pad)
    else:
        f = min((w - 2 * pad) / img.width, (h - 2 * pad) / img.height)
        size = (max(1, int(img.width * f)), max(1, int(img.height * f)))
    img = img.resize(size, Image.LANCZOS)
    cell = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    cell.paste(img, ((w - size[0]) // 2, h - pad - size[1]))      # pédoncule en bas
    a = bleed(cell)
    grey = a[..., :3].mean(axis=2, keepdims=True)
    a[..., :3] = np.clip((grey + (a[..., :3] - grey) * sat) * np.array(tint, np.float32), 0, 255)
    atlas[y:y + h, x:x + w] = a


ivy, ivy2 = leafset("017"), leafset("029")
dead11, dead12, dead08, dead30, dead15 = (leafset(n) for n in ("011", "012", "008", "030", "015"))
print([len(q) for q in (ivy, ivy2, dead11, dead12, dead08, dead30, dead15)])
cells = [(ivy[0], 0, (0.80, 0.88, 0.74), 1.05), (ivy[2], 0, (0.85, 0.95, 0.80), 1.05), (ivy[1], 0, (0.80, 0.88, 0.74), 1.05), (ivy[4], 0, (0.78, 0.84, 0.72), 1.0),
         (ivy2[0], 90, (0.66, 0.70, 0.62), 0.85), (ivy2[3], 90, (0.60, 0.66, 0.58), 0.85), (ivy2[-1], 90, (0.85, 0.80, 0.75), 0.9), (dead11[0], 0, (0.95, 0.90, 0.85), 0.9),
         (dead11[1], 0, (0.90, 0.85, 0.80), 0.9), (dead11[4], 0, (0.95, 0.90, 0.85), 0.9), (dead12[0], -90, (0.82, 0.78, 0.74), 0.85), (dead12[5], -90, (0.86, 0.82, 0.78), 0.85),
         (dead08[0], 90, (0.80, 0.76, 0.72), 0.8), (dead08[1], 90, (0.86, 0.80, 0.74), 0.8), (dead30[4], 90, (0.95, 0.90, 0.85), 0.9), (dead30[8], 90, (0.95, 0.92, 0.88), 0.9)]
for i, (img, turn, tint, sat) in enumerate(cells):
    put(img, (i % 4) * 256, (i // 4) * 256, 256, 256, turn, tint, sat)

for i, n in enumerate(("nettle_plant", "dandelion_01", "celandine_01")):
    c = Image.open(f"{PH}/{n}/textures/{n}_diff_1k.jpg").convert("RGB").resize((512, 512), Image.LANCZOS)
    a = np.dstack([np.asarray(c, np.float32), np.full((512, 512), 255, np.float32)])
    x, y = 1024 + (i % 2) * 512, (i // 2) * 512
    atlas[y:y + 512, x:x + 512] = a

# huit brins : quatre verts, deux jaunissants, deux secs
g13, g20 = leafset("013"), leafset("020")
g13.sort(key=lambda q: q.height)
blades = [(g13[3], (0.95, 1.0, 0.9), 0.95), (g20[2], (0.62, 0.68, 0.60), 0.9), (g13[4], (1.0, 1.02, 0.9), 1.0), (g20[0], (0.70, 0.74, 0.62), 0.8),
          (g13[2], (1.35, 1.22, 0.95), 0.85), (g13[1], (1.42, 1.28, 1.05), 0.55), (g13[0], (1.75, 1.55, 1.32), 0.32), (g13[5], (1.75, 1.52, 1.28), 0.30)]
for i, (img, tint, sat) in enumerate(blades):
    put(img, 1536 + i * 64, 512, 64, 512, 0, tint, sat, 3, True)
Image.fromarray(np.clip(atlas, 0, 255).astype(np.uint8), "RGBA").save(OUT, optimize=True)
bg = Image.new("RGBA", (2048, 1024), (90, 110, 140, 255))
bg.alpha_composite(Image.open(OUT))
bg.convert("RGB").resize((1400, 700)).save(os.path.join(os.environ.get("ATELIER", "/home/user/atelier"), "pousse_vue.png"))
