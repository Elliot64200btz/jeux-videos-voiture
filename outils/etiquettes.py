"""Planche des étiquettes du compartiment moteur : plaques, autocollants, avertissements.

Usage : python3 etiquettes.py <dossier du projet>   -> assets/cars/meca/etiquettes.png et outils/etiquettes.json
"""
import json
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(HERE, "..", "projet", "assets", "polices")
SIZE = 2048
random.seed(7)
sheet = Image.new("RGB", (SIZE, SIZE), (196, 194, 186))
cells = {}
cursor = [0, 0, 0]


def font(size, name="large"):
    return ImageFont.truetype(os.path.join(FONTS, name + ".ttf"), size)


def cell(name, w, h):
    """Réserve une case et rend une image à dessiner."""
    x, y, row = cursor
    if x + w > SIZE:
        x, y, row = 0, y + row, 0
    cursor[:] = [x + w, y, max(row, h)]
    cells[name] = [x / SIZE, y / SIZE, w / SIZE, h / SIZE]
    im = Image.new("RGB", (w, h))
    return im, ImageDraw.Draw(im), (x, y)


def put(im, at):
    sheet.paste(im, at)


def fit(d, text, box, name="large", fill=(0, 0, 0), anchor="mm", most=400):
    x0, y0, x1, y1 = box
    size = 8
    while size < most:
        f = font(size + 2, name)
        l, t, r, b = d.multiline_textbbox((0, 0), text, font=f, spacing=size * 0.18)
        if r - l > x1 - x0 or b - t > y1 - y0:
            break
        size += 2
    f = font(size, name)
    x = {"l": x0, "m": (x0 + x1) / 2, "r": x1}[anchor[0]]
    d.multiline_text((x, (y0 + y1) / 2), text, font=f, fill=fill, anchor=anchor[0] + "m", spacing=size * 0.18, align={"l": "left", "m": "center", "r": "right"}[anchor[0]])


def triangle(d, cx, cy, r, sign="!"):
    pts = [(cx, cy - r), (cx + r * 0.95, cy + r * 0.7), (cx - r * 0.95, cy + r * 0.7)]
    d.polygon(pts, fill=(20, 20, 20))
    k = 0.80
    d.polygon([(cx + (x - cx) * k, cy + 0.02 * r + (y - cy) * k) for x, y in pts], fill=(236, 190, 24))
    if sign == "éclair":
        d.polygon([(cx + 0.08 * r, cy - 0.45 * r), (cx - 0.22 * r, cy + 0.16 * r), (cx, cy + 0.10 * r), (cx - 0.10 * r, cy + 0.52 * r), (cx + 0.24 * r, cy - 0.06 * r), (cx + 0.02 * r, cy)], fill=(20, 20, 20))
    elif sign == "hélice":
        for i in range(3):
            a = 2 * math.pi * i / 3 - 0.5
            x, y = cx + math.cos(a) * r * 0.24, cy + 0.16 * r + math.sin(a) * r * 0.24
            d.ellipse((x - 0.17 * r, y - 0.17 * r, x + 0.17 * r, y + 0.17 * r), fill=(20, 20, 20))
        d.ellipse((cx - 0.09 * r, cy + 0.07 * r, cx + 0.09 * r, cy + 0.25 * r), fill=(236, 190, 24))
    else:
        d.text((cx, cy + 0.16 * r), "!", font=font(int(r * 0.95)), fill=(20, 20, 20), anchor="mm")


def bars(d, x, y, w, h, fill=(15, 15, 15)):
    while w > 4:
        k = random.choice((2, 2, 3, 5))
        d.rectangle((x, y, x + k, y + h), fill=fill)
        k += random.choice((2, 3, 4, 6))
        x, w = x + k, w - k


def lines(d, x, y, w, n, step=13, fill=(60, 60, 60)):
    """Petits caractères illisibles à cette taille."""
    for i in range(n):
        at = x
        while at < x + w * random.uniform(0.7, 1.0):
            k = random.randint(8, 34)
            d.rectangle((at, y + i * step, at + k, y + i * step + 4), fill=fill)
            at += k + 6


