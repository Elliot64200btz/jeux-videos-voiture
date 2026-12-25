"""Les petites annonces du village, punaisées sur du liège : annonces.py <image.jpg>. 1,44 m sur 0,90 m.
Le numéro 06 39 98 xx xx fait partie de ceux réservés aux œuvres de fiction."""
import os
import random
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W, H = 1536, 960
HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../projet/assets/polices/")
TYPED = "/usr/share/fonts/truetype/liberation/"
rng = np.random.default_rng(12)
dice = random.Random(12)


def font(name, size):
    path = TYPED + name + ".ttf" if name.startswith("Liberation") else HERE + name + ".ttf"
    return ImageFont.truetype(path, size)


def clouds(w, h, scale, seed):
    """Taches douces entre 0 et 1."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w))
    weight = 0.0
    for k in range(4):
        s = max(2, int(scale / 2 ** k))
        small = Image.fromarray((r.random((h // s + 2, w // s + 2)) * 255).astype("uint8"))
        out += np.asarray(small.resize((w, h), Image.BICUBIC), dtype=float) / 255.0 / 2 ** k
        weight += 1.0 / 2 ** k
    return out / weight


def cork():
    base = np.array([164, 118, 74], float)
    a = clouds(W, H, 90, 1)[..., None]
    grain = clouds(W, H, 9, 2)[..., None]
    fine = rng.normal(0, 1, (H, W, 1))
    img = base * (0.72 + 0.34 * a + 0.30 * (grain - 0.5)) + fine * 7
    im = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))
    d = ImageDraw.Draw(im)
    for _ in range(5200):                                      # éclats clairs et sombres
        x, y, r = dice.random() * W, dice.random() * H, dice.uniform(0.8, 3.4)
        c = dice.choice([(92, 58, 32), (112, 74, 42), (196, 154, 104), (70, 44, 26)])
        d.ellipse((x - r, y - r * dice.uniform(0.5, 1.0), x + r, y + r), fill=c)
    im = im.filter(ImageFilter.GaussianBlur(0.7))
    d = ImageDraw.Draw(im)
    for _ in range(170):                                       # vieux trous de punaises
        x, y = dice.random() * W, dice.random() * H
        d.ellipse((x - 1.6, y - 1.6, x + 1.6, y + 1.6), fill=(38, 24, 14))
    return im


def sheet(w, h, color, seed, lines=None):
    """Une feuille : grain, jaunissement des bords, pliures, coin fatigué."""
    c = np.array(color, float)
    img = np.ones((h, w, 3)) * c
    img *= (0.94 + 0.10 * clouds(w, h, 70, seed))[..., None]
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(xx, w - 1 - xx), np.minimum(yy, h - 1 - yy))
    age = np.exp(-edge / 16.0)[..., None]
    img = img * (1 - 0.16 * age) + np.array([176, 140, 82]) * 0.16 * age
    r = random.Random(seed)
    for at, axis, size in ((r.uniform(0.44, 0.56), 0, h), (r.uniform(0.45, 0.55), 1, w)):      # plié en quatre
        k = (yy if axis == 0 else xx) - at * size
        img *= (1.0 - 0.07 * np.exp(-(k / 1.6) ** 2) + 0.05 * np.exp(-((k - 4) / 3.0) ** 2))[..., None]
        img *= np.where(k < 0, 1.0, 0.975)[..., None]
    im = Image.fromarray(np.clip(img + rng.normal(0, 1.6, (h, w, 1)), 0, 255).astype("uint8")).convert("RGBA")
    d = ImageDraw.Draw(im)
    if lines:
        for y in range(46, h - 8, lines):
            d.line((0, y, w, y), fill=(150, 178, 214, 255), width=1)
        d.line((34, 0, 34, h), fill=(226, 130, 130, 255), width=1)
    return im


def write(im, rows, x=None, y=18, gap=6, wobble=0.0):
    """rows : (texte, police, taille, couleur). Centré si x est absent."""
    for words, name, size, color in rows:
        f = font(name, size)
        while f.getlength(words) > im.width - (x or 12) - 12:
            size -= 1
            f = font(name, size)
        box = f.getbbox(words)
        layer = Image.new("RGBA", (box[2] + 12, box[3] + 14), (*color, 0))
        ImageDraw.Draw(layer).text((6, 4), words, font=f, fill=(*color, 236))
        if wobble:
            layer = layer.rotate(dice.uniform(-wobble, wobble), Image.BICUBIC, expand=False)
        left = x if x is not None else (im.width - layer.width) // 2
        im.alpha_composite(layer, (int(max(0, left)), int(y)))
        y += box[3] + gap
    return y


def tabs(im, words, n=7, height=84, torn=(2, 5)):
    """Languettes à arracher, dont quelques-unes sont déjà parties."""
    d = ImageDraw.Draw(im)
    w = im.width / n
    y = im.height - height
    for i in range(n):
        if i in torn:
            d.rectangle((i * w, y + dice.randint(0, 10), (i + 1) * w, im.height), fill=(0, 0, 0, 0))
            continue
        strip = Image.new("RGBA", (height, int(w)), (0, 0, 0, 0))
        f = font("LiberationSans-Regular", 13)
        ImageDraw.Draw(strip).text((height // 2, int(w) // 2), words, font=f, fill=(40, 40, 60, 255), anchor="mm")
        im.alpha_composite(strip.rotate(90, expand=True), (int(i * w), y))
        d.line((i * w, y, i * w, im.height), fill=(90, 84, 74, 255), width=1)
    d.line((0, y, im.width, y), fill=(150, 144, 130, 255), width=1)


def cat(im, x, y, s):
    """Un chat assis, dessiné au feutre."""
    d = ImageDraw.Draw(im)
    fur, dark = (206, 122, 48, 255), (74, 40, 18, 255)
    d.ellipse((x - 0.42 * s, y - 0.10 * s, x + 0.42 * s, y + 0.95 * s), fill=fur, outline=dark, width=3)
    d.ellipse((x - 0.33 * s, y - 0.62 * s, x + 0.33 * s, y + 0.02 * s), fill=fur, outline=dark, width=3)
    for k in (-1, 1):
        d.polygon([(x + k * 0.30 * s, y - 0.42 * s), (x + k * 0.27 * s, y - 0.84 * s), (x + k * 0.06 * s, y - 0.60 * s)], fill=fur, outline=dark)
        d.ellipse((x + k * 0.14 * s - 5, y - 0.36 * s, x + k * 0.14 * s + 5, y - 0.36 * s + 12), fill=dark)
        for j in (-1, 0, 1):
            d.line((x + k * 0.10 * s, y - 0.18 * s, x + k * 0.46 * s, y - 0.18 * s + j * 9), fill=dark, width=2)
    d.arc((x + 0.20 * s, y + 0.30 * s, x + 0.86 * s, y + 0.98 * s), 200, 90, fill=fur, width=int(0.13 * s))
    for j in range(4):
        d.arc((x - 0.30 * s, y + (0.06 + j * 0.17) * s, x + 0.30 * s, y + (0.26 + j * 0.17) * s), 200, 340, fill=(150, 78, 26, 255), width=4)


def pin_up(board, im, cx, cy, angle, pins):
    """Pose la feuille avec son ombre, puis ses punaises."""
    big = Image.new("RGBA", (im.width + 60, im.height + 60), (0, 0, 0, 0))
    big.alpha_composite(im, (30, 30))
    big = big.rotate(angle, Image.BICUBIC, expand=True)
    x, y = int(cx - big.width / 2), int(cy - big.height / 2)
    shadow = Image.new("RGBA", big.size, (18, 10, 4, 0))
    shadow.putalpha(big.getchannel("A").filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(v * 0.62)))
    full = Image.new("RGBA", board.size, (0, 0, 0, 0))
    full.paste(shadow, (x + 4, y + 7))
    board.alpha_composite(full)
    full = Image.new("RGBA", board.size, (0, 0, 0, 0))
    full.paste(big, (x, y))
    board.alpha_composite(full)
    a = np.radians(angle)
    for u, v, color in pins:
        dx, dy = (u - 0.5) * im.width, (v - 0.5) * im.height
        px, py = cx + dx * np.cos(a) + dy * np.sin(a), cy - dx * np.sin(a) + dy * np.cos(a)
        blot = Image.new("RGBA", board.size, (0, 0, 0, 0))
        ImageDraw.Draw(blot).ellipse((px - 7, py - 3, px + 15, py + 17), fill=(10, 6, 2, 150))
        board.alpha_composite(blot.filter(ImageFilter.GaussianBlur(3)))
        d = ImageDraw.Draw(board)
        dark = tuple(int(c * 0.55) for c in color)
        d.ellipse((px - 10, py - 10, px + 10, py + 10), fill=(*dark, 255))
        d.ellipse((px - 9, py - 10, px + 8, py + 7), fill=(*color, 255))
        d.ellipse((px - 5, py - 7, px, py - 2), fill=(255, 250, 240, 255))


RED, BLUE, GREEN, YELLOW, WHITE = (196, 34, 30), (32, 74, 170), (30, 128, 62), (232, 184, 30), (232, 230, 222)
INK, PEN, BLACK = (24, 30, 66), (32, 58, 148), (26, 24, 24)


def main():
    board = cork().convert("RGBA")

    p = sheet(330, 300, (238, 236, 226), 3, 28)                                   # Marcel
    write(p, [("CHERCHE COUP DE MAIN", "marqueur", 30, INK), ("au garage", "marqueur", 27, INK), ("vidange, plaquettes,", "marqueur", 22, PEN),
        ("batterie, roues...", "marqueur", 22, PEN), ("50 à 120 €", "marqueur", 38, (170, 26, 22)), ("voir Marcel", "marqueur", 25, INK)], 44, 12, 0, 1.0)
    pin_up(board, p, 222, 190, 2.4, [(0.5, 0.05, RED)])

    p = sheet(340, 250, (190, 146, 96), 4)                                         # Gérard, sur un bout de carton
    write(p, [("TRI DES MÉTAUX", "pochoir", 34, BLACK), ("alu - cuivre - acier", "marqueur", 24, BLACK), ("payé AU POIDS", "marqueur", 32, (150, 20, 16)),
        ("Gérard, à la casse", "marqueur", 25, BLACK), ("50 à 130 €", "marqueur", 27, BLACK)], None, 16, 2, 1.2)
    pin_up(board, p, 224, 512, -2.2, [(0.06, 0.09, WHITE), (0.94, 0.09, WHITE)])

    p = sheet(300, 330, (246, 218, 120), 5)                                        # Paulette
    write(p, [("Boulangerie Paulette", "enseigne", 28, (110, 50, 18)), ("cherche jambes", "marqueur", 25, BLACK), ("pour la tournée du PAIN", "marqueur", 23, BLACK),
        ("et des JOURNAUX", "marqueur", 23, BLACK), ("tôt le matin", "marqueur", 23, BLACK), ("40 à 90 €", "marqueur", 36, (150, 34, 20)), ("+ un croissant !", "marqueur", 21, (110, 50, 18))], None, 10, 1, 0.8)
    pin_up(board, p, 560, 204, -1.6, [(0.5, 0.05, BLUE)])

    p = sheet(300, 250, (236, 238, 240), 6)                                        # Josiane
    write(p, [("PIÈCES AUTO JOSIANE", "LiberationSans-Bold", 24, (150, 26, 24)), ("Colis à porter dans le village", "LiberationSans-Regular", 20, BLACK),
        ("À pied, sans permis.", "LiberationSans-Regular", 20, BLACK), ("45 à 100 €", "LiberationSans-Bold", 36, BLACK), ("Se présenter à la boulangerie", "LiberationSans-Italic", 18, BLACK)], None, 22, 9)
    pin_up(board, p, 572, 548, 1.8, [(0.06, 0.07, YELLOW), (0.94, 0.07, YELLOW)])

    p = sheet(300, 400, (244, 242, 236), 7)                                        # le chat
    write(p, [("PERDU", "marqueur", 58, RED), ("PISTACHE", "marqueur", 34, INK)], None, 4, -4)
    cat(p, 150, 208, 96)
    write(p, [("Aime le jambon.", "marqueur", 20, PEN)], None, 288, 0)
    tabs(p, "06 39 98 12 40")
    pin_up(board, p, 902, 232, 1.2, [(0.5, 0.04, GREEN)])

    p = sheet(330, 440, (250, 206, 60), 8)                                         # loto
    d = ImageDraw.Draw(p)
    d.rectangle((10, 10, 319, 429), outline=(186, 26, 22, 255), width=6)
    write(p, [("GRAND LOTO", "bd", 64, (186, 26, 22)), ("DES POMPIERS", "bd", 46, (20, 40, 120)), ("samedi à 20 h", "large", 27, BLACK), ("salle des fêtes", "large", 24, BLACK)], None, 18, 4)
    for i, n in enumerate((7, 22, 48, 90)):
        x = 60 + i * 70
        d.ellipse((x - 29, 224, x + 29, 282), fill=(250, 248, 240, 255), outline=(20, 40, 120, 255), width=4)
        d.text((x, 253), str(n), font=font("large", 27), fill=(20, 40, 120, 255), anchor="mm")
    write(p, [("1er lot : UN JAMBON", "bd", 36, (186, 26, 22)), ("2e lot : un cric 2 tonnes", "bd", 28, (20, 40, 120)), ("buvette - crêpes", "large", 20, BLACK)], None, 298, 2)
    pin_up(board, p, 1270, 262, -1.4, [(0.05, 0.03, RED), (0.95, 0.03, RED), (0.05, 0.97, RED), (0.95, 0.97, RED)])

    p = sheet(360, 250, (255, 146, 60), 9)                                         # vide-greniers
    write(p, [("VIDE-GRENIERS", "bd", 58, BLACK), ("DIMANCHE", "bd", 50, (250, 248, 240)), ("place de la mairie, dès 7 h", "large", 20, BLACK), ("emplacement : 2 € le mètre", "large", 18, BLACK)], None, 14, 4)
    pin_up(board, p, 1268, 640, 1.6, [(0.5, 0.05, WHITE)])

    p = sheet(290, 220, (240, 238, 228), 10, 26)                                   # pneus
    write(p, [("À VENDRE", "marqueur", 34, PEN), ("4 pneus 155/70 R 13", "marqueur", 23, INK), ("presque neufs (3 ans)", "marqueur", 21, INK), ("80 € les 4 - à débattre", "marqueur", 22, INK)], 42, 6, 3, 0.8)
    pin_up(board, p, 902, 590, -3.0, [(0.5, 0.07, YELLOW)])

    p = sheet(270, 190, (228, 234, 244), 11)                                       # rassemblement du soir
    write(p, [("RASSEMBLEMENT", "course", 34, (20, 30, 90)), ("ce soir au village", "LiberationSans-Bold", 21, BLACK), ("garage ouvert, outils prêtés", "LiberationSans-Regular", 18, BLACK), ("toutes les autos bienvenues", "LiberationSans-Italic", 18, BLACK)], None, 18, 6)
    pin_up(board, p, 590, 814, -1.2, [(0.5, 0.08, RED)])

    p = sheet(300, 200, (246, 246, 242), 12)                                       # mairie
    write(p, [("MAIRIE", "LiberationSerif-Bold", 26, BLACK), ("Avis aux habitants", "LiberationSerif-Italic", 21, BLACK), ("Les carcasses de voitures doivent", "LiberationSerif-Regular", 17, BLACK),
        ("être portées à la casse. Celles qui", "LiberationSerif-Regular", 17, BLACK), ("roulent encore sont tolérées.", "LiberationSerif-Regular", 17, BLACK)], None, 14, 3)
    stamp = Image.new("RGBA", (92, 92), (0, 0, 0, 0))
    d = ImageDraw.Draw(stamp)
    d.ellipse((4, 4, 88, 88), outline=(60, 60, 170, 170), width=4)
    d.ellipse((16, 16, 76, 76), outline=(60, 60, 170, 150), width=2)
    d.text((46, 46), "MAIRIE", font=font("LiberationSans-Bold", 15), fill=(60, 60, 170, 170), anchor="mm")
    p.alpha_composite(stamp.rotate(14, Image.BICUBIC), (200, 104))
    pin_up(board, p, 230, 800, 0.8, [(0.05, 0.08, BLUE), (0.95, 0.08, BLUE)])

    p = sheet(230, 150, (252, 236, 150), 13)                                       # un mot vite écrit
    write(p, [("Merci à celui qui a", "marqueur", 20, INK), ("poussé ma voiture", "marqueur", 20, INK), ("mardi ! Lucette", "marqueur", 23, (150, 34, 20))], None, 20, 4, 1.4)
    pin_up(board, p, 912, 826, 4.0, [(0.5, 0.09, GREEN)])

    out = board.convert("RGB")
    light = clouds(W, H, 300, 40)
    arr = np.asarray(out, float) * (0.90 + 0.14 * light)[..., None]
    arr = arr * np.array([1.0, 0.985, 0.95])                                        # tout a un peu jauni
    Image.fromarray(np.clip(arr, 0, 255).astype("uint8")).save(sys.argv[1], quality=90, subsampling=0)


main()
