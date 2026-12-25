"""L'image du garage de Marcel : garage_murs.py <image.jpg>. En haut, affiches, plaques, étiquettes et pneus ; en bas, l'usure du sol.
Toutes les marques sont inventées. Les places des morceaux sont reprises dans projet/scripts/world/garage_decor.gd (RECTS)."""
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from annonces import clouds

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../projet/assets/polices/")
K = 3                                      # dessiné trois fois plus grand, puis réduit
dice = random.Random(94)
CREAM, INK = (236, 226, 200), (28, 26, 26)
RED, BLUE, YELLOW, GREEN = (176, 34, 26), (24, 54, 116), (232, 180, 40), (28, 88, 58)


class Card:
    """Un morceau de l'image, dessiné en pixels de l'image finie."""

    def __init__(self, w, h, color):
        self.w, self.h = w, h
        self.im = Image.new("RGB", (w * K, h * K), color)
        self.d = ImageDraw.Draw(self.im)

    def box(self, x0, y0, x1, y1, color, r=0, line=None, width=1):
        self.d.rounded_rectangle([x0 * K, y0 * K, x1 * K, y1 * K], r * K, fill=color, outline=line, width=int(width * K))

    def disc(self, x, y, r, color, line=None, width=1):
        self.d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=color, outline=line, width=int(width * K))

    def poly(self, points, color):
        self.d.polygon([(x * K, y * K) for x, y in points], fill=color)

    def line(self, points, color, width):
        self.d.line([(x * K, y * K) for x, y in points], fill=color, width=max(1, int(width * K)), joint="curve")

    def text(self, x, y, words, size, color, font="large", room=0, edge=None):
        """Centré en (x, y), réduit s'il dépasse "room"."""
        room = room or self.w - 12
        while True:
            f = ImageFont.truetype(FONTS + font + ".ttf", int(size * K))
            b = f.getbbox(words)
            if b[2] - b[0] <= room * K or size < 5:
                break
            size *= 0.95
        self.d.text((x * K - (b[0] + b[2]) / 2, y * K - (b[1] + b[3]) / 2), words, font=f, fill=color,
                    stroke_width=int(K * 1.5) if edge else 0, stroke_fill=edge)

    def done(self, age=0.5, rust=0.0):
        """Papier jauni et traces de doigts, ou émail écaillé."""
        a = np.asarray(self.im.resize((self.w, self.h), Image.LANCZOS), dtype=float)
        seed = dice.randrange(9999)
        a *= (1.0 - 0.30 * age * clouds(self.w, self.h, 60, seed))[..., None]
        a = a * (1 - 0.12 * age) + np.array([190, 158, 104]) * 0.12 * age
        if rust > 0.0:
            yy, xx = np.mgrid[0:self.h, 0:self.w]
            edge = np.minimum(np.minimum(xx, self.w - 1 - xx), np.minimum(yy, self.h - 1 - yy))
            chip = clouds(self.w, self.h, 14, seed + 1) + 0.35 * np.exp(-edge / 5.0)
            m = np.clip((chip - (0.86 - 0.12 * rust)) * 14, 0, 1)[..., None]
            tone = np.array([88, 42, 20]) * (0.6 + 0.7 * clouds(self.w, self.h, 8, seed + 2))[..., None]
            a = a * (1 - m) + tone * m
        return Image.fromarray(np.clip(a, 0, 255).astype("uint8"))


def hatch(c, x, y, s, color, glass):
    """Une petite voiture des années 80 vue de côté."""
    c.poly([(x - 50 * s, y), (x - 50 * s, y - 15 * s), (x - 24 * s, y - 20 * s), (x - 8 * s, y - 38 * s), (x + 34 * s, y - 38 * s),
            (x + 48 * s, y - 20 * s), (x + 50 * s, y)], color)
    c.poly([(x - 17 * s, y - 21 * s), (x - 5 * s, y - 34 * s), (x + 8 * s, y - 34 * s), (x + 8 * s, y - 21 * s)], glass)
    c.poly([(x + 12 * s, y - 21 * s), (x + 12 * s, y - 34 * s), (x + 31 * s, y - 34 * s), (x + 40 * s, y - 21 * s)], glass)
    for wx in (-29, 30):
        c.disc(x + wx * s, y, 9.5 * s, INK)
        c.disc(x + wx * s, y, 5 * s, (178, 178, 174))


