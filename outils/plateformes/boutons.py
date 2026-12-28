"""Fabrique les deux polices de dessins du jeu (tout est tracé ici, aucune ressource extérieure) :
     projet/assets/polices/boutons.ttf    boutons de manettes, en couleurs (Xbox, PlayStation, Nintendo, Steam Deck)
     projet/assets/polices/symboles.ttf   pictogrammes de l'écran tactile, et flèches ou étoiles absentes de certaines machines
   python3 outils/plateformes/boutons.py            (demande fontTools : pip install fonttools)
   Les numéros des dessins sont repris dans projet/scripts/platform/dessins.gd, écrit par ce même programme."""
import math, os, sys
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.join(HERE, "..", "..", "projet")
EM = 1000
MID = 357                                   # milieu des capitales d'Open Sans : les dessins s'alignent dessus


class Draw:
    """Trace des formes pleines ; toutes tournent dans le même sens, leurs recouvrements se soudent."""
    def __init__(self):
        self.pen = TTGlyphPen(None)

    def poly(self, pts, hole=False):
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
        if (area > 0) != hole:
            pts = pts[::-1]
        self.pen.moveTo(pts[0])
        for p in pts[1:]:
            self.pen.lineTo(p)
        self.pen.closePath()

    def disc(self, x, y, r, hole=False):
        k = r / math.cos(math.pi / 8)
        s = 1 if hole else -1
        on = [(x + r * math.cos(s * a * math.pi / 4), y + r * math.sin(s * a * math.pi / 4)) for a in range(8)]
        off = [(x + k * math.cos(s * (a + 0.5) * math.pi / 4), y + k * math.sin(s * (a + 0.5) * math.pi / 4)) for a in range(8)]
        self.pen.moveTo(on[0])
        for i in range(8):
            self.pen.qCurveTo(off[i], on[(i + 1) % 8])
        self.pen.closePath()

    def ring(self, x, y, r, w):
        self.disc(x, y, r + w / 2)
        self.disc(x, y, r - w / 2, True)

    def line(self, pts, w, closed=False):
        n = len(pts)
        for i in range(n if closed else n - 1):
            a, b = pts[i], pts[(i + 1) % n]
            l = math.hypot(b[0] - a[0], b[1] - a[1])
            if l < 1e-6:
                continue
            nx, ny = -(b[1] - a[1]) / l * w / 2, (b[0] - a[0]) / l * w / 2
            self.poly([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)])
        for p in pts:
            self.disc(p[0], p[1], w / 2)

    def box(self, x0, y0, x1, y1, r, hole=False):
        pts = []
        for cx, cy, a0 in [(x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)]:
            for k in range(7):
                a = math.radians(a0 + 15 * k)
                pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        self.poly(pts, hole)

    def frame(self, x0, y0, x1, y1, r, w):
        self.box(x0, y0, x1, y1, r)
        self.box(x0 + w, y0 + w, x1 - w, y1 - w, max(1, r - w), True)