def draw():
    # batterie : dessus et face
    im, d, at = cell("batterie_dessus", 900, 380)
    d.rectangle((0, 0, 900, 380), fill=(20, 60, 150))
    d.rectangle((0, 262, 900, 380), fill=(228, 228, 224))
    d.polygon([(0, 0), (330, 0), (220, 262), (0, 262)], fill=(232, 178, 20))
    fit(d, "ÉCLAIR", (250, 20, 880, 170), fill=(255, 255, 255))
    fit(d, "12 V   45 Ah   260 A", (290, 180, 870, 250), fill=(255, 255, 255))
    fit(d, "12V", (20, 40, 210, 220), fill=(20, 60, 150))
    for i in range(5):
        d.ellipse((24 + i * 88, 282, 100 + i * 88, 358), outline=(200, 30, 25), width=8)
    lines(d, 480, 285, 390, 6)
    put(im, at)
    im, d, at = cell("batterie_face", 760, 300)
    d.rectangle((0, 0, 760, 300), fill=(228, 226, 218))
    d.rectangle((0, 0, 760, 96), fill=(20, 60, 150))
    fit(d, "ÉCLAIR  sans entretien", (20, 10, 740, 86), fill=(255, 255, 255))
    lines(d, 24, 120, 420, 11)
    bars(d, 500, 130, 220, 120)
    put(im, at)
    im, d, at = cell("filtre_huile", 380, 300)
    d.rectangle((0, 0, 380, 300), fill=(224, 120, 16))
    d.rectangle((0, 210, 380, 300), fill=(20, 24, 60))
    fit(d, "FILTRA", (20, 30, 360, 130), fill=(20, 24, 60))
    fit(d, "H 28", (60, 130, 320, 200), fill=(255, 255, 255))
    lines(d, 24, 226, 330, 5, fill=(220, 220, 220))
    put(im, at)
    # avertissements
    im, d, at = cell("ventilateur", 520, 240)
    d.rectangle((0, 0, 520, 240), fill=(236, 190, 24))
    d.rectangle((8, 8, 512, 232), outline=(20, 20, 20), width=5)
    triangle(d, 112, 134, 92, "hélice")
    fit(d, "ATTENTION\nVENTILATEUR\nAUTOMATIQUE", (220, 26, 500, 214), fill=(20, 20, 20))
    put(im, at)
    im, d, at = cell("allumage", 520, 240)
    d.rectangle((0, 0, 520, 240), fill=(238, 236, 228))
    d.rectangle((0, 0, 520, 60), fill=(190, 22, 18))
    fit(d, "DANGER", (20, 6, 500, 54), fill=(255, 255, 255))
    triangle(d, 104, 156, 74, "éclair")
    fit(d, "ALLUMAGE\nHAUTE TENSION", (200, 78, 505, 172), fill=(20, 20, 20), anchor="lm")
    lines(d, 205, 190, 290, 3)
    put(im, at)
    im, d, at = cell("moteur", 560, 400)
    d.rectangle((0, 0, 560, 400), fill=(236, 234, 226))
    d.rectangle((6, 6, 554, 394), outline=(30, 30, 30), width=3)
    fit(d, "RÉGLAGES MOTEUR", (20, 12, 540, 56), fill=(20, 20, 20))
    for i, (a, b) in enumerate((("Ralenti", "850 tr/min"), ("Avance", "10° avant PMH"), ("Bougies", "0,8 mm"), ("Soupapes adm.", "0,20 mm"), ("Soupapes éch.", "0,40 mm"), ("Huile", "15W40 · 4,2 L"))):
        y = 72 + i * 50
        d.line((14, y, 546, y), fill=(120, 120, 120), width=2)
        fit(d, a, (24, y + 8, 260, y + 44), fill=(30, 30, 30), anchor="lm")
        fit(d, b, (280, y + 8, 536, y + 44), fill=(30, 30, 30), anchor="rm")
    d.line((270, 72, 270, 372), fill=(120, 120, 120), width=2)
    put(im, at)
    im, d, at = cell("pneus", 440, 400)
    d.rectangle((0, 0, 440, 400), fill=(24, 24, 26))
    fit(d, "PNEUS  bar", (20, 12, 420, 70), fill=(236, 236, 236))
    d.rectangle((14, 82, 426, 386), fill=(236, 236, 232))
    for i, r in enumerate((("", "AV", "AR"), ("2 pers.", "2,0", "1,9"), ("4 pers.", "2,1", "2,3"), ("Autoroute", "2,2", "2,4"))):
        for j, t in enumerate(r):
            x = 20 + (0, 200, 310)[j]
            if t:
                fit(d, t, (x, 92 + i * 73, x + (180, 90, 90)[j], 150 + i * 73), fill=(20, 20, 20), anchor="lm" if j == 0 else "mm", most=44)
        d.line((14, 82 + i * 76, 426, 82 + i * 76), fill=(90, 90, 90), width=2)
    put(im, at)
    im, d, at = cell("fusibles", 640, 400)
    d.rectangle((0, 0, 640, 400), fill=(26, 26, 28))
    pale = (206, 206, 200)
    fit(d, "FUSIBLES", (20, 8, 300, 50), fill=pale, anchor="lm")
    colors = ((190, 30, 24), (30, 70, 190), (220, 180, 20), (40, 150, 60), (200, 100, 30))
    for i in range(16):
        x, y = 24 + (i % 8) * 75, 66 + (i // 8) * 118
        d.rectangle((x, y, x + 62, y + 96), outline=pale, width=2)
        d.rectangle((x + 16, y + 34, x + 46, y + 62), fill=colors[i * 7 % 5])
        d.text((x + 31, y + 16), str(i + 1), font=font(22), fill=pale, anchor="mm")
        d.text((x + 31, y + 80), str((10, 15, 20, 30, 5)[i * 7 % 5]) + "A", font=font(20), fill=pale, anchor="mm")
    lines(d, 24, 316, 590, 5, fill=(150, 150, 146))
    put(im, at)
    im, d, at = cell("constructeur", 640, 300)       # plaque d'aluminium rivetée
    d.rectangle((0, 0, 640, 300), fill=(150, 150, 150))
    for y in range(0, 300, 2):
        g = 150 + random.randint(-7, 7)
        d.line((0, y, 640, y), fill=(g, g, g))
    d.rectangle((14, 14, 626, 286), outline=(25, 25, 25), width=4)
    d.rectangle((24, 70, 616, 118), fill=(25, 25, 25))
    fit(d, "CONSTRUCTEUR", (40, 22, 600, 64), fill=(25, 25, 25))
    fit(d, "XF9 85 B 4 0 7 3 1 9 2 2", (40, 74, 600, 114), fill=(180, 180, 180), name="pochoir")
    for i, t in enumerate(("1  1480 kg", "2  2330 kg", "3   780 kg", "4   740 kg")):
        fit(d, t, (40 + (i % 2) * 300, 132 + (i // 2) * 66, 320 + (i % 2) * 290, 188 + (i // 2) * 66), fill=(30, 30, 30), anchor="lm", most=40)
    for x, y in ((30, 30), (610, 30), (30, 270), (610, 270)):
        d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(200, 200, 200), outline=(60, 60, 60))
    put(im, at)
    im, d, at = cell("filtre_air", 760, 240)
    d.rectangle((0, 0, 760, 240), fill=(232, 230, 220))
    d.rectangle((0, 0, 230, 240), fill=(190, 24, 20))
    fit(d, "AIR", (20, 50, 210, 190), fill=(255, 255, 255))
    fit(d, "Remplacer la cartouche\ntous les 20 000 km", (250, 24, 740, 140), fill=(25, 25, 25), anchor="lm")
    lines(d, 254, 160, 480, 5)
    put(im, at)
    im, d, at = cell("huile", 360, 240)
    d.rectangle((0, 0, 360, 240), fill=(20, 80, 44))
    fit(d, "HUILE", (20, 14, 340, 110), fill=(240, 240, 230))
    fit(d, "15W40", (60, 118, 300, 190), fill=(236, 190, 24))
    lines(d, 30, 204, 300, 2, fill=(210, 220, 210))
    put(im, at)
    im, d, at = cell("alternateur", 360, 200)
    d.rectangle((0, 0, 360, 200), fill=(24, 24, 26))
    fit(d, "14 V   70 A", (20, 14, 340, 90), fill=(220, 220, 215))
    lines(d, 24, 110, 180, 5, fill=(200, 200, 196))
    bars(d, 220, 108, 120, 66, fill=(210, 210, 205))
    put(im, at)
    im, d, at = cell("code", 300, 200)
    d.rectangle((0, 0, 300, 200), fill=(240, 240, 236))
    bars(d, 20, 16, 262, 110)
    fit(d, "7700 731 922", (20, 134, 280, 188), fill=(20, 20, 20))
    put(im, at)
    im, d, at = cell("turbo", 360, 200)
    d.rectangle((0, 0, 360, 200), fill=(176, 172, 164))
    d.rectangle((10, 10, 350, 190), outline=(30, 30, 30), width=3)
    fit(d, "TURBO", (30, 16, 330, 84), fill=(30, 30, 30))
    lines(d, 34, 100, 290, 5)
    put(im, at)
    im, d, at = cell("prudence", 520, 200)
    d.rectangle((0, 0, 520, 200), fill=(236, 190, 24))
    triangle(d, 92, 112, 78)
    fit(d, "NE PAS OUVRIR\nMOTEUR CHAUD", (190, 20, 505, 180), fill=(20, 20, 20))
    put(im, at)
    # bouchons ronds
    for name, back, ink, text in (("bouchon_eau", (20, 20, 22), (232, 186, 30), "1,2 bar"), ("bouchon_huile", (20, 20, 22), (232, 232, 226), "HUILE"),
                                  ("bouchon_glace", (20, 60, 150), (240, 240, 240), "LAVE-\nGLACE"), ("bouchon_frein", (226, 180, 20), (20, 20, 20), "DOT 4")):
        im, d, at = cell(name, 264, 264)
        d.rectangle((0, 0, 264, 264), fill=back)
        d.ellipse((10, 10, 254, 254), outline=ink, width=8)
        fit(d, text, (48, 78, 216, 186), fill=ink)
        for i in range(24):
            a = 2 * math.pi * i / 24
            d.line((132 + math.cos(a) * 98, 132 + math.sin(a) * 98, 132 + math.cos(a) * 108, 132 + math.sin(a) * 108), fill=ink, width=4)
        put(im, at)
    # plaques de marque
    for brand, back, ink in (("LORIVAL", (16, 16, 18), (226, 226, 222)), ("CASTEL", (150, 150, 150), (20, 20, 22)), ("VEXA", (180, 20, 16), (240, 240, 236)),
                             ("MONTBEL", (16, 16, 18), (220, 40, 30)), ("WOLFRAM", (16, 16, 18), (226, 226, 222)), ("HARTMANN", (150, 150, 150), (20, 20, 22)),
                             ("KITA", (20, 50, 140), (240, 240, 236)), ("TOKARA", (16, 16, 18), (226, 226, 222)), ("MIZORA", (180, 20, 16), (240, 240, 236)),
                             ("VALTIERI", (150, 16, 14), (236, 200, 60)), ("CHEVRIER", (16, 16, 18), (226, 226, 222))):
        im, d, at = cell("marque_" + brand, 500, 120)
        d.rectangle((0, 0, 500, 120), fill=back)
        fit(d, brand, (24, 16, 476, 104), fill=ink)
        put(im, at)


def main():
    project = sys.argv[1]
    draw()
    if cursor[1] + cursor[2] > SIZE:
        raise SystemExit("planche trop petite : %d" % (cursor[1] + cursor[2]))
    out = os.path.join(project, "assets", "cars", "meca")
    os.makedirs(out, exist_ok=True)
    sheet.resize((SIZE // 2, SIZE // 2), Image.LANCZOS).save(os.path.join(out, "etiquettes.png"), optimize=True)
    json.dump(cells, open(os.path.join(HERE, "etiquettes.json"), "w"), indent=0, sort_keys=True)
    print(len(cells), "étiquettes, planche remplie à", cursor[1] + cursor[2], "sur", SIZE)


if __name__ == "__main__":
    main()