def drop(c, x, y, r, color):
    c.poly([(x, y - 2.3 * r), (x - 0.86 * r, y - 0.5 * r), (x + 0.86 * r, y - 0.5 * r)], color)
    c.disc(x, y, r, color)


def tyre_front(c, x, y, r):
    c.disc(x, y, r, INK)
    for i in range(28):
        a = i / 28 * 2 * np.pi
        c.line([(x + np.cos(a) * r * 0.93, y + np.sin(a) * r * 0.93), (x + np.cos(a) * r * 1.04, y + np.sin(a) * r * 1.04)], INK, r * 0.09)
    c.disc(x, y, r * 0.74, (70, 68, 66))
    c.disc(x, y, r * 0.62, (190, 188, 180))
    c.disc(x, y, r * 0.18, (84, 82, 80))


def poster_oil():
    c = Card(224, 312, (238, 190, 52))
    for i in range(12):                                        # rayons
        a = i / 12 * 2 * np.pi
        c.poly([(112, 142), (112 + 300 * np.cos(a), 142 + 300 * np.sin(a)), (112 + 300 * np.cos(a + 0.26), 142 + 300 * np.sin(a + 0.26))], (246, 210, 96))
    drop(c, 112, 162, 52, (120, 52, 14))
    drop(c, 104, 166, 36, (168, 86, 22))
    c.disc(94, 158, 9, (244, 206, 130))
    c.box(0, 0, 224, 50, RED)
    c.text(112, 25, "VAUDRAC", 36, CREAM, "enseigne")
    c.text(112, 244, "L'huile qui a", 23, INK, "bd")
    c.text(112, 270, "de la mémoire", 23, INK, "bd")
    c.text(112, 299, "15W40  ·  toutes saisons", 12, RED)
    return c.done(0.7)


def poster_tyre():
    c = Card(224, 312, (30, 66, 120))
    c.box(0, 204, 224, 312, (222, 214, 192))
    tyre_front(c, 112, 134, 74)
    c.text(112, 32, "CRANTIN", 42, YELLOW, "course", edge=INK)
    c.text(112, 232, "Il pleut ?", 28, BLUE, "bd")
    c.text(112, 262, "Et alors.", 28, RED, "bd")
    c.text(112, 296, "PNEUS CRANTIN  ·  CLERMAUX", 11, INK)
    return c.done(0.8)


def poster_battery():
    c = Card(224, 312, (196, 40, 30))
    c.poly([(136, 54), (62, 172), (106, 172), (80, 244), (164, 134), (118, 134)], (250, 214, 60))
    c.box(50, 176, 174, 246, INK, 5)
    c.box(66, 166, 84, 177, (170, 170, 166), 2)
    c.box(140, 166, 158, 177, (170, 170, 166), 2)
    c.text(112, 212, "45 Ah", 30, CREAM)
    c.text(112, 28, "ÉLECTRANE", 34, CREAM, "large")
    c.text(112, 274, "Même en février.", 25, CREAM, "bd")
    c.text(112, 300, "la batterie du matin", 12, (250, 214, 60))
    return c.done(0.5)


def poster_rally():
    c = Card(224, 312, (226, 216, 190))
    c.poly([(0, 190), (60, 104), (104, 150), (158, 78), (224, 160), (224, 210), (0, 210)], (92, 128, 140))
    c.poly([(158, 78), (142, 100), (156, 106), (172, 98)], (244, 242, 232))
    c.box(0, 196, 224, 240, (128, 98, 64))
    for x, y, r in ((186, 214, 16), (204, 204, 20), (172, 224, 10)):
        c.disc(x, y, r, (178, 150, 112))
    hatch(c, 104, 224, 1.35, RED, (40, 50, 60))
    c.box(88, 196, 108, 212, CREAM)
    c.text(98, 204, "27", 12, INK)
    c.text(112, 32, "RALLYE DES CRÊTES", 24, RED, "course")
    c.text(112, 60, "1er et 2 octobre 1988", 14, INK)
    c.text(112, 266, "9 spéciales · 112 km", 17, INK)
    c.text(112, 292, "Buvette au col", 15, RED, "bd")
    return c.done(1.0)