def arc(x, y, r, a0, a1, n=14, ry=None):
    ry = r if ry is None else ry
    return [(x + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), y + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


# Lettres en bâtons, dans une boîte de 0 à 1 (largeur, hauteur) : [traits…]
LETTERS = {
    "A": [[(0, 0), (.5, 1), (1, 0)], [(.2, .36), (.8, .36)]],
    "B": [[(0, 0), (0, 1), (.55, 1)] + arc(.55, .76, .32, 90, -90, 10, .24) + [(0, .52)], [(.55, .52)] + arc(.58, .26, .37, 90, -90, 10, .26) + [(0, 0)]],
    "X": [[(0, 0), (1, 1)], [(0, 1), (1, 0)]],
    "Y": [[(0, 1), (.5, .48), (1, 1)], [(.5, .48), (.5, 0)]],
    "L": [[(0, 1), (0, 0), (.85, 0)]],
    "R": [[(0, 0), (0, 1), (.5, 1)] + arc(.5, .74, .40, 90, -90, 10, .26) + [(0, .48)], [(.45, .48), (.95, 0)]],
    "Z": [[(0, 1), (1, 1), (0, 0), (1, 0)]],
    "T": [[(0, 1), (1, 1)], [(.5, 1), (.5, 0)]],
    "P": [[(0, 0), (0, 1), (.5, 1)] + arc(.5, .72, .45, 90, -90, 10, .28) + [(0, .44)]],
    "1": [[(.15, .78), (.55, 1), (.55, 0)]],
    "2": [arc(.5, .70, .46, 160, -30, 12, .30) + [(.02, 0), (1, 0)]],
    "3": [arc(.45, .75, .42, 150, -90, 12, .25), arc(.45, .26, .48, 90, -150, 12, .26)],
    "+": [[(.5, .12), (.5, .88)], [(.05, .5), (.95, .5)]],
    "-": [[(.05, .5), (.95, .5)]],
}
WIDE = {"1": .62, "L": .80, "T": .92, "+": 1.05, "-": 1.05}


def text(d, words, cx, cy, h, w, gap=None):
    """Mot en bâtons, centré ; h : hauteur des lettres, w : épaisseur du trait."""
    gap = w * 1.75 if gap is None else gap
    wide = [h * 0.66 * WIDE.get(c, 1.0) for c in words]
    x = cx - (sum(wide) + gap * (len(words) - 1)) / 2
    for c, l in zip(words, wide):
        for stroke in LETTERS[c]:
            d.line([(x + p[0] * l, cy - h / 2 + p[1] * h) for p in stroke], w)
        x += l + gap


glyphs, advance, cmap, layers = {}, {}, {}, {}
order = [".notdef", "space"]
PALETTE = ["#14171CFF", "#FFFFFFFF", "#58AE46FF", "#DE4638FF", "#3580D2FF", "#E7A91FFF", "#2F343DFF", "#46C2A5FF", "#EF6A60FF", "#7FA8EAFF",
           "#DE93C6FF", "#E9EAECFF", "#8E96A3FF"]
INK, WHITE, GREEN, RED, BLUE, YELLOW, DARK, TEAL, CORAL, SKY, PINK, PALE, GREY = range(13)
R = 560                                      # rayon d'un bouton rond : un peu plus haut que la ligne de texte


def layer(name, action):
    d = Draw(); action(d)
    glyphs[name] = d.pen.glyph(); order.append(name)
    return name


def add(name, code, parts, width):
    """Un dessin en couleurs : parts = [(couleur, tracé)…], du fond vers le dessus."""
    names = [(layer("%s.%d" % (name, i), act), color) for i, (color, act) in enumerate(parts)]
    layers[name] = names
    d = Draw(); parts[0][1](d)
    glyphs[name] = d.pen.glyph(); order.append(name)
    for n in [name] + [x for x, _ in names]:
        advance[n] = width
    cmap[code] = name


W = 2 * R + 60
CX = W / 2


def round_button(name, code, letters, disc, ink, h=600, w=104, edge=None):
    parts = [(edge if edge is not None else INK, lambda d: d.disc(CX, MID, R)), (disc, lambda d: d.disc(CX, MID, R - 52)),
             (ink, (lambda d: text(d, letters, CX, MID, h, w)) if isinstance(letters, str) else letters)]
    add(name, code, parts, W)


def shoulder(name, code, letters, left, trigger, disc=DARK, ink=WHITE, edge=GREY):
    """Gâchette (haute, bombée) ou bouton de tranche (plat)."""
    wide = 1460
    y0, y1 = (MID - 500, MID + 560) if trigger else (MID - 400, MID + 440)

    def shape(d, m):
        a, b = (330, 120) if left else (120, 330)
        pts = [(30 + m, y0 + m)] + [(30 + m + a - a * math.cos(t * math.pi / 16), y1 - m - a * 0.9 + a * 0.9 * math.sin(t * math.pi / 16)) for t in range(9)]
        pts += [(wide - 30 - m - b + b * math.sin(t * math.pi / 16), y1 - m - b * 0.9 + b * 0.9 * math.cos(t * math.pi / 16)) for t in range(9)] + [(wide - 30 - m, y0 + m)]
        d.poly(pts)
    add(name, code, [(edge, lambda d: shape(d, 0)), (disc, lambda d: shape(d, 50)),
                     (ink, lambda d: text(d, letters, wide / 2, MID + 6, 560, 104))], wide)


def cross(name, code, side, disc=DARK, lit=WHITE, edge=GREY):
    """Croix directionnelle, la branche concernée allumée."""
    def plus(d, m):
        a, b = 200 - m, 540 - m
        d.box(CX - a, MID - b, CX + a, MID + b, 70); d.box(CX - b, MID - a, CX + b, MID + a, 70)

    def arm(d):
        for s in ([side] if side else ["up", "down", "left", "right"]):
            x, y = {"up": (0, 1), "down": (0, -1), "left": (-1, 0), "right": (1, 0)}[s]
            tip, base, half = 455, 215, 128
            d.poly([(CX + x * tip, MID + y * tip), (CX + x * base - y * half, MID + y * base + x * half), (CX + x * base + y * half, MID + y * base - x * half)])
    add(name, code, [(edge, lambda d: plus(d, 0)), (disc, lambda d: plus(d, 46)), (lit, arm)], W)


def stick(name, code, letters, press, disc=DARK, ink=WHITE, edge=GREY):
    """Manche : vu de dessus ; « press » : on l'enfonce."""
    def inside(d):
        text(d, letters, CX, MID + (70 if press else 0), 420 if press else 500, 96)
        if press:
            d.poly([(CX, MID - 390), (CX - 150, MID - 235), (CX + 150, MID - 235)])
    add(name, code, [(edge, lambda d: d.disc(CX, MID, R)), (INK, lambda d: d.disc(CX, MID, R - 46)), (disc, lambda d: d.disc(CX, MID, R - 100)), (ink, inside)], W)


def small(name, code, icon, disc=DARK, ink=WHITE, edge=GREY):
    add(name, code, [(edge, lambda d: d.disc(CX, MID, R - 40)), (disc, lambda d: d.disc(CX, MID, R - 86)), (ink, icon)], W)


def menu_icon(d):
    for k in (-1, 0, 1):
        d.line([(CX - 215, MID + k * 150), (CX + 215, MID + k * 150)], 78)


def view_icon(d):
    d.frame(CX - 260, MID - 60, CX + 90, MID + 230, 40, 70)
    d.box(CX - 90, MID - 230, CX + 260, MID + 60, 40)


def share_icon(d):
    for a in (55, 90, 125):
        x, y = math.cos(math.radians(a)), math.sin(math.radians(a))
        d.line([(CX + x * 170, MID - 170 + y * 170), (CX + x * 360, MID - 170 + y * 360)], 78)


# Ordre commun des boutons (numéros de Godot) : bas, droite, gauche, haut, puis le reste.
KEYS = ["a", "b", "x", "y", "back", "guide", "start", "l3", "r3", "l1", "r1", "up", "down", "left", "right", "l2", "r2", "dpad", "lstick", "rstick"]
BASE = {"xbox": 0xE000, "playstation": 0xE020, "nintendo": 0xE040, "deck": 0xE060}
code = lambda brand, key: BASE[brand] + KEYS.index(key)

for brand in BASE:
    pale = brand == "nintendo"
    disc, ink, edge = (PALE, INK, INK) if pale else (DARK, WHITE, GREY)
    n = lambda key: "%s_%s" % (brand, key)
    if brand == "xbox":
        for key, letter, color in [("a", "A", GREEN), ("b", "B", RED), ("x", "X", BLUE), ("y", "Y", YELLOW)]:
            round_button(n(key), code(brand, key), letter, color, WHITE)
    elif brand == "nintendo":               # mêmes places, autres lettres : A est à droite, B en bas
        for key, letter in [("a", "B"), ("b", "A"), ("x", "Y"), ("y", "X")]:
            round_button(n(key), code(brand, key), letter, PALE, INK)
    elif brand == "deck":
        for key in "abxy":
            round_button(n(key), code(brand, key), key.upper(), DARK, WHITE, edge=GREY)
    else:
        s = 250
        round_button(n("a"), code(brand, "a"), lambda d: (d.line([(CX - s, MID - s), (CX + s, MID + s)], 92), d.line([(CX - s, MID + s), (CX + s, MID - s)], 92)), DARK, SKY, edge=GREY)
        round_button(n("b"), code(brand, "b"), lambda d: d.ring(CX, MID, 262, 92), DARK, CORAL, edge=GREY)
        round_button(n("x"), code(brand, "x"), lambda d: d.line([(CX - s, MID - s), (CX - s, MID + s), (CX + s, MID + s), (CX + s, MID - s)], 92, True), DARK, PINK, edge=GREY)
        round_button(n("y"), code(brand, "y"), lambda d: d.line([(CX, MID + 300), (CX - 285, MID - 190), (CX + 285, MID - 190)], 92, True), DARK, TEAL, edge=GREY)
    names = {"xbox": ("LB", "RB", "LT", "RT"), "nintendo": ("L", "R", "ZL", "ZR")}.get(brand, ("L1", "R1", "L2", "R2"))
    shoulder(n("l1"), code(brand, "l1"), names[0], True, False, disc, ink, edge)
    shoulder(n("r1"), code(brand, "r1"), names[1], False, False, disc, ink, edge)
    shoulder(n("l2"), code(brand, "l2"), names[2], True, True, disc, ink, edge)
    shoulder(n("r2"), code(brand, "r2"), names[3], False, True, disc, ink, edge)
    for side in ("up", "down", "left", "right"):
        cross(n(side), code(brand, side), side, disc, RED if pale else WHITE, edge)
    cross(n("dpad"), code(brand, "dpad"), "", disc, ink, edge)
    stick(n("lstick"), code(brand, "lstick"), "L", False, disc, ink, edge)
    stick(n("rstick"), code(brand, "rstick"), "R", False, disc, ink, edge)
    stick(n("l3"), code(brand, "l3"), "L", True, disc, ink, edge)
    stick(n("r3"), code(brand, "r3"), "R", True, disc, ink, edge)
    if brand == "nintendo":
        small(n("back"), code(brand, "back"), lambda d: text(d, "-", CX, MID, 520, 110), disc, ink, edge)
        small(n("start"), code(brand, "start"), lambda d: text(d, "+", CX, MID, 620, 110), disc, ink, edge)
    else:
        small(n("back"), code(brand, "back"), share_icon if brand == "playstation" else view_icon, disc, ink, edge)
        small(n("start"), code(brand, "start"), menu_icon, disc, ink, edge)
    small(n("guide"), code(brand, "guide"), lambda d: (d.ring(CX, MID, 190, 80), d.disc(CX, MID, 70)), disc, ink, edge)


def write(path, family, glyph_set, names, advances, char_map, color=None):
    fb = FontBuilder(EM, isTTF=True)
    empty = Draw().pen.glyph()
    glyph_set = {".notdef": empty, "space": empty, **glyph_set}
    advances = {".notdef": 500, "space": 260, **advances}
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({32: "space", **char_map})
    fb.setupGlyf(glyph_set)
    glyf = fb.font["glyf"]
    fb.setupHorizontalMetrics({n: (advances[n], glyf[n].xMin if glyf[n].numberOfContours else 0) for n in names})
    fb.setupHorizontalHeader(ascent=1000, descent=-260)
    fb.setupNameTable({"familyName": family, "styleName": "Regular", "uniqueFontIdentifier": family + " 1", "fullName": family, "version": "Version 1.0",
                       "psName": family.replace(" ", ""), "copyright": "Dessins tracés pour Rouille et Gomme"})
    fb.setupOS2(sTypoAscender=1000, sTypoDescender=-260, usWinAscent=1000, usWinDescent=260)
    fb.setupPost()
    if color:
        fb.setupCOLR(color)
        fb.setupCPAL([[tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5, 7)) for c in PALETTE]])
    fb.save(path)
    print(os.path.relpath(path, GAME), os.path.getsize(path), "octets,", len(char_map), "dessins")


