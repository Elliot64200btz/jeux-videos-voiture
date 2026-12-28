"""Planche des cadrans et commandes d'habitacle. L'opacité dit ce qui s'éclaire la nuit.

Usage : python3 cadrans.py <dossier du projet>   -> assets/cars/cabine/cadrans.png et outils/cadrans.json
"""
import json
import math
import os
import random
import re
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(HERE, "..", "projet", "assets", "polices")
WIDE, HIGH, K = 3072, 2048, 3
random.seed(11)
sheet = Image.new("RGBA", (WIDE, HIGH), (14, 14, 15, 0))
cells, cursor = {}, [0, 0, 0]


class Case:
    """Case de la planche, dessinée trois fois plus grande ; g : ce qui s'éclaire."""

    def __init__(self, name, w, h, ground=(16, 16, 17)):
        x, y, row = cursor
        if x + w > WIDE:
            x, y, row = 0, y + row, 0
        assert y + h <= HIGH, "planche pleine"
        cursor[:] = [x + w, y, max(row, h)]
        cells[name] = [x / WIDE, y / HIGH, w / WIDE, h / HIGH]
        self.at, self.w, self.h = (x, y), w, h
        self.im, self.m = Image.new("RGB", (w * K, h * K), ground), Image.new("L", (w * K, h * K), 0)
        self.d, self.g = ImageDraw.Draw(self.im), ImageDraw.Draw(self.m)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        im = self.im.resize((self.w, self.h), Image.LANCZOS).convert("RGBA")
        im.putalpha(self.m.resize((self.w, self.h), Image.LANCZOS))
        sheet.paste(im, self.at)

    def draw(self, what, pts, fill, glow=0, **kw):
        pts = [tuple(q * K for q in p) for p in pts]
        if "width" in kw:
            kw["width"] = max(1, int(kw["width"] * K))
        if "radius" in kw:
            kw["radius"] = kw["radius"] * K
        getattr(self.d, what)(pts, fill=fill, **kw)
        getattr(self.g, what)(pts, fill=glow, **{k: v for k, v in kw.items() if k != "outline"})

    def line(self, pts, fill, width, glow=0):
        self.draw("line", pts, fill, glow, width=width)

    def disc(self, x, y, r, fill, glow=0):
        self.draw("ellipse", [(x - r, y - r), (x + r, y + r)], fill, glow)

    def ring(self, x, y, r, a0, a1, fill, width, glow=0):
        box = [(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K]
        self.d.arc(box, a0, a1, fill=fill, width=int(width * K))
        self.g.arc(box, a0, a1, fill=glow, width=int(width * K))

    def text(self, x, y, body, size, fill, glow=0, font="large", anchor="mm"):
        f = ImageFont.truetype(os.path.join(FONTS, font + ".ttf"), int(size * K))
        self.d.text((x * K, y * K), body, font=f, fill=fill, anchor=anchor)
        self.g.text((x * K, y * K), body, font=f, fill=glow, anchor=anchor)


def dim(c, k=0.30):
    return tuple(int(v * k) for v in c)


def lamp(c, x, y, r, what, color):
    """Témoin éteint : on devine le dessin."""
    ink = dim(color, 0.34)
    c.draw("rounded_rectangle", [(x - r * 1.25, y - r), (x + r * 1.25, y + r)], (9, 9, 10), 0, radius=r * 0.3)
    if what in "<>":
        s = -1 if what == "<" else 1
        c.draw("polygon", [(x + s * r * 0.9, y), (x, y - r * 0.75), (x, y - r * 0.3), (x - s * r * 0.8, y - r * 0.3), (x - s * r * 0.8, y + r * 0.3),
                           (x, y + r * 0.3), (x, y + r * 0.75)], ink)
    elif what == "huile":
        c.draw("polygon", [(x - r * 0.8, y - r * 0.1), (x + r * 0.3, y - r * 0.1), (x + r, y - r * 0.55), (x + r * 0.4, y + r * 0.5), (x - r * 0.6, y + r * 0.5)], ink)
    elif what == "batterie":
        c.draw("rectangle", [(x - r * 0.9, y - r * 0.4), (x + r * 0.9, y + r * 0.6)], ink)
        c.draw("rectangle", [(x - r * 0.6, y - r * 0.65), (x - r * 0.25, y - r * 0.4)], ink)
        c.draw("rectangle", [(x + r * 0.25, y - r * 0.65), (x + r * 0.6, y - r * 0.4)], ink)
    elif what == "phare":
        c.draw("pieslice", [(x - r * 0.2, y - r * 0.6), (x + r, y + r * 0.6)], ink, 0, start=-90, end=90)
        for i in range(4):
            c.line([(x - r, y + (i - 1.5) * r * 0.32), (x - r * 0.1, y + (i - 1.5) * r * 0.32)], ink, r * 0.13)
    else:
        c.ring(x, y, r * 0.75, 0, 360, ink, r * 0.18)
        c.text(x, y, what, r * 1.2, ink)


def cluster(name, ground, face, ink, accent, red, font, top=220, rpm=8, zone=6.5, thin=1.0, light=0, km=(61000, 248000)):
    mm = 2.9
    with Case("combine_%s_%d" % (name, top), 972, 342, ground) as c:
        for speed, x in ((True, 93.5), (False, 241.5)):
            x, y = x * mm, 55.0 * mm
            c.disc(x, y, 53 * mm, face, light)
            c.ring(x, y, 50.5 * mm, 0, 360, tuple(min(255, int(v * 1.6 + 10)) for v in face), 0.7 * mm)
            at = lambda v, r: (x - math.sin(math.radians(135 - 270 * v)) * r * mm, y - math.cos(math.radians(135 - 270 * v)) * r * mm)
            if speed:
                steps, big = top // 10, 2
                names = {i: str(i * 10) for i in range(0, steps + 1, 2 if top <= 220 else 4)}
            else:
                steps, big = rpm * 4, 4
                names = {i: str(i // 4) for i in range(0, steps + 1, 4)}
                a0, a1 = 135 + 270 * zone / rpm, 135 + 270
                c.ring(x, y, 48.4 * mm, a0, a1, red, 4.4 * mm, 255)
            for i in range(steps + 1):
                v = i / steps
                large = i % big == 0
                named = i in names
                hot = not speed and i / 4 >= zone
                c.line([at(v, 48.0), at(v, 41.0 if large else 44.4)], red if hot else ink, (1.15 if large else 0.62) * thin * mm, 255)
                if named:
                    c.text(*at(v, 33.0), names[i], (7.2 if speed else 9.6) * mm, red if hot else ink, 255, font)
            c.text(x, y - 15 * mm, "km/h" if speed else "x 1000", 4.4 * mm, accent, 200, "large")
            if not speed:
                c.text(x, y + 22 * mm, "tr/min", 4.0 * mm, accent, 200, "large")
            else:
                c.draw("rounded_rectangle", [(x - 17 * mm, y + 18 * mm), (x + 17 * mm, y + 26 * mm)], (6, 6, 6), 0, radius=1.0 * mm)
                km = "%06d" % random.randint(*km)
                for i, ch in enumerate(km):
                    c.text(x + (i - 2.5) * 5.4 * mm, y + 22 * mm, ch, 5.6 * mm, (232, 232, 226) if i < 5 else (230, 90, 60), 120)
                c.draw("rounded_rectangle", [(x - 10 * mm, y + 30 * mm), (x + 10 * mm, y + 36 * mm)], (6, 6, 6), 0, radius=0.8 * mm)
                c.text(x, y + 33 * mm, "0 4 6 2", 4.4 * mm, (225, 225, 220), 90)
        # témoins au milieu, jauges sur les côtés
        red_, green, blue, amber = (255, 60, 40), (60, 230, 90), (70, 130, 255), (255, 170, 40)
        for i, (kind, tone) in enumerate((("<", green), (">", green), ("phare", blue), ("phare", green), ("huile", red_), ("batterie", red_), ("!", red_), ("P", red_), ("A", amber), ("E", amber))):
            lamp(c, (167.5 + (i % 2 * 2 - 1) * 8.2) * mm, (16 + i // 2 * 17.0) * mm, 5.2 * mm, kind, tone)
        for x, a, b, title in ((20.0, "E", "F", "essence"), (315.0, "C", "H", "eau")):
            x, y = x * mm, 74.0 * mm
            c.ring(x, y, 20 * mm, 220, 320, ink, 0.8 * mm, 230)
            c.ring(x, y, 20 * mm, *((220, 234) if a == "E" else (305, 320)), red, 2.2 * mm, 255)
            for i in range(5):
                t = math.radians(220 + 25 * i)
                c.line([(x + math.cos(t) * 20 * mm, y + math.sin(t) * 20 * mm), (x + math.cos(t) * 16.4 * mm, y + math.sin(t) * 16.4 * mm)], ink, 0.9 * mm, 230)
            c.text(x - 13.5 * mm, y - 3.0 * mm, a, 5.4 * mm, ink, 230)
            c.text(x + 13.5 * mm, y - 3.0 * mm, b, 5.4 * mm, ink, 230)
            c.text(x, y + 9 * mm, title, 3.8 * mm, accent, 170)


LOOKS = {
    "france": ((19, 20, 22), (13, 14, 15), (228, 229, 222), (170, 172, 168), (214, 44, 30), "large", {}),
    "sport": ((10, 10, 10), (8, 8, 9), (244, 206, 60), (210, 210, 205), (226, 40, 26), "course", {"thin": 1.1}),
    "vdo": ((12, 12, 12), (7, 7, 7), (240, 240, 238), (190, 190, 188), (226, 40, 26), "large", {"thin": 0.8}),
    "veglia": ((17, 15, 13), (11, 10, 9), (240, 150, 44), (200, 140, 70), (226, 40, 26), "large", {"thin": 0.9}),
    "denso": ((15, 16, 20), (11, 12, 17), (214, 226, 238), (110, 180, 250), (236, 44, 34), "course", {"thin": 0.9}),
    "prestige": ((26, 20, 15), (226, 219, 200), (34, 30, 27), (96, 72, 48), (186, 30, 22), "large", {"thin": 0.8, "light": 46}),
}
CARS = {"citadine": "france", "berline": "france", "coupe": "sport", "sechs": "vdo", "rallye": "sport", "fourgon": "france", "griffe": "veglia", "kompakt": "vdo",
        "kaze": "denso", "tsubame": "denso", "levant": "denso", "zenith": "prestige", "moineau": "france", "tempesta": "veglia"}
RECENT = ("pivert", "raiju", "levant2")          # même combiné pour les trois, dessiné en dernier : les autres cases ne bougent pas


def top_speed(car):
    """Dernier chiffre du compteur, tel que le jeu fait tourner l'aiguille."""
    data = open(os.path.join(sys.argv[1], "scripts", "game_data.gd"), encoding="utf-8").read()
    found = re.search(r'"dial_speed": ([0-9.]+)', data[data.index('"%s": {' % car):])
    return int(float(found.group(1)))


wanted = {car: (look, top_speed(car)) for car, look in CARS.items()}
for look, top in sorted(set(wanted.values())):
    *colors, own = LOOKS[look]
    cluster(look, *colors, top=top, **own)


def radio(name, lcd, ink, sort):
    with Case("radio_" + name, 564, 168, (19, 19, 20)) as c:
        c.draw("rounded_rectangle", [(3, 3), (561, 165)], (24, 24, 25), 0, radius=6)
        grey = (150, 150, 146)
        if sort == "echelle":
            c.draw("rounded_rectangle", [(110, 18), (454, 74)], (10, 12, 11), 0, radius=4)
            for i, f in enumerate(("88", "92", "96", "100", "104", "108")):
                x = 138 + i * 58
                c.text(x, 34, f, 17, lcd, 235)
                c.line([(x, 46), (x, 56)], lcd, 2, 235)
                if i < 5:
                    for j in range(1, 4):
                        c.line([(x + j * 14.5, 50), (x + j * 14.5, 56)], lcd, 1.2, 200)
            c.line([(296, 22), (296, 70)], (240, 60, 40), 3, 255)
            c.text(438, 64, "MHz", 9, grey, 120)
        else:
            c.draw("rounded_rectangle", [(168, 14), (396, 72)], dim(lcd, 0.13), 40, radius=4)
            c.text(272, 44, "104.6", 36, lcd, 255, "large")
            c.text(352, 30, "FM 2", 13, lcd, 255)
            c.text(352, 54, "stéréo", 12, lcd, 220)
            c.text(190, 58, "3", 16, lcd, 255)
        # fente de la cassette
        c.draw("rounded_rectangle", [(128, 86), (436, 118)], (5, 5, 5), 0, radius=4)
        c.line([(136, 90), (428, 90)], (52, 52, 54), 2)
        c.text(282, 104, "SONARIS", 11, (74, 74, 74), 0)
        for i in range(6):
            x = 132 + i * 51
            c.draw("rounded_rectangle", [(x, 126), (x + 45, 150)], (40, 40, 42), 0, radius=3)
            c.text(x + 22, 138, str(i + 1), 13, ink, 220)
        for x, t in ((62, "vol."), (502, "stations")):
            c.text(x, 156, t, 11, grey, 130)
        if sort == "boutons":
            for x in (30, 82, 462, 514):
                for y, t in ((24, "◄"), (54, "►")):
                    c.draw("rounded_rectangle", [(x - 20, y - 11), (x + 20, y + 11)], (42, 42, 44), 0, radius=3)
            for x, t in ((30, "AM"), (82, "FM"), (462, "TA"), (514, "MO")):
                c.text(x, 24, t, 12, ink, 220)
            for x, t in ((30, "BAS"), (82, "AIG"), (462, "MEM"), (514, "K7")):
                c.text(x, 54, t, 11, ink, 220)


radio("a", (96, 240, 150), (214, 214, 208), "cassette")
radio("b", (255, 150, 50), (230, 170, 90), "boutons")
radio("c", (226, 220, 190), (210, 210, 204), "echelle")

WHITE = (222, 222, 216)
for name in ("clim_temp", "clim_vent", "clim_dir"):
    with Case(name, 140, 140, (17, 17, 18)) as c:
        if name == "clim_temp":
            for i in range(20):
                t = i / 19
                c.ring(70, 70, 60, 150 + i * 12, 163 + i * 12, (int(50 + 190 * t), int(96 - 50 * t), int(225 - 190 * t)), 7, 255)
        elif name == "clim_vent":
            for i in range(5):
                a = math.radians(150 + i * 60)
                c.text(70 + math.cos(a) * 58, 70 + math.sin(a) * 58, str(i), 17, WHITE, 255)
        else:
            for i in range(5):
                a = math.radians(150 + i * 60)
                x, y = 70 + math.cos(a) * 57, 70 + math.sin(a) * 57
                c.disc(x, y - 6, 3.2, WHITE, 255)
                c.line([(x, y - 2), (x, y + 6), (x + 6, y + 6)], WHITE, 2.4, 255)
                c.line([(x - 10, y + (i - 2) * 2), (x - 3, y + (i - 2) * 2)], WHITE, 2, 255)
with Case("clim_curseurs", 560, 140, (17, 17, 18)) as c:
    for i, y in enumerate((30, 70, 110)):
        c.draw("rounded_rectangle", [(86, y - 4), (474, y + 4)], (4, 4, 4), 0, radius=3)
        for j in range(9):
            c.line([(96 + j * 46, y + 9), (96 + j * 46, y + 14)], WHITE, 2, 230)
    for i in range(16):
        t = i / 15
        c.line([(96 + i * 24, 18), (120 + i * 24, 18)], (int(50 + 190 * t), int(96 - 50 * t), int(225 - 190 * t)), 5, 255)
    for y, a, b in ((30, "froid", "chaud"), (70, "0", "4"), (110, "pieds", "vitre")):
        c.text(42, y, a, 15, WHITE, 230)
        c.text(518, y, b, 15, WHITE, 230)
for name in ("degivre", "brouillard", "warning", "feux", "recyclage", "verrou"):
    with Case("t_" + name, 100, 56, (21, 21, 22)) as c:
        if name == "warning":
            for r, w in ((23, 4), (12, 3)):
                p = [(50 + r * math.cos(math.radians(a)), 32 + r * math.sin(math.radians(a))) for a in (-90, 30, 150, -90, 30)]
                c.line(p, (240, 50, 36), w, 255)
        elif name == "degivre":
            c.draw("polygon", [(28, 42), (34, 14), (66, 14), (72, 42), (28, 42)], (21, 21, 22), 0, outline=WHITE)
            c.line([(28, 42), (34, 14), (66, 14), (72, 42), (28, 42)], WHITE, 3, 255)
            for x in (40, 50, 60):
                c.line([(x, 48), (x - 3, 38), (x + 3, 30), (x, 20)], WHITE, 2.6, 255)
        elif name in ("brouillard", "feux"):
            c.draw("pieslice", [(42, 14), (76, 44)], WHITE, 255, start=-90, end=90)
            for i in range(3):
                c.line([(24, 18 + i * 11), (50, (18 if name == "feux" else 22) + i * 11)], WHITE, 3, 255)
            if name == "brouillard":
                c.line([(36, 12), (33, 24), (39, 34), (36, 48)], WHITE, 2.4, 255)
        elif name == "recyclage":
            c.ring(50, 28, 15, 30, 330, WHITE, 3.4, 255)
            c.draw("polygon", [(60, 12), (70, 22), (56, 24)], WHITE, 255)
        else:
            c.draw("rounded_rectangle", [(36, 26), (64, 46)], WHITE, 255, radius=3)
            c.ring(50, 24, 10, 180, 360, WHITE, 4, 255)
with Case("grille", 128, 128, (13, 13, 13)) as c:
    for x in (34, 64, 94):
        c.line([(x, 38), (x, 90)], WHITE, 4, 0)
    c.line([(34, 64), (94, 64)], WHITE, 4, 0)
    for x, a, b in ((34, "1", "2"), (64, "3", "4"), (94, "5", "R")):
        c.text(x, 22, a, 24, WHITE, 0)
        c.text(x, 106, b, 24, WHITE if b != "R" else (226, 60, 44), 0)
for name, words in (("commodo_g", "◄ ►   phares"), ("commodo_d", "0  ·  I  ·  II")):
    with Case(name, 180, 44, (20, 20, 21)) as c:
        if name.endswith("g"):
            c.draw("polygon", [(20, 22), (34, 12), (34, 32)], (70, 200, 100), 160)
            c.draw("polygon", [(66, 22), (52, 12), (52, 32)], (70, 200, 100), 160)
            c.draw("pieslice", [(104, 10), (130, 34)], WHITE, 160, start=-90, end=90)
            for i in range(3):
                c.line([(90, 14 + i * 8), (112, 14 + i * 8)], WHITE, 2, 160)
        else:
            c.ring(40, 40, 24, 205, 335, WHITE, 3, 160)
            c.line([(40, 40), (52, 20)], WHITE, 3, 160)
            for i, t in enumerate(("0", "I", "II")):
                c.text(90 + i * 32, 22, t, 18, WHITE, 160)
with Case("hp", 256, 256, (24, 24, 25)) as c:
    for i in range(-18, 19):
        for j in range(-18, 19):
            x, y = 128 + (i + (j % 2) * 0.5) * 6.8, 128 + j * 6.0
            if math.hypot(x - 128, y - 128) < 112:
                c.disc(x, y, 2.0, (4, 4, 4))
with Case("horloge", 150, 150, (12, 12, 12)) as c:
    for i in range(12):
        a = math.radians(i * 30)
        c.line([(75 + math.sin(a) * 66, 75 - math.cos(a) * 66), (75 + math.sin(a) * (52 if i % 3 == 0 else 58), 75 - math.cos(a) * (52 if i % 3 == 0 else 58))], WHITE, 4 if i % 3 == 0 else 2.4, 255)
    c.line([(75, 75), (75 - 26, 75 - 22)], WHITE, 5, 255)
    c.line([(75, 75), (75 + 30, 75 - 42)], WHITE, 3.4, 255)
    c.disc(75, 75, 5, (220, 80, 40), 200)
with Case("klaxon", 64, 64, (15, 15, 16)) as c:
    c.draw("polygon", [(12, 26), (26, 26), (48, 12), (48, 52), (26, 38), (12, 38)], (120, 120, 118))
with Case("allume", 64, 64, (15, 15, 15)) as c:
    c.draw("rectangle", [(10, 34), (46, 42)], WHITE, 200)
    c.line([(52, 42), (52, 30), (46, 24), (50, 14)], WHITE, 3, 200)
for name, title, tone in (("cassette_a", "été 92", (214, 208, 190)), ("cassette_b", "route !", (200, 90, 60))):
    with Case(name, 200, 126, (28, 28, 30)) as c:
        c.draw("rounded_rectangle", [(12, 10), (188, 92)], tone, 0, radius=5)
        c.text(100, 28, title, 26, (30, 40, 90), 0, "marqueur")
        c.draw("rounded_rectangle", [(52, 48), (148, 78)], (18, 18, 18), 0, radius=8)
        for x in (70, 130):
            c.disc(x, 63, 11, (226, 226, 222))
            c.disc(x, 63, 6, (20, 20, 20))

cluster("recent", (7, 8, 10), (4, 5, 7), (236, 242, 248), (96, 196, 255), (240, 44, 40), "large", top=260, zone=6.75, thin=0.8, km=(9, 60))
# écran tactile : la carte à gauche, la musique à droite
with Case("ecran", 460, 204, (8, 10, 14)) as c:
    c.draw("rounded_rectangle", [(8, 30), (268, 196)], (22, 32, 40), 190, radius=8)
    random.seed(4)
    for x0, y0, x1, y1, w in ((8, 150, 268, 118, 9), (70, 30, 96, 196, 6), (196, 30, 170, 196, 6), (8, 74, 268, 58, 4), (122, 66, 140, 134, 3), (226, 60, 268, 172, 4)):
        c.line([(x0, y0), (x1, y1)], (74, 88, 100), w, 200)
    c.line([(88, 194), (80, 142), (180, 130), (194, 40)], (60, 160, 255), 6, 255)
    c.draw("polygon", [(80, 132), (89, 152), (80, 147), (71, 152)], (255, 255, 255), 255)
    c.text(38, 16, "12:40", 17, (236, 240, 244), 255)
    c.text(430, 16, "19°", 17, (236, 240, 244), 255)
    c.draw("rounded_rectangle", [(276, 30), (452, 130)], (24, 26, 34), 170, radius=8)
    c.draw("rounded_rectangle", [(286, 40), (340, 94)], (190, 84, 56), 230, radius=5)
    c.disc(313, 67, 17, (30, 22, 24), 120)
    c.disc(313, 67, 5, (230, 220, 200), 230)
    c.text(396, 54, "104.6", 22, (240, 244, 248), 255)
    c.text(396, 78, "Radio Vallon", 11, (150, 170, 190), 220)
    c.line([(288, 106), (440, 106)], (70, 78, 90), 3, 180)
    c.line([(288, 106), (372, 106)], (60, 160, 255), 3, 255)
    for i, color in enumerate(((52, 120, 220), (60, 160, 90), (200, 120, 50), (120, 90, 200))):
        x = 276 + i * 45
        c.draw("rounded_rectangle", [(x, 140), (x + 40, 196)], color, 200, radius=9)
        c.draw([ "ellipse", "rectangle", "polygon", "ellipse"][i], [[(x + 12, 160), (x + 28, 176)], [(x + 12, 160), (x + 28, 176)], [(x + 20, 158), (x + 30, 177), (x + 10, 177)],
                                                                    [(x + 14, 158), (x + 26, 178)]][i], (244, 246, 248), 240)
with Case("grille6", 128, 128, (13, 13, 13)) as c:
    for x in (26, 52, 78, 104):
        c.line([(x, 38), (x, 90 if x < 100 else 64)], WHITE, 4, 0)
    c.line([(26, 64), (104, 64)], WHITE, 4, 0)
    for x, a, b in ((26, "1", "2"), (52, "3", "4"), (78, "5", "6"), (104, "R", "")):
        c.text(x, 22, a, 22, WHITE if a != "R" else (226, 60, 44), 0)
        c.text(x, 106, b, 22, WHITE, 0)
with Case("usb", 64, 64, (15, 15, 15)) as c:
    c.line([(12, 32), (50, 32)], WHITE, 3, 200)
    c.draw("polygon", [(48, 26), (58, 32), (48, 38)], WHITE, 200)
    c.disc(12, 32, 5, WHITE, 200)
    c.line([(22, 32), (30, 20), (38, 20)], WHITE, 3, 200)
    c.line([(28, 32), (36, 44), (44, 44)], WHITE, 3, 200)

if __name__ == "__main__":
    out = os.path.join(sys.argv[1], "assets", "cars", "cabine")
    os.makedirs(out, exist_ok=True)
    sheet.save(os.path.join(out, "cadrans.png"), optimize=True)
    cells["@voitures"] = {car: "combine_%s_%d" % pair for car, pair in wanted.items()} | {car: "combine_recent_260" for car in RECENT}
    json.dump(cells, open(os.path.join(HERE, "cadrans.json"), "w"), indent=0, sort_keys=True)
    print(len(cells), "cases, bas de la planche :", cursor[1] + cursor[2])