def calendar():
    c = Card(176, 312, (240, 236, 224))
    c.box(0, 0, 176, 146, (150, 190, 214))
    c.poly([(0, 100), (50, 62), (98, 92), (140, 56), (176, 84), (176, 146), (0, 146)], (74, 112, 74))
    c.poly([(70, 146), (92, 100), (98, 100), (128, 146)], (136, 132, 126))
    hatch(c, 92, 136, 0.62, YELLOW, (40, 50, 60))
    c.box(0, 146, 176, 170, GREEN)
    c.text(88, 158, "FILTRES TAMISOL", 15, CREAM)
    c.text(88, 184, "JUIN 1994", 18, INK)
    for i, letter in enumerate("LMMJVSD"):
        c.text(16 + i * 24, 204, letter, 11, RED)
    for day in range(1, 31):                                   # le 1er juin 1994 était un mercredi
        at = day + 1
        x, y = 16 + at % 7 * 24, 222 + at // 7 * 19
        c.text(x, y, str(day), 12, RED if at % 7 == 6 else INK)
        if day in (3, 9, 17, 24):
            c.disc(x, y, 9, None, RED, 1.4)
    return c.done(0.5)


def paint_chart():
    c = Card(240, 312, (242, 238, 228))
    c.text(120, 23, "NACRÉLIA", 27, BLUE, "enseigne")
    c.text(120, 53, "laques automobiles", 12, INK)
    tones = [(178, 28, 24), (214, 92, 28), (236, 188, 48), (242, 234, 208), (96, 132, 74), (24, 78, 54), (120, 172, 196), (30, 72, 146), (20, 32, 72),
             (92, 34, 60), (152, 118, 88), (84, 60, 44), (208, 208, 204), (140, 144, 148), (70, 74, 80), (24, 24, 26)]
    names = ["Cerise", "Potiron", "Mimosa", "Coquille", "Tilleul", "Sapin", "Glacier", "Lavoir", "Minuit", "Prune", "Noisette", "Café", "Givre", "Galet",
             "Ardoise", "Réglisse"]
    for i, tone in enumerate(tones):
        x, y = 12 + i % 4 * 55, 64 + i // 4 * 61
        c.box(x, y, x + 50, y + 42, tone, 3)
        c.text(x + 25, y + 50, names[i], 9, INK, room=52)
    return c.done(0.4)


def pegboard():
    """Panneau perforé : chaque outil a sa place, dessinée au feutre."""
    c = Card(736, 312, (150, 122, 86))
    for y in range(12, 312, 14):
        for x in range(12, 736, 14):
            c.disc(x, y, 1.4, (76, 58, 38))
    steel, dark, light = (150, 153, 158), (62, 64, 68), (196, 198, 202)

    def spanner(x, y, h, w):
        c.line([(x, y + w), (x, y + h - w)], steel, w * 0.62)
        c.line([(x - w * 0.12, y + w), (x - w * 0.12, y + h - w)], light, w * 0.16)
        for end in (y + w * 0.6, y + h - w * 0.6):
            c.disc(x, end, w * 0.85, steel)
        c.poly([(x - w * 0.36, y - w * 0.5), (x + w * 0.36, y - w * 0.5), (x + w * 0.3, y + w * 0.7), (x - w * 0.3, y + w * 0.7)], (92, 74, 50))
        c.disc(x, y + h - w * 0.6, w * 0.42, (92, 74, 50))

    for i in range(9):
        spanner(30 + i * 25, 34, 168 - i * 13, 13.5 - i * 0.8)
    for i, tone in enumerate([RED, RED, YELLOW, YELLOW, BLUE, BLUE]):          # tournevis
        x, h = 276 + i * 24, 58 - i * 4
        c.box(x - 6, 36, x + 6, 82, tone, 5)
        c.line([(x, 82), (x, 82 + h)], light, 3.4)
    for i in range(3):                                                        # marteaux
        x = 446 + i * 44
        c.line([(x, 52), (x, 176)], (150, 100, 52), 8)
        c.box(x - 19, 36, x + 17, 56, (dark, dark, INK)[i], 4)
    for i in range(3):                                                        # pinces
        x = 584 + i * 46
        grip = (RED, BLUE, YELLOW)[i]
        c.line([(x + 4, 74), (x - 11, 142)], grip, 8)
        c.line([(x - 4, 74), (x + 11, 142)], grip, 8)
        c.poly([(x - 9, 78), (x - 4, 36), (x + 4, 36), (x + 9, 78)], dark)
        c.disc(x, 72, 4, light)
    c.line([(280, 214), (404, 214)], steel, 9)                                 # clé en croix
    c.line([(342, 162), (342, 268)], steel, 9)
    for x, y in ((280, 214), (404, 214), (342, 162), (342, 268)):
        c.disc(x, y, 9, dark)
    for i, r in enumerate((34, 28, 38)):                                       # courroies
        x = 468 + i * 56
        c.d.ellipse([(x - r * 0.5) * K, 186 * K, (x + r * 0.5) * K, (186 + r * 2.5) * K], outline=(26, 26, 28), width=5 * K)
    c.box(628, 176, 716, 188, dark, 3)                                         # scie à métaux
    c.line([(636, 182), (636, 214), (712, 214)], light, 3)
    c.box(700, 180, 722, 226, RED, 5)
    for i in range(12):                                                       # douilles
        c.disc(38 + i * 19, 262, 8.6 - i * 0.35, light)
        c.disc(38 + i * 19, 262, 5.0 - i * 0.25, INK)
    c.box(26, 276, 262, 284, RED)
    c.text(120, 298, "OUTIL PRIS = OUTIL RENDU", 13, CREAM, "pochoir", 220)
    c.d.rectangle([0, 0, 736 * K - 1, 312 * K - 1], outline=(82, 60, 38), width=6 * K)
    return c.done(0.9)