write(os.path.join(GAME, "assets/polices/boutons.ttf"), "Rouille Boutons", glyphs, order, advance, cmap, layers)

# --- Pictogrammes d'une seule couleur ------------------------------------------------------------
icons, icon_adv, icon_map, icon_order = {}, {}, {}, [".notdef", "space"]
NAMES = {}


def icon(name, code_, action, width=1180):
    d = Draw(); action(d)
    icons[name] = d.pen.glyph(); icon_adv[name] = width; icon_order.append(name)
    for c in (code_ if isinstance(code_, (list, tuple)) else [code_]):
        icon_map[c] = name
    if not isinstance(code_, (list, tuple)) and code_ >= 0xE000 and code_ < 0xF000:
        NAMES[name] = code_


C = 590                                        # centre d'un pictogramme
T = 88                                         # trait


def hand(d):                                   # agir : une main qui appuie
    d.line([(C - 90, MID - 60), (C - 90, MID + 330)], 130)
    for k, top in enumerate((130, 100, 50)):
        d.line([(C + 50 + k * 135, MID - 90), (C + 50 + k * 135, MID + top)], 122)
    d.box(C - 158, MID - 440, C + 382, MID + 10, 150)
    d.line([(C - 110, MID - 330), (C - 330, MID - 60)], 124)
    d.line(arc(C - 90, MID + 330, 210, 25, 155, 10), 62)


