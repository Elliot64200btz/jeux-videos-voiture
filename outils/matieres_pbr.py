"""Cartes physiques des sols, murs, toits et tôles : une image par matière, à côté de sa photo « _diff ».

Rouge et vert : relief ; bleu : rugosité mesurée ; transparence : creux (0 au fond d'un joint, 1 en haut d'un pavé).
Une seule lecture remplace l'ancienne carte de relief : la carte graphique ne travaille pas davantage.
Photos CC0 de Poly Haven. « brick » n'y vient pas : sa rugosité et ses creux sont tirés de sa photo.
Usage : python3 matieres_pbr.py <dossier des cartes Poly Haven> <projet>
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

SRC, OUT = sys.argv[1], sys.argv[2] + "/assets/textures/"
FROM = {"cobble": "cobblestone_floor_04", "concrete": "concrete_floor_worn_02", "gravel": "gravel_concrete_03", "metal": "corrugated_iron",
        "plaster": "white_plaster_02", "road": "asphalt_02", "rock": "rock_face_03", "roof": "clay_roof_tiles_02", "rust": "rusty_metal_02",
        "sidewalk": "pavement_02", "stone": "stone_brick_wall_001"}
DRAWN = {"brick": 0.86}                      # rugosité moyenne


def image(path, channel=0):
    return np.asarray(Image.open(path).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)[..., channel] / 255


def spread(a, low=3, high=97):
    lo, hi = np.percentile(a, [low, high])
    return np.clip((a - lo) / max(hi - lo, 1e-4), 0, 1)


def save(name, x, y, rough, hollow):
    out = np.stack([x, y, np.clip(rough, 0.02, 1), np.clip(hollow, 0, 1)], -1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT + name + "_pbr.png", optimize=True)
    print("%-9s rugosité %.2f ± %.2f  creux %.2f ± %.2f" % (name, rough.mean(), rough.std(), hollow.mean(), hollow.std()))


for name, source in FROM.items():
    path = SRC + "/" + source + "_%s.jpg"
    rough = image(path % "rough")
    rough = rough.mean() + (rough - rough.mean()) * 1.5      # les écarts mesurés, un peu appuyés : ils se lisent à distance de jeu
    hollow = spread(image(path % "disp")) * 0.6 + spread(image(path % "ao"), 2, 80) * 0.4
    save(name, image(path % "nor_gl"), image(path % "nor_gl", 1), rough, hollow)

for name, mean in DRAWN.items():
    light = image(OUT + name + "_diff.jpg", 1)
    fine = light - ndi.gaussian_filter(light, 24, mode="wrap")
    nx, ny = image(OUT + name + "_nor.jpg"), image(OUT + name + "_nor.jpg", 1)
    steep = np.hypot(nx - 0.5, ny - 0.5)
    hollow = spread(fine) * 0.5 + (1 - spread(ndi.gaussian_filter(steep, 2, mode="wrap"))) * 0.5
    save(name, nx, ny, mean - (spread(fine) - 0.5) * 0.12, hollow)
