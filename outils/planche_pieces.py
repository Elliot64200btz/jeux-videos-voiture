"""Range les images de pieces_maisons.py et de vitrines.py en trois planches :
pieces.jpg (4 x 4 : huit pièces de jour, puis le soir), boutiques.jpg (café et boulangerie, jour et soir), etalages.png.

Usage : python3 planche_pieces.py <dossier des pièces> <dossier des vitrines> <projet>
"""
import os
import sys

from PIL import Image

src, shops, project = sys.argv[1], sys.argv[2], sys.argv[3]
N = 512
sheet = Image.new("RGB", (4 * N, 4 * N))
for k in range(8):
    for row, moment in enumerate(("jour", "soir")):
        path = f"{src}/piece{k}_{moment}.png"
        im = Image.open(path if os.path.exists(path) else f"{src}/piece0_{moment}.png").convert("RGB")
        sheet.paste(im.resize((N, N), Image.LANCZOS), (k % 4 * N, (k // 4 + row * 2) * N))
sheet.save(f"{project}/assets/facades/pieces.jpg", quality=92, subsampling=0)

halls = Image.new("RGB", (4 * N, 4 * N))
for row, name in enumerate(("salle0_jour", "salle0_soir", "salle1_jour", "salle1_soir")):
    path = f"{shops}/{name}.png"
    if os.path.exists(path):
        halls.paste(Image.open(path).convert("RGB").resize((4 * N, N), Image.LANCZOS), (0, row * N))
halls.save(f"{project}/assets/facades/boutiques.jpg", quality=92, subsampling=0)
stalls = Image.new("RGBA", (4 * N, 2 * N))
for k in range(4):
    path = f"{shops}/etal{k}.png"
    if os.path.exists(path):
        stalls.paste(Image.open(path).convert("RGBA").resize((2 * N, N), Image.LANCZOS), (k % 2 * 2 * N, k // 2 * N))
stalls.save(f"{project}/assets/facades/etalages.png")