def door(d):                                   # monter, descendre : une portière
    d.line([(C - 330, MID - 430), (C - 330, MID + 60), (C - 40, MID + 420), (C + 350, MID + 420), (C + 350, MID - 430)], T, True)
    d.line([(C - 330, MID + 40), (C + 350, MID + 40)], T)
    d.line([(C + 90, MID - 90), (C + 240, MID - 90)], T)


def camera_icon(d):
    d.frame(C - 450, MID - 320, C + 450, MID + 250, 110, T)
    d.ring(C, MID - 40, 165, T)
    d.box(C - 170, MID + 210, C + 170, MID + 370, 60)


def horn(d):
    d.poly([(C - 430, MID - 110), (C - 430, MID + 110), (C - 210, MID + 110), (C + 90, MID + 330), (C + 90, MID - 330), (C - 210, MID - 110)])
    for r in (210, 370):
        d.line(arc(C + 130, MID, r, -42, 42, 10), T - 8)


def lamp(d):                                   # phares
    d.poly(arc(C + 40, MID, 330, -90, 90, 16, 330) + [(C - 20, MID + 330), (C - 20, MID - 330)])
    for k in range(4):
        y = MID + 270 - k * 180
        d.line([(C - 140, y), (C - 450, y - 60)], T - 10)