def enamel_oil():
    c = Card(288, 192, BLUE)
    c.box(7, 7, 281, 185, None, 10, CREAM, 4)
    drop(c, 48, 106, 21, YELLOW)
    c.text(174, 66, "Huiles", 30, YELLOW, "enseigne", 180)
    c.text(174, 110, "VAUDRAC", 40, CREAM, "large", 190)
    c.text(144, 158, "VIDANGE · GRAISSAGE", 18, CREAM)
    return c.done(0.25, 0.8)


def enamel_plug():
    c = Card(288, 192, CREAM)
    c.box(0, 0, 288, 58, RED)
    c.text(144, 30, "FLAMARD", 40, CREAM, "large")
    c.text(176, 96, "LA BOUGIE", 28, INK, "large", 200)
    c.text(176, 130, "qui ne fait pas d'étincelles", 14, INK, "bd", 200)
    c.text(176, 146, "sauf dans le moteur", 14, INK, "bd", 200)
    c.box(38, 74, 52, 116, (246, 246, 240), 3, INK, 1.5)
    c.box(32, 114, 58, 134, (150, 150, 150), 2, INK, 1.5)
    c.box(38, 134, 52, 160, (120, 120, 120), 0, INK, 1.5)
    c.line([(45, 160), (45, 166), (56, 172), (56, 160)], INK, 3)
    return c.done(0.25, 0.7)


def enamel_brake():
    c = Card(192, 192, YELLOW)
    c.disc(96, 88, 62, INK)
    c.disc(96, 88, 48, (190, 190, 186))
    c.disc(96, 88, 21, INK)
    for i in range(10):
        a = i / 10 * 2 * np.pi
        c.disc(96 + 35 * np.cos(a), 88 + 35 * np.sin(a), 3.4, INK)
    c.poly([(134, 48), (170, 70), (166, 118), (128, 124)], RED)
    c.text(96, 170, "FREINS SABOTIER", 20, INK, "large")
    return c.done(0.25, 0.9)


def cabin_plate():
    c = Card(448, 112, (216, 222, 226))
    c.box(6, 6, 442, 106, None, 6, BLUE, 4)
    c.text(224, 48, "PEINTURE", 50, BLUE, "large")
    c.text(224, 88, "masque obligatoire", 17, RED)
    return c.done(0.3, 0.4)


def drum():
    """Enroulé autour d'un fût : cerclages, étiquette, coulures. Il est teinté par la couleur du fût."""
    c = Card(320, 192, (226, 226, 226))
    for y in (4, 62, 126, 186):
        c.box(0, y - 4, 320, y, (252, 252, 252))
        c.box(0, y, 320, y + 5, (122, 122, 122))
    for x in (0, 160):
        c.box(x + 40, 72, x + 120, 120, (248, 240, 212))
        c.text(x + 80, 87, "VAUDRAC", 16, (150, 20, 14), "large", 74)
        c.text(x + 80, 108, "200 L", 14, INK, "large", 74)
    for _ in range(16):
        x = dice.uniform(0, 320)
        c.line([(x, 0), (x, dice.uniform(12, 90))], (108, 92, 80), dice.uniform(0.6, 2.2))
    return c.done(0.9, 0.5)


