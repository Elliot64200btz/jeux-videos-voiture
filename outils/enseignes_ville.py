"""Enseignes des boutiques de Grandval : huit noms par métier, sur une planche transparente.

Une colonne par boutique de la matière des façades : vêtements, primeur, restaurant, livres. Tous les noms sont inventés.
Usage : python3 enseignes_ville.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

PROJECT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "projet")
W, H = 512, 64
NAMES = [["Maison Garance", "ATELIER 23", "Le Dressing", "CHEZ LÉONIE", "Fil & Coton", "LE VESTIAIRE", "Rayures", "LA MANSARDE"],
         ["Primeur du Marché", "ÉPICERIE FINE", "Au Bon Cageot", "SUPÉRETTE 107", "Le Panier", "CAVE & TERROIR", "Vergers d'Ici", "CHEZ AMINA"],
         ["BRASSERIE DU CENTRE", "Le Petit Zinc", "PIZZERIA VOLCAN", "Sakura", "LA CANTINE", "Chez Gustave", "Bistrot Pasteur", "LE COMPTOIR"],
         ["LIBRAIRIE DES ARCADES", "Papeterie", "DISQUES & BULLES", "La Page Cornée", "JOUETS D'ANTAN", "Le Bouquiniste", "Le Marque-Page", "PRESSE"]]

out = Image.new("RGBA", (W * 4, H * 8), (255, 244, 222, 0))
for c, column in enumerate(NAMES):
    for r, name in enumerate(column):
        size = 50
        police = ["large", "bd"][(c + r // 2) % 2] if name.isupper() else ["enseigne", "large"][(c + r // 3) % 2]
        while True:
            font = ImageFont.truetype(f"{PROJECT}/assets/polices/{police}.ttf", size)
            box = font.getbbox(name)
            if box[2] - box[0] < W - 28 and box[3] - box[1] < H - 14:
                break
            size -= 1
        cell = Image.new("L", (W, H), 0)
        ImageDraw.Draw(cell).text((W / 2 - (box[0] + box[2]) / 2, H / 2 - (box[1] + box[3]) / 2), name, 255, font)
        tone = [(255, 244, 222), (250, 214, 120), (255, 255, 255)][(c * 3 + r) % 3]
        tile = Image.new("RGBA", (W, H), (*tone, 0))
        tile.putalpha(cell)
        out.paste(tile, (c * W, r * H))
out.save(f"{PROJECT}/assets/facades/enseignes_ville.png", optimize=True)