def note(d):
    d.disc(C - 200, MID - 300, 150); d.disc(C + 250, MID - 210, 150)
    d.line([(C - 90, MID - 290), (C - 90, MID + 330), (C + 360, MID + 420), (C + 360, MID - 200)], T)
    d.line([(C - 90, MID + 190), (C + 360, MID + 280)], T)


def map_icon(d):
    x = [C - 440, C - 147, C + 147, C + 440]
    d.line([(x[0], MID + 260), (x[1], MID + 360), (x[2], MID + 260), (x[3], MID + 360), (x[3], MID - 260), (x[2], MID - 360), (x[1], MID - 260), (x[0], MID - 360)], T, True)
    d.line([(x[1], MID + 360), (x[1], MID - 260)], T - 20); d.line([(x[2], MID + 260), (x[2], MID - 360)], T - 20)


def pause(d):
    d.box(C - 270, MID - 360, C - 80, MID + 360, 60); d.box(C + 80, MID - 360, C + 270, MID + 360, 60)


def jump(d):
    d.line([(C - 330, MID + 20), (C, MID + 360), (C + 330, MID + 20)], 130)
    d.line([(C, MID + 330), (C, MID - 170)], 130)
    d.line([(C - 330, MID - 380), (C + 330, MID - 380)], 110)


def run(d):
    d.disc(C + 150, MID + 380, 105)
    d.line([(C + 60, MID + 210), (C - 50, MID - 60), (C + 130, MID - 200), (C + 70, MID - 440)], 118)
    d.line([(C - 50, MID - 60), (C - 200, MID - 230), (C - 430, MID - 230)], 108)
    d.line([(C - 300, MID + 60), (C - 200, MID + 230), (C + 60, MID + 210), (C + 210, MID + 60), (C + 390, MID + 100)], 92)