def drawers():
    c = Card(256, 192, (150, 22, 18))
    y = 6
    for h in (22, 22, 22, 32, 32, 40):
        c.box(6, y, 250, y + h - 3, (178, 30, 24), 2, (96, 12, 10), 1.5)
        c.box(28, y + 4, 228, y + 9, (196, 198, 202), 1)
        c.box(28, y + 9, 228, y + 11, (76, 10, 8), 0)
        y += h
    c.box(12, 160, 58, 182, CREAM, 2)
    c.text(35, 171, "NE PAS PRÊTER", 9, INK, room=42)
    c.disc(224, 168, 10, YELLOW)
    c.text(224, 168, "27", 10, INK)
    return c.done(0.9, 0.25)


def clock():
    c = Card(160, 160, (54, 56, 60))
    c.disc(80, 80, 76, (92, 94, 98))
    c.disc(80, 80, 70, (240, 236, 222))
    for i in range(60):
        a = i / 60 * 2 * np.pi
        r = 58 if i % 5 == 0 else 63
        c.line([(80 + r * np.sin(a), 80 - r * np.cos(a)), (80 + 67 * np.sin(a), 80 - 67 * np.cos(a))], INK, 3 if i % 5 == 0 else 1)
    c.text(80, 48, "CRANTIN", 13, RED, "course")
    for a, r, w in ((10.17 / 12, 34, 5), (10 / 60, 52, 3.4)):                # arrêtée à dix heures dix, comme en vitrine
        a *= 2 * np.pi
        c.line([(80, 80), (80 + r * np.sin(a), 80 - r * np.cos(a))], INK, w)
    c.disc(80, 80, 5, RED)
    return c.done(0.4)


def tyre():
    """Une bande : flanc, épaule, sculptures, épaule, flanc (v en travers, u autour)."""
    c = Card(256, 224, (30, 30, 31))
    c.box(0, 74, 256, 150, (38, 38, 39))
    for y in (88, 104, 120, 136):
        c.box(0, y - 2, 256, y + 2, (10, 10, 11))
    for x in range(0, 256, 16):
        for y0, y1, lean in ((62, 86, 6), (90, 102, -5), (106, 118, 5), (122, 134, -5), (138, 162, 6)):
            c.line([(x + 4, y0), (x + 4 + lean, y1)], (10, 10, 11), 3)
    for y in (12, 50, 174, 212):
        c.box(0, y, 256, y + 2, (52, 52, 53))
    for y in (24, 37, 187, 200):                             # pas d'inscription : l'image est posée en miroir une fois sur deux
        c.box(0, y, 256, y + 1, (44, 44, 45))
    return c.done(0.5)


def carton(brand, what, tone, size, ink=CREAM):
    w, h = size
    c = Card(w, h, (172, 132, 88))
    c.box(0, h * 0.47, w, h * 0.53, (194, 160, 112))
    c.box(w * 0.12, h * 0.16, w * 0.88, h * 0.84, tone, 2)
    c.text(w / 2, h * 0.38, brand, h * 0.24, ink, "large", w * 0.68)
    c.text(w / 2, h * 0.66, what, h * 0.14, ink, "large", w * 0.68)
    return c.done(0.8)


def can(brand, what, base, band):
    c = Card(96, 128, base)
    c.box(0, 30, 96, 84, band)
    c.text(48, 48, brand, 20, CREAM, "large", 84)
    c.text(48, 70, what, 14, YELLOW, "large", 80)
    drop(c, 48, 108, 8, band)
    return c.done(0.5)


def battery():
    c = Card(128, 96, (34, 34, 36))
    for x in range(8, 128, 8):
        c.line([(x, 26), (x, 96)], (24, 24, 25), 2)
    c.box(0, 0, 128, 24, (58, 58, 62))
    c.box(18, 36, 110, 76, RED, 3)
    c.text(64, 50, "ÉLECTRANE", 14, CREAM, "large", 84)
    c.text(64, 67, "12 V  45 Ah", 11, YELLOW, "large", 80)
    return c.done(0.5)


def notice():
    c = Card(144, 192, (238, 234, 222))
    c.disc(72, 72, 52, RED)
    c.disc(72, 72, 40, (238, 234, 222))
    c.box(42, 67, 94, 77, INK)
    c.box(94, 67, 102, 77, (220, 110, 40))
    c.line([(43, 43), (101, 101)], RED, 10)
    c.text(72, 144, "DÉFENSE", 22, INK)
    c.text(72, 168, "DE FUMER", 22, INK)
    return c.done(0.6, 0.3)


