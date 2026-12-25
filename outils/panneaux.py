"""Dessine les panneaux routiers, enseignes et affiches du jeu.

Usage : python3 panneaux.py <dossier de sortie>
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

OUT = sys.argv[1]
os.makedirs(OUT, exist_ok=True)
SANS = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
NARROW = "/usr/share/fonts/truetype/liberation/LiberationSansNarrow-Bold.ttf"
if not os.path.exists(NARROW):
    NARROW = SANS
RED, WHITE, BLACK, BLUE, GREEN, YELLOW = (190, 22, 24), (240, 240, 236), (18, 18, 20), (20, 62, 140), (12, 98, 62), (246, 196, 24)
Q = 3                                  # dessin agrandi, puis réduit pour lisser


def sheet(w, h, color=(0, 0, 0, 0)):
    img = Image.new("RGBA", (w * Q, h * Q), color)
    return img, ImageDraw.Draw(img)


def save(img, name):
    w, h = img.size
    img = img.resize((w // Q, h // Q), Image.LANCZOS)
    # bords transparents de la bonne couleur : pas de liseré noir au loin
    base = Image.new("RGBA", img.size, (120, 120, 120, 0))
    for r in (3, 2, 1):
        for dx in (-r, 0, r):
            for dy in (-r, 0, r):
                moved = Image.new("RGBA", img.size, (0, 0, 0, 0))
                moved.paste(img, (dx, dy))
                base.paste(moved.convert("RGB"), (0, 0), moved.getchannel("A").point(lambda a: 255 if a > 200 else 0))
    rgb = base.convert("RGB")
    rgb.paste(img.convert("RGB"), (0, 0), img.getchannel("A"))
    rgb.putalpha(img.getchannel("A"))
    rgb.save(f"{OUT}/{name}.png", optimize=True)


def text(d, xy, s, size, fill, font=SANS, width=None, anchor="mm"):
    f = ImageFont.truetype(font, int(size * Q))
    while width and d.textlength(s, font=f) > width * Q and size > 6:
        size -= 1
        f = ImageFont.truetype(font, int(size * Q))
    d.text((xy[0] * Q, xy[1] * Q), s, font=f, fill=fill, anchor=anchor)


def limit(n):
    img, d = sheet(256, 256)
    d.ellipse([4 * Q, 4 * Q, 252 * Q, 252 * Q], fill=WHITE)
    d.ellipse([8 * Q, 8 * Q, 248 * Q, 248 * Q], fill=RED)
    d.ellipse([42 * Q, 42 * Q, 214 * Q, 214 * Q], fill=WHITE)
    text(d, (128, 130), str(n), 118, BLACK, NARROW)
    save(img, f"limite_{n}")


def triangle(name, draw):
    img, d = sheet(256, 232)
    d.polygon([(128 * Q, 2 * Q), (254 * Q, 224 * Q), (2 * Q, 224 * Q)], fill=WHITE)
    d.polygon([(128 * Q, 10 * Q), (247 * Q, 220 * Q), (9 * Q, 220 * Q)], fill=RED)
    d.polygon([(128 * Q, 58 * Q), (206 * Q, 196 * Q), (50 * Q, 196 * Q)], fill=WHITE)
    draw(d)
    save(img, name)


def path(d, pts, w):
    pts = [(x * Q, y * Q) for x, y in pts]
    d.line(pts, fill=BLACK, width=w * Q, joint="curve")
    for p in (pts[0], pts[-1]):
        d.ellipse([p[0] - w * Q / 2, p[1] - w * Q / 2, p[0] + w * Q / 2, p[1] + w * Q / 2], fill=BLACK)


def bend(way):
    def draw(d):
        pts = [(128 - way * 14, 184), (128 - way * 14, 160)] + [(128 - way * 14 + way * 40 * (1 - math.cos(a)), 160 - 40 * math.sin(a))
                                                               for a in [k * 0.13 for k in range(11)]]
        path(d, pts, 14)
        x, y = pts[-1]
        d.polygon([((x + way * 2) * Q, (y - 26) * Q), ((x + way * 34) * Q, (y - 2) * Q), ((x + way * 2) * Q, (y + 20) * Q)], fill=BLACK)
    return draw


def zigzag(d):
    path(d, [(118, 186), (118, 172), (140, 156), (140, 146), (116, 130), (116, 118), (128, 106), (128, 98)], 13)


def slope(d):
    d.polygon([(72 * Q, 186 * Q), (184 * Q, 186 * Q), (72 * Q, 150 * Q)], fill=BLACK)
    text(d, (132, 140), "12%", 30, BLACK, NARROW)


def works(d):
    path(d, [(104, 184), (120, 158), (138, 184)], 10)
    path(d, [(120, 158), (124, 130), (150, 146), (164, 176)], 9)
    d.ellipse([(116) * Q, 104 * Q, 136 * Q, 124 * Q], fill=BLACK)
    d.polygon([(150 * Q, 186 * Q), (192 * Q, 186 * Q), (174 * Q, 166 * Q)], fill=BLACK)


def give_way():
    img, d = sheet(256, 232)
    d.polygon([(2 * Q, 6 * Q), (254 * Q, 6 * Q), (128 * Q, 230 * Q)], fill=RED)
    d.polygon([(44 * Q, 32 * Q), (212 * Q, 32 * Q), (128 * Q, 182 * Q)], fill=WHITE)
    save(img, "cedez")


def radar():
    img, d = sheet(256, 256)
    d.rounded_rectangle([3 * Q, 3 * Q, 253 * Q, 253 * Q], 16 * Q, fill=BLACK)
    d.rounded_rectangle([8 * Q, 8 * Q, 248 * Q, 248 * Q], 12 * Q, fill=WHITE)
    # voiture vue de face, et les ondes du radar
    d.rounded_rectangle([34 * Q, 92 * Q, 138 * Q, 140 * Q], 12 * Q, fill=BLACK)
    d.polygon([(52 * Q, 92 * Q), (64 * Q, 58 * Q), (108 * Q, 58 * Q), (120 * Q, 92 * Q)], fill=BLACK)
    d.polygon([(62 * Q, 88 * Q), (70 * Q, 66 * Q), (102 * Q, 66 * Q), (110 * Q, 88 * Q)], fill=WHITE)
    for x in (40, 114):
        d.rectangle([x * Q, 136 * Q, (x + 18) * Q, 154 * Q], fill=BLACK)
    for x in (52, 120):
        d.ellipse([(x - 7) * Q, 105 * Q, (x + 7) * Q, 119 * Q], fill=WHITE)
    for r in (26, 46, 66):
        d.arc([(222 - r) * Q, (60 - r) * Q, (222 + r) * Q, (60 + r) * Q], 118, 196, fill=BLACK, width=8 * Q)
    text(d, (128, 184), "CONTRÔLES", 34, BLACK, NARROW, 220)
    text(d, (128, 218), "AUTOMATIQUES", 34, BLACK, NARROW, 220)
    save(img, "radar")


def stop():
    img, d = sheet(256, 256)
    for r, c in ((126, WHITE), (118, RED)):
        d.polygon([((128 + r * math.cos(math.pi / 8 + k * math.pi / 4)) * Q, (128 + r * math.sin(math.pi / 8 + k * math.pi / 4)) * Q) for k in range(8)], fill=c)
    text(d, (128, 130), "STOP", 78, WHITE, NARROW)
    save(img, "stop")


def priority():
    img, d = sheet(256, 256)
    for r, c in ((126, (90, 90, 90)), (122, WHITE), (84, YELLOW)):
        d.polygon([(128 * Q, (128 - r) * Q), ((128 + r) * Q, 128 * Q), (128 * Q, (128 + r) * Q), ((128 - r) * Q, 128 * Q)], fill=c)
    save(img, "priorite")


def chevron(way):
    img, d = sheet(192, 192, BLUE + (255,))
    d.rectangle([4 * Q, 4 * Q, 188 * Q, 188 * Q], outline=WHITE, width=5 * Q)
    for k in range(2):
        x = 40 + k * 62 if way > 0 else 152 - k * 62
        d.polygon([(x * Q, 24 * Q), ((x + way * 34) * Q, 24 * Q), ((x + way * 82) * Q, 96 * Q), ((x + way * 34) * Q, 168 * Q), (x * Q, 168 * Q), ((x + way * 48) * Q, 96 * Q)], fill=WHITE)
    save(img, "virage_droite" if way > 0 else "virage_gauche")


def town(name, s, leaving=False):
    img, d = sheet(384, 128, RED + (255,))
    d.rectangle([10 * Q, 10 * Q, 374 * Q, 118 * Q], fill=WHITE)
    text(d, (192, 66), s, 58, BLACK, NARROW, 340)
    if leaving:
        d.line([(14 * Q, 114 * Q), (370 * Q, 14 * Q)], fill=RED, width=13 * Q)
    save(img, name)


def arrow(name, s, km, way, color=WHITE, ink=BLACK):
    """Panneau de direction en forme de flèche."""
    img, d = sheet(512, 116)
    p = [(4, 6), (456, 6), (508, 58), (456, 110), (4, 110)]
    if way < 0:
        p = [(512 - x, y) for x, y in p]
    d.polygon([(x * Q, y * Q) for x, y in p], fill=ink)
    c = (238, 58)
    q = [(c[0] + (x - c[0]) * 0.975 if way > 0 else 512 - (c[0] + ((512 - x) - c[0]) * 0.975), 58 + (y - 58) * 0.87) for x, y in p]
    d.polygon([(x * Q, y * Q) for x, y in q], fill=color)
    x0 = 28 if way > 0 else 72
    text(d, (x0, 60), s, 56, ink, NARROW, 330 if km else 400, "lm")
    if km:
        text(d, (446 if way > 0 else 490, 60), km, 56, ink, NARROW, 70, "rm")
    save(img, name)


def board(name, size, back, lines, extra=None):
    img, d = sheet(size[0], size[1], back + (255,))
    if extra:
        extra(d)
    for s, x, y, h, color, width in lines:
        text(d, (x, y), s, h, color, SANS, width)
    save(img, name)


for n in (30, 50, 70, 80, 90):
    limit(n)
triangle("danger_droite", bend(1))
triangle("danger_gauche", bend(-1))
triangle("danger_lacets", zigzag)
triangle("danger_descente", slope)
triangle("danger_travaux", works)
give_way()
stop()
radar()
priority()
chevron(1)
chevron(-1)
town("valbrune", "VALBRUNE")
town("valbrune_fin", "VALBRUNE", True)
town("granges", "LES GRANGES")
for way, tag in ((1, "d"), (-1, "g")):
    arrow("dir_col_" + tag, "COL DU CORBEAU", "3", way)
    arrow("dir_za_" + tag, "Z.A. QUATRE-VENTS", "1", way)
    arrow("dir_valbrune_" + tag, "VALBRUNE", "", way)
    arrow("dir_n107_" + tag, "NATIONALE 107", "", way, GREEN, WHITE)
    arrow("dir_carriere_" + tag, "CARRIÈRE BLANCHE", "", way)
    arrow("dir_belvedere_" + tag, "BELVÉDÈRE", "", way, (118, 74, 40), WHITE)
    arrow("dir_granges_" + tag, "LES GRANGES", "", way)

board("col", (512, 256), (118, 74, 40), [("COL DU CORBEAU", 256, 92, 60, WHITE, 460), ("alt. 1 210 m", 256, 180, 52, WHITE, 400)],
      lambda d: d.rectangle([10 * Q, 10 * Q, 502 * Q, 246 * Q], outline=WHITE, width=6 * Q))
board("station", (512, 128), (196, 30, 34), [("RELAIS 107", 256, 66, 88, WHITE, 480)])


def totem(d):
    d.rectangle([0, 0, 256 * Q, 150 * Q], fill=(196, 30, 34))
    for k, (s, p) in enumerate((("SP 95", "1,49"), ("SP 98", "1,58"), ("Gazole", "1,41"))):
        y = 190 + k * 96
        d.rectangle([128 * Q, (y - 30) * Q, 244 * Q, (y + 34) * Q], fill=(12, 14, 12))
        text(d, (186, y + 2), p, 50, (255, 176, 40), SANS)
        text(d, (12, y + 2), s, 30, (30, 30, 34), SANS, 112, "lm")


board("totem", (256, 480), (232, 232, 228), [("RELAIS", 128, 48, 56, WHITE, 230), ("107", 128, 106, 62, WHITE, 230)], totem)
board("pieces", (1024, 160), (26, 30, 40), [("AUTO-PIÈCES 107", 512, 80, 112, (250, 190, 40), 960)])
board("halle", (1024, 160), (228, 228, 224), [("TRANSPORTS BERTHIER & FILS", 512, 82, 74, (20, 62, 140), 960)])
board("fonderie", (1024, 160), (70, 74, 78), [("FONDERIE DES QUATRE-VENTS", 512, 82, 70, (225, 225, 220), 960)])


def pub_marcel(d):
    d.rectangle([0, 200 * Q, 768 * Q, 384 * Q], fill=(222, 176, 60))
    for x, y in ((560, 292), (690, 292)):
        d.ellipse([(x - 40) * Q, (y - 40) * Q, (x + 40) * Q, (y + 40) * Q], fill=(28, 28, 30))
        d.ellipse([(x - 20) * Q, (y - 20) * Q, (x + 20) * Q, (y + 20) * Q], fill=(190, 192, 196))
    d.polygon([(p[0] * Q, p[1] * Q) for p in ((500, 286), (504, 244), (560, 232), (596, 196), (680, 196), (716, 236), (748, 246), (750, 286))], fill=(168, 38, 30))
    d.polygon([(p[0] * Q, p[1] * Q) for p in ((574, 232), (602, 204), (636, 204), (636, 232))], fill=(196, 216, 226))
    d.polygon([(p[0] * Q, p[1] * Q) for p in ((644, 232), (644, 204), (676, 204), (704, 232))], fill=(196, 216, 226))


def pub_oil(d):
    d.polygon([(p[0] * Q, p[1] * Q) for p in ((560, 110), (640, 110), (640, 90), (690, 90), (690, 110), (712, 134), (712, 340), (560, 340))], fill=(20, 62, 48))
    d.rectangle([576 * Q, 180 * Q, 696 * Q, 280 * Q], fill=(240, 214, 90))
    d.polygon([(p[0] * Q, p[1] * Q) for p in ((590, 226), (612, 212), (636, 226), (660, 212), (682, 226), (660, 240), (636, 230), (612, 240))], fill=(40, 26, 18))


def pub_tyre(d):
    d.ellipse([490 * Q, 60 * Q, 750 * Q, 320 * Q], fill=(26, 26, 28))
    d.ellipse([560 * Q, 130 * Q, 680 * Q, 250 * Q], fill=(196, 198, 202))
    for k in range(24):
        a = k * math.pi / 12
        d.line([((620 + 108 * math.cos(a)) * Q, (190 + 108 * math.sin(a)) * Q), ((620 + 128 * math.cos(a + 0.09)) * Q, (190 + 128 * math.sin(a + 0.09)) * Q)], fill=(70, 70, 74), width=5 * Q)


board("pub_marcel", (768, 384), (242, 236, 220), [("GARAGE MARCEL", 270, 84, 60, (150, 30, 24), 480), ("Toutes marques,", 230, 250, 44, BLACK, 420),
                                                    ("toutes misères.", 230, 306, 44, BLACK, 420)], pub_marcel)
board("pub_huile", (768, 384), (226, 222, 206), [("HUILE", 270, 90, 74, (20, 62, 48), 400), ("MOUSTACHE", 270, 170, 84, (20, 62, 48), 480),
                                                   ("10W40 · Votre moteur vous dira merci", 270, 290, 34, BLACK, 480)], pub_oil)
board("pub_pneus", (768, 384), (246, 196, 24), [("PNEUS", 240, 96, 84, BLACK, 420), ("GOMMARD", 240, 184, 84, BLACK, 440),
                                                  ("Ça tient. Même quand vous, non.", 240, 300, 32, BLACK, 440)], pub_tyre)
print(len(os.listdir(OUT)), "images")


# ---------------------------------------------------------------------------
# Réclames peintes sur les pignons, délavées et écaillées par les années
# ---------------------------------------------------------------------------
def worn(name, size, back, draw, seed):
    import numpy as np
    w, h = size
    img = Image.new("RGBA", (w * Q, h * Q), back + (255,))
    draw(ImageDraw.Draw(img))
    img = img.resize((w, h), Image.LANCZOS)
    rng = np.random.default_rng(seed)
    wear = np.zeros((h, w))
    for step, k in ((128, 0.9), (48, 0.8), (16, 0.6), (5, 0.45), (2, 0.25)):
        small = Image.fromarray((rng.random((h // step + 2, w // step + 2)) * 255).astype("uint8"))
        wear += (np.asarray(small.resize((w, h), Image.BICUBIC), float) / 255 - 0.5) * k
    y, x = np.mgrid[0:h, 0:w]
    edge = np.minimum(np.minimum(x, w - 1 - x) / w, np.minimum(y, h - 1 - y) / h)
    wear += np.clip(0.05 - edge, 0, 1) * 9.0                    # les bords partent en premier
    runs = Image.fromarray((rng.random((1, w // 7)) * 255).astype("uint8")).resize((w, 1), Image.BICUBIC)
    wear += (np.asarray(runs, float) / 255 - 0.5) * 0.35 * (y / h)
    a = np.asarray(img, float)
    grey = a[..., :3].mean(-1, keepdims=True)
    faded = a[..., :3] * 0.62 + grey * 0.18 + np.array([206, 196, 176]) * 0.20     # soleil
    faded *= (0.90 + 0.16 * (wear[..., None]))
    alpha = np.clip((np.quantile(wear, 0.80) - wear) * 11.0, 0, 1) * 0.92
    out = np.concatenate([np.clip(faded, 0, 255), alpha[..., None] * 255], -1).astype("uint8")
    Image.fromarray(out, "RGBA").save(f"{OUT}/{name}.png", optimize=True)


def frame(d, w, h, color, t=10):
    d.rectangle([t * Q, t * Q, (w - t) * Q, (h - t) * Q], outline=color, width=8 * Q)


def mur_gommard(d):
    frame(d, 768, 560, (30, 40, 80))
    text(d, (384, 120), "PNEUS", 110, (30, 40, 80), SANS, 560)
    text(d, (384, 262), "GOMMARD", 150, (176, 30, 26), SANS, 680)
    text(d, (384, 392), "LA ROUTE EST À VOUS", 54, (30, 40, 80), SANS, 640)
    text(d, (384, 474), "chez votre garagiste", 44, (30, 40, 80), SANS, 520)


def mur_moustache(d):
    frame(d, 768, 560, (240, 220, 150))
    text(d, (384, 110), "HUILE", 96, (240, 220, 150), SANS, 520)
    text(d, (384, 232), "MOUSTACHE", 140, (240, 220, 150), SANS, 680)
    pts = [(384, 352), (330, 322), (262, 330), (206, 372), (170, 352), (196, 404), (262, 414), (334, 396), (384, 372),
           (434, 396), (506, 414), (572, 404), (598, 352), (562, 372), (506, 330), (438, 322)]
    d.polygon([(x * Q, y * Q) for x, y in pts], fill=(240, 220, 150))
    text(d, (384, 480), "le bon poil du moteur", 48, (240, 220, 150), SANS, 560)


def mur_limonade(d):
    frame(d, 768, 560, (236, 232, 214))
    text(d, (384, 118), "BUVEZ LA", 70, (236, 232, 214), SANS, 460)
    text(d, (384, 246), "LIMONADE", 142, (250, 206, 60), SANS, 660)
    text(d, (384, 362), "DES QUATRE-VENTS", 66, (236, 232, 214), SANS, 640)
    text(d, (384, 466), "fraîche comme là-haut", 48, (250, 206, 60), SANS, 560)


def mur_savon(d):
    text(d, (384, 130), "SAVON", 120, (26, 74, 62), SANS, 560)
    text(d, (384, 274), "LA MARMOTTE", 118, (176, 60, 24), SANS, 690)
    d.rectangle([90 * Q, 352 * Q, 678 * Q, 360 * Q], fill=(26, 74, 62))
    text(d, (384, 440), "72 % d'huile · 100 % propre", 48, (26, 74, 62), SANS, 640)


def mur_marcel(d):
    frame(d, 1100, 460, (150, 30, 24))
    text(d, (550, 116), "GARAGE MARCEL", 132, (150, 30, 24), SANS, 1000)
    text(d, (550, 238), "MÉCANIQUE · TÔLERIE · PEINTURE", 58, (28, 28, 40), SANS, 980)
    d.rectangle([120 * Q, 292 * Q, 980 * Q, 300 * Q], fill=(150, 30, 24))
    text(d, (550, 362), "DEPUIS 1974 — ON RÉPARE TOUT, MÊME LES ESPOIRS", 40, (28, 28, 40), SANS, 980)


worn("mur_marcel", (1100, 460), (232, 224, 200), mur_marcel, 21)
worn("mur_gommard", (768, 560), (232, 196, 84), mur_gommard, 3)
worn("mur_moustache", (768, 560), (20, 66, 54), mur_moustache, 5)
worn("mur_limonade", (768, 560), (32, 78, 140), mur_limonade, 8)
worn("mur_savon", (768, 560), (228, 218, 190), mur_savon, 13)
print(len(os.listdir(OUT)), "images avec les réclames")