def again(d):                                  # remettre sur la route
    d.line(arc(C, MID, 330, 60, 350, 22), 100)
    d.poly([(C + 30, MID + 420), (C + 330, MID + 440), (C + 210, MID + 150)])


def bubble(d):
    d.frame(C - 430, MID - 210, C + 430, MID + 380, 150, T)
    d.poly([(C - 260, MID - 150), (C + 10, MID - 170), (C - 300, MID - 430)])
    for k in (-1, 0, 1):
        d.disc(C + k * 200, MID + 85, 58)


def lever(d):                                  # boîte de vitesses
    for x in (-300, 0, 300):
        d.line([(C + x, MID - 270), (C + x, MID + 270)], T)
    d.line([(C - 300, MID), (C + 300, MID)], T)
    for x in (-300, 0, 300):
        for y in (-300, 300):
            d.disc(C + x, MID + y, 78)


def brake_p(d):
    d.ring(C, MID, 300, T); text(d, "P", C + 10, MID, 330, 82)
    d.line(arc(C, MID, 470, 140, 220, 10), T); d.line(arc(C, MID, 470, -40, 40, 10), T)


def wheel(d):
    d.ring(C, MID, 400, 104); d.disc(C, MID, 120)
    for a in (180, 0, 270):
        d.line([(C, MID), (C + 380 * math.cos(math.radians(a)), MID + 380 * math.sin(math.radians(a)))], 100)


def pedal(d, tall):
    d.frame(C - 190, MID - 430, C + 190, MID + tall, 90, T)
    for k in range(4 if tall > 300 else 3):
        d.line([(C - 80, MID - 270 + k * 190), (C + 80, MID - 270 + k * 190)], 70)


def tilt(d):
    a = math.radians(18)
    pts = [(-440, -240), (440, -240), (440, 240), (-440, 240)]
    d.line([(C + x * math.cos(a) - y * math.sin(a), MID + x * math.sin(a) + y * math.cos(a)) for x, y in pts], T, True)
    d.line(arc(C, MID, 90, 0, 359, 12), T - 20)


def people(d):
    for x, s in ((-220, 1), (220, 1)):
        d.disc(C + x, MID + 200, 140)
        d.poly(arc(C + x, MID - 330, 220, 180, 0, 14, 330))


def cup(d):                                    # succès
    d.poly([(C - 260, MID + 400), (C + 260, MID + 400), (C + 220, MID + 40), (C + 70, MID - 110), (C - 70, MID - 110), (C - 220, MID + 40)])
    for s in (-1, 1):
        d.line([(C + s * 250, MID + 320), (C + s * 410, MID + 320), (C + s * 370, MID + 120), (C + s * 200, MID + 40)], T - 12)
    d.line([(C, MID - 100), (C, MID - 300)], 110); d.line([(C - 210, MID - 370), (C + 210, MID - 370)], 110)


def extinguisher(d):
    d.box(C - 190, MID - 430, C + 190, MID + 160, 120)
    d.line([(C, MID + 160), (C, MID + 300), (C - 210, MID + 370)], T); d.line([(C, MID + 300), (C + 260, MID + 300), (C + 390, MID + 130)], T)


def blink(d, s):
    d.poly([(C + s * 420, MID), (C + s * 20, MID + 340), (C + s * 20, MID + 150), (C - s * 380, MID + 150), (C - s * 380, MID - 150), (C + s * 20, MID - 150), (C + s * 20, MID - 340)])


def star(d):
    d.poly([(C - 90 + r * math.cos(math.radians(a)), MID + 10 + r * math.sin(math.radians(a))) for i in range(10) for r, a in [((430, 180)[i % 2], 90 + 36 * i)]])


def heart(d):
    pts = [(16 * math.sin(t) ** 3, 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) for t in [math.tau * i / 40 for i in range(40)]]
    d.poly([(C - 90 + x * 24, MID + 40 + y * 24) for x, y in pts])


def phone(d):
    d.frame(C - 230, MID - 440, C + 230, MID + 440, 90, T); d.line([(C - 60, MID - 330), (C + 60, MID - 330)], 60)