def extinguisher():
    c = Card(96, 160, (182, 22, 18))
    c.box(10, 52, 86, 122, CREAM, 2)
    c.text(48, 66, "EXTINCTEUR", 13, RED, "large", 70)
    for i in range(4):
        c.box(18, 78 + i * 10, 78 - i * 7, 81 + i * 10, (90, 86, 80))
    return c.done(0.4)


def plain():
    """Peinture ou plastique uni, un peu sale : la couleur vient du sommet."""
    a = 255 * (0.86 + 0.14 * clouds(128, 128, 40, 5))
    return Image.fromarray(np.repeat(np.clip(a, 0, 255)[..., None], 3, 2).astype("uint8"))


def floor():
    """Ce qui multiplie la photo du béton : 32 m sur 20, le coin en haut à gauche est x -96, z 26."""
    w, h, m = 2048, 1280, 64
    out = np.ones((h, w, 3))
    out *= (0.84 + 0.22 * clouds(w, h, 300, 11))[..., None]

    def layer(draw, blur, strength, tone=(0.10, 0.085, 0.07), breakup=0.0, scale=40, seed=3):
        im = Image.new("L", (w, h), 0)
        draw(ImageDraw.Draw(im))
        a = np.asarray(im.filter(ImageFilter.GaussianBlur(blur)), dtype=float) / 255.0
        if breakup > 0.0:
            a = np.clip(a * (1 + breakup) - breakup * 1.3 * clouds(w, h, scale, seed), 0, 1)
        a = (a * strength)[..., None]
        out[:] = out * (1 - a) + out * np.array(tone) * a

    def at(x, z):
        return (x + 96) * m, (z - 26) * m

    def spots(d, items):
        for x, z, r in items:
            px, pz = at(x, z)
            for _ in range(9):
                q = r * m * dice.uniform(0.35, 0.8)
                ox, oz = dice.gauss(0, 0.42) * r * m, dice.gauss(0, 0.42) * r * m
                d.ellipse([px + ox - q, pz + oz - q * 0.8, px + ox + q, pz + oz + q * 0.8], fill=255)

    def tracks(d):
        for x in (-80.0, -72.9, -88.4):
            for lane in range(4):
                for side in (-0.68, 0.68):
                    drift = dice.uniform(-0.55, 0.55)
                    pts = [at(x + side + drift * (k / 12.0) ** 2 + 0.02 * dice.random(), 36.2 + k * 0.84) for k in range(13)]
                    d.line(pts, fill=dice.randrange(70, 170), width=int(0.145 * m), joint="curve")

    big = [(-80, 41.8, 0.62), (-80.3, 38.6, 0.30), (-72.9, 36.6, 0.70), (-72.5, 39.6, 0.34), (-67.5, 28.6, 0.40), (-65.6, 40.6, 0.55), (-66.0, 36.7, 0.26),
           (-85.2, 43.6, 0.32), (-76.8, 28.4, 0.24), (-92.9, 42.4, 0.3)]
    layer(tracks, 2.2, 0.55, breakup=0.8, scale=26, seed=21)
    layer(lambda d: spots(d, big), 16, 0.42)                                  # auréoles
    layer(lambda d: spots(d, [(x, z, r * 0.62) for x, z, r in big]), 4, 0.88, breakup=0.35, scale=50, seed=8)
    drips = [(dice.gauss(x, 1.0), dice.gauss(z, 1.0), dice.uniform(0.012, 0.05)) for x, z, _ in big for _ in range(26)]
    layer(lambda d: [d.ellipse([at(x, z)[0] - r * m, at(x, z)[1] - r * m, at(x, z)[0] + r * m, at(x, z)[1] + r * m], fill=255) for x, z, r in drips], 0.8, 0.7)

    def joints(d):
        for x in range(-92, -64, 4):
            d.line([at(x, 26), at(x, 46)], fill=255, width=1)
        for z in (31, 36, 41):
            d.line([at(-96, z), at(-64, z)], fill=255, width=1)
        for _ in range(5):                                                    # fissures
            x, z, a = dice.uniform(-95, -65), dice.uniform(27, 45), dice.uniform(0, 6.3)
            pts = [at(x, z)]
            for _ in range(22):
                a += dice.gauss(0, 0.45)
                x, z = x + 0.13 * np.cos(a), z + 0.13 * np.sin(a)
                pts.append(at(x, z))
            d.line(pts, fill=190, width=1)
    layer(joints, 0.5, 0.75)

    def feet(d):                                                              # l'ombre au pied de ce que pose garage_decor.gd
        for x, z, sx, sz in ((-79.8, 26.35, 5.7, 0.6), (-87, 26.45, 5.2, 0.8), (-94.9, 27.2, 0.7, 0.7), (-93.6, 43.6, 0.7, 0.7), (-64.82, 36.6, 0.7, 1.4),
                             (-64.75, 40.2, 0.7, 0.7), (-64.75, 40.95, 0.7, 0.7), (-64.72, 42.7, 0.7, 0.7), (-65, 31, 1.0, 2.3), (-70, 27.3, 7.1, 1.2), (-66.4, 33.6, 0.65, 1.1),
                             (-80, 26, 32, 0.3), (-96, 36, 0.4, 20), (-64, 36, 0.4, 20)):
            x0, z0 = at(x - sx / 2 - 0.06, z - sz / 2 - 0.06)
            x1, z1 = at(x + sx / 2 + 0.06, z + sz / 2 + 0.06)
            d.rectangle([x0, z0, x1, z1], fill=255)
    layer(feet, 9, 0.62)

    paint = Image.new("L", (w, h), 0)                                         # lignes jaunes usées de la place du pont
    d = ImageDraw.Draw(paint)
    d.rectangle([*at(-76.7, 33.4), *at(-69.1, 42.6)], outline=255, width=6)
    a = np.asarray(paint, dtype=float) / 255.0
    a = np.clip(a * 1.9 - 1.7 * clouds(w, h, 30, 31), 0, 1)[..., None] * 0.75
    out = out * (1 - a) + np.array([0.93, 0.70, 0.16]) * a
    return Image.fromarray(np.clip(out * 255, 0, 255).astype("uint8"))