def case(d):                                   # boulots : une mallette
    d.box(C - 420, MID - 320, C + 420, MID + 190, 80); d.line([(C - 170, MID + 190), (C - 170, MID + 330), (C + 170, MID + 330), (C + 170, MID + 190)], T)
    d.box(C - 420, MID - 60, C - 90, MID - 20, 20, True); d.box(C + 90, MID - 60, C + 420, MID - 20, 20, True)


def tag(d):                                    # annonces : une étiquette de prix
    d.poly([(C - 430, MID + 60), (C - 430, MID + 380), (C - 110, MID + 380), (C + 400, MID - 130), (C + 80, MID - 450)]); d.disc(C - 270, MID + 220, 75, True)


def coins(d):                                  # compte : deux piles de pièces
    for x, n in ((-220, 3), (220, 5)):
        for k in range(n):
            d.box(C + x - 180, MID - 380 + k * 150, C + x + 180, MID - 270 + k * 150, 54)


def weather(d):                                # météo : soleil derrière un nuage
    d.disc(C + 190, MID + 180, 150)
    for a in range(-30, 160, 45):
        x, y = math.cos(math.radians(a)), math.sin(math.radians(a))
        d.line([(C + 190 + x * 225, MID + 180 + y * 225), (C + 190 + x * 310, MID + 180 + y * 310)], 66)
    for x, y, r in ((-230, -150, 170), (-20, -40, 210), (210, -170, 150)):
        d.disc(C + x, MID + y, r)
    d.box(C - 400, MID - 320, C + 360, MID - 150, 80)


def taxi(d):
    d.poly([(C - 440, MID - 190), (C - 440, MID + 20), (C - 270, MID + 60), (C - 170, MID + 230), (C + 170, MID + 230), (C + 270, MID + 60), (C + 440, MID + 20), (C + 440, MID - 190)])
    d.box(C - 110, MID + 230, C + 110, MID + 340, 30)
    for x in (-240, 240):
        d.disc(C + x, MID - 200, 120)
    d.poly([(C - 160, MID + 70), (C - 110, MID + 160), (C - 30, MID + 160), (C - 30, MID + 70)], True)
    d.poly([(C + 160, MID + 70), (C + 110, MID + 160), (C + 30, MID + 160), (C + 30, MID + 70)], True)


def photo(d):                                  # appareil photo
    d.box(C - 430, MID - 310, C + 430, MID + 230, 90); d.box(C - 170, MID + 150, C + 170, MID + 340, 50)
    d.disc(C, MID - 40, 205, True); d.disc(C, MID - 40, 130)


ICONS = [("agir", hand), ("portiere", door), ("vue", camera_icon), ("klaxon", horn), ("phares", lamp), ("radio", note), ("carte", map_icon), ("pause", pause),
         ("sauter", jump), ("courir", run), ("replacer", again), ("message", bubble), ("boite", lever), ("frein_main", brake_p), ("volant", wheel),
         ("frein", lambda d: pedal(d, 200)), ("gaz", lambda d: pedal(d, 430)), ("incliner", tilt), ("amis", people), ("succes", cup), ("extincteur", extinguisher),
         ("cligno_gauche", lambda d: blink(d, -1)), ("cligno_droit", lambda d: blink(d, 1)),
         ("plus", lambda d: text(d, "+", C, MID, 860, 130)), ("moins", lambda d: text(d, "-", C, MID, 860, 130)),
         ("fermer", lambda d: (d.line([(C - 300, MID - 300), (C + 300, MID + 300)], 125), d.line([(C - 300, MID + 300), (C + 300, MID - 300)], 125))),
         ("valider", lambda d: d.line([(C - 370, MID - 20), (C - 110, MID - 290), (C + 390, MID + 310)], 135)),
         ("autres", lambda d: [d.disc(C + k * 300, MID, 105) for k in (-1, 0, 1)]),
         ("effacer", lambda d: (d.line([(C - 460, MID), (C - 180, MID + 290), (C + 440, MID + 290), (C + 440, MID - 290), (C - 180, MID - 290)], T, True),
                                d.line([(C - 20, MID - 120), (C + 220, MID + 120)], T), d.line([(C - 20, MID + 120), (C + 220, MID - 120)], T))),
         ("majuscule", lambda d: d.line([(C, MID + 390), (C - 380, MID + 10), (C - 170, MID + 10), (C - 170, MID - 340), (C + 170, MID - 340), (C + 170, MID + 10), (C + 380, MID + 10)], T, True)),
         ("telephone", phone), ("mallette", case), ("etiquette", tag), ("compte", coins), ("meteo", weather), ("taxi", taxi), ("photo", photo)]
for k, (name, action) in enumerate(ICONS):
    icon(name, 0xE100 + k, action)
# Signes d'écriture courants : toutes les machines ne les ont pas dans leur police.
L = 1000
tri = lambda pts: (lambda d: d.poly(pts))
icon("triangle_droit", [0x25B6, 0x25BA], tri([(170, MID - 330), (170, MID + 330), (800, MID)]), L)
icon("triangle_gauche", [0x25C0, 0x25C4], tri([(830, MID - 330), (830, MID + 330), (200, MID)]), L)
icon("triangle_haut", [0x25B2], tri([(140, MID - 290), (860, MID - 290), (500, MID + 340)]), L)
icon("triangle_bas", [0x25BC], tri([(140, MID + 290), (860, MID + 290), (500, MID - 340)]), L)
icon("fleche_gauche", [0x2190], lambda d: (d.line([(150, MID), (860, MID)], 92), d.line([(410, MID + 250), (150, MID), (410, MID - 250)], 92)), L)
icon("fleche_droite", [0x2192], lambda d: (d.line([(140, MID), (850, MID)], 92), d.line([(590, MID + 250), (850, MID), (590, MID - 250)], 92)), L)
icon("fleche_haut", [0x2191], lambda d: (d.line([(500, MID - 350), (500, MID + 350)], 92), d.line([(250, MID + 100), (500, MID + 350), (750, MID + 100)], 92)), L)
icon("fleche_bas", [0x2193], lambda d: (d.line([(500, MID + 350), (500, MID - 350)], 92), d.line([(250, MID - 100), (500, MID - 350), (750, MID - 100)], 92)), L)
icon("coche", [0x2713, 0x2714], lambda d: d.line([(170, MID - 20), (390, MID - 250), (830, MID + 280)], 110), L)
icon("croix", [0x2715, 0x2717], lambda d: (d.line([(220, MID - 270), (780, MID + 270)], 100), d.line([(220, MID + 270), (780, MID - 270)], 100)), L)
icon("etoile", [0x2605], star, L)
icon("coeur", [0x2665], heart, L)
icon("croche", [0x266A], lambda d: (d.disc(360, MID - 280, 150), d.line([(470, MID - 270), (470, MID + 370), (720, MID + 200), (740, MID + 20)], 86)), L)
icon("rond", [0x25CF], lambda d: d.disc(500, MID, 330), L)
write(os.path.join(GAME, "assets/polices/symboles.ttf"), "Rouille Symboles", icons, icon_order, icon_adv, icon_map)

with open(os.path.join(GAME, "scripts/platform/dessins.gd"), "w", encoding="utf-8") as f:
    f.write('class_name Dessins\nextends RefCounted\n## Numéros des dessins des polices « boutons » et « symboles ».\n'
            '## Ce fichier est écrit par outils/plateformes/boutons.py : ne pas le modifier à la main.\n\n'
            '## Premier dessin de chaque marque de manette ; les boutons suivent dans l\'ordre de KEYS.\n')
    f.write("const BRANDS := {%s}\n" % ", ".join('"%s": 0x%X' % kv for kv in BASE.items()))
    f.write("const KEYS := [%s]\n\n" % ", ".join('"%s"' % k for k in KEYS))
    f.write("## Pictogrammes de l'écran tactile.\nconst ICONS := {\n")
    for k, v in NAMES.items():
        f.write('\t"%s": 0x%X,\n' % (k, v))
    f.write("}\n\n\n## Un bouton de manette, sous forme de texte à glisser dans une phrase.\nstatic func button(brand: String, key: String) -> String:\n"
            "\treturn char(int(BRANDS[brand]) + KEYS.find(key))\n\n\nstatic func icon(name_: String) -> String:\n\treturn char(int(ICONS[name_])) if ICONS.has(name_) else \"\"\n")