# Nom du morceau : (image, x, y).
def pieces():
    return {
        "oil": (poster_oil(), 0, 0), "tyre_ad": (poster_tyre(), 224, 0), "battery_ad": (poster_battery(), 448, 0), "rally": (poster_rally(), 672, 0),
        "calendar": (calendar(), 896, 0), "chart": (paint_chart(), 1072, 0), "pegboard": (pegboard(), 1312, 0),
        "enamel_oil": (enamel_oil(), 0, 316), "enamel_plug": (enamel_plug(), 288, 316), "enamel_brake": (enamel_brake(), 576, 316),
        "cabin": (cabin_plate(), 768, 316), "drum": (drum(), 1216, 316), "drawers": (drawers(), 1536, 316), "clock": (clock(), 1792, 316),
        "tyre": (tyre(), 0, 512),
        "carton_a": (carton("TAMISOL", "FILTRES À AIR", GREEN, (160, 112)), 256, 512),
        "carton_b": (carton("SABOTIER", "PLAQUETTES", BLUE, (160, 112)), 416, 512),
        "carton_c": (carton("FLAMARD", "BOUGIES x 48", RED, (160, 112)), 576, 512),
        "carton_d": (carton("BILLON", "ROULEMENTS", (226, 214, 180), (160, 112), INK), 256, 624),
        "box_a": (carton("TAMISOL", "T 27", YELLOW, (96, 96), INK), 416, 624),
        "box_b": (carton("ÉLECTRANE", "AMPOULES", CREAM, (96, 96), RED), 512, 624),
        "can_a": (can("VAUDRAC", "15W40", (52, 54, 58), RED), 736, 512), "can_b": (can("VAUDRAC", "GX 2 T", (198, 150, 34), BLUE), 832, 512),
        "can_c": (can("GÉLIA", "- 25 °C", (206, 208, 206), GREEN), 928, 512), "battery": (battery(), 1024, 512),
        "notice": (notice(), 1152, 512), "extinguisher": (extinguisher(), 1296, 512), "plain": (plain(), 1392, 512),
    }


def main():
    sheet = Image.new("RGB", (2048, 2048), (90, 86, 80))
    for name, (im, x, y) in pieces().items():
        sheet.paste(im, (x, y))
        print('\t"%s": Rect2(%d, %d, %d, %d),' % (name, x, y, *im.size))
    sheet.paste(floor(), (0, 768))
    sheet.save(sys.argv[1], quality=90, subsampling=0)


if __name__ == "__main__":
    main()
