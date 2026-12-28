"""Habitacles « de près » : planche de bord, compteurs, commandes, volant, sièges et garnitures de porte.

Mêmes places que l'habitacle simple (habitacle.py) pour tout ce que touchent les mains et les pieds : volant,
levier, frein à main, pédales, plancher et assises. Chargés seulement au volant ou portière ouverte.
Usage : python3 cabines.py <dossier du projet> [--only a,b] [--quick]   (--quick : sans les ombres de contact)
"""
import argparse
import json
import math
import os
import time

import detail as D                       # importe bpy avant le reste
import numpy as np
from scipy.interpolate import RegularGridInterpolator
from mathutils import Matrix, Vector

import habitacle as H
from detail import Mec, RX, RY, RZ, rounded

HERE = os.path.dirname(os.path.abspath(__file__))
PRINTS = json.load(open(os.path.join(HERE, "cadrans.json")))
D.CELLS.update({k: v for k, v in PRINTS.items() if k != "@voitures"})
NOIR, ANTHRACITE = (0.012, 0.012, 0.013), (0.026, 0.026, 0.028)
GRIS, GRIS_BLEU = (0.070, 0.072, 0.076), (0.048, 0.054, 0.068)
BRUN, HAVANE, BEIGE = (0.050, 0.030, 0.019), (0.135, 0.072, 0.036), (0.270, 0.215, 0.150)
BORDEAUX, MARINE = (0.075, 0.014, 0.014), (0.016, 0.024, 0.052)
VERT, AMBRE, ROUGE, BLANC = (0.30, 1.0, 0.50), (1.0, 0.62, 0.16), (1.0, 0.26, 0.08), (0.62, 0.86, 1.0)
ALIAS = {"seat": "siege", "seat_fabric": "tissu", "rim_dark": "acier_noir", "black_plastic": "plastique_int", "carpet": "moquette",
         "headliner": "ciel", "rubber": "sangle", "tire_letters": "plastique_gris", "lamp_white": "ciel"}


def style(top, low, **own):
    """Tons, tissu (motif et ses deux fils), volant, autoradio, commandes et éclairage de nuit d'une voiture."""
    base = dict(top=top, low=low, garni=low, sol=(0.040, 0.039, 0.039), decor="plastique_gris", motif=0, a=(0.10, 0.11, 0.13), b=(0.24, 0.25, 0.27),
                volant="trois", radio="a", clim="ronds", manivelle=True, montre=False, lueur=VERT, badge="")
    return dict(base, **own)


STYLES = {
    "citadine": style(ANTHRACITE, GRIS, motif=3, a=(0.42, 0.06, 0.04), b=(0.05, 0.16, 0.42), volant="deux", radio="c", clim="curseurs", badge="5 vitesses"),
    "berline": style(ANTHRACITE, GRIS_BLEU, motif=0, a=(0.030, 0.040, 0.085), b=(0.20, 0.22, 0.27), volant="quatre", radio="a", badge="injection"),
    "coupe": style(NOIR, ANTHRACITE, motif=1, a=(0.34, 0.030, 0.025), b=(0.36, 0.36, 0.34), decor="alu_fin", volant="sport", radio="b", lueur=AMBRE, badge="turbo"),
    "sechs": style(NOIR, NOIR, motif=2, a=(0.012, 0.012, 0.013), b=(0.2, 0.2, 0.2), volant="trois", radio="b", manivelle=False, montre=True, lueur=ROUGE),
    "rallye": style(NOIR, ANTHRACITE, motif=5, a=(0.020, 0.040, 0.20), b=(0.4, 0.4, 0.4), decor="alu_fin", volant="sport", radio="a", lueur=AMBRE, badge="4 x 4"),
    "fourgon": style(GRIS, GRIS, motif=4, a=(0.085, 0.060, 0.040), b=(0.16, 0.12, 0.08), volant="deux", radio="c", clim="curseurs", badge="diesel"),
    "griffe": style(HAVANE, BEIGE, sol=(0.11, 0.075, 0.045), motif=6, decor="bois", volant="sport", radio="b", manivelle=False, montre=True, lueur=AMBRE),
    "kompakt": style(NOIR, ANTHRACITE, motif=1, a=(0.030, 0.034, 0.040), b=(0.42, 0.035, 0.028), volant="quatre", radio="a", lueur=ROUGE, badge="16 S"),
    "kaze": style(NOIR, NOIR, motif=3, a=(0.10, 0.14, 0.44), b=(0.38, 0.38, 0.42), volant="sport", radio="b", manivelle=False, lueur=BLANC),
    "tsubame": style(ANTHRACITE, GRIS, motif=0, a=(0.030, 0.030, 0.034), b=(0.36, 0.05, 0.04), volant="trois", radio="b", lueur=VERT),
    "levant": style(BRUN, BRUN, sol=(0.055, 0.036, 0.024), motif=4, a=(0.12, 0.066, 0.034), b=(0.26, 0.19, 0.12), volant="trois", radio="a", lueur=VERT),
    "zenith": style(BRUN, BEIGE, sol=(0.12, 0.085, 0.052), motif=6, decor="bois", volant="quatre", radio="b", manivelle=False, montre=True, lueur=VERT),
    "moineau": style(GRIS, GRIS, motif=0, a=(0.055, 0.075, 0.12), b=(0.22, 0.24, 0.28), volant="deux", radio="c", clim="curseurs"),
    "pivert": style(NOIR, ANTHRACITE, motif=0, a=(0.034, 0.036, 0.040), b=(0.30, 0.22, 0.04), volant="trois", radio="ecran", manivelle=False, lueur=BLANC),
    "raiju": style(NOIR, NOIR, motif=1, a=(0.018, 0.018, 0.020), b=(0.42, 0.030, 0.026), decor="alu_fin", volant="sport", radio="ecran", manivelle=False, lueur=BLANC),
    "levant2": style(NOIR, NOIR, motif=6, decor="alu_fin", volant="sport", radio="ecran", manivelle=False, lueur=BLANC),
    "tempesta": style(NOIR, BORDEAUX, motif=6, decor="alu_fin", volant="sport", radio="b", manivelle=False, lueur=AMBRE),
}


def place(at, rot):
    """Repère d'une façade : a vers la droite, b vers le haut, h vers le conducteur."""
    at = Vector(at)
    return lambda a, b, h: at + rot @ Vector((a, -h, b))


def rings(part, loops, put, mat, cap=False):
    """Nappe fermée passant par une suite de contours de même nombre de points : cadres, soufflets, capots."""
    n = len(loops[0][0])
    verts = [tuple(put(a, b, h)) for outline, h in loops for a, b in outline]
    faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(len(loops) - 1) for j in range(n)]
    if cap:
        faces.append([(len(loops) - 1) * n + j for j in range(n)])
    o = put(0, 0, 0)
    if (put(1, 0, 0) - o).cross(put(0, 1, 0) - o).dot(put(0, 0, 1) - o) < 0:
        faces = [f[::-1] for f in faces]
    part.add(verts, faces, mat)


def frame(part, put, w, h, border, mat, r=0.007, front=0.0055, back=-0.004, deep=-0.016):
    """Cadre creux aux arêtes adoucies."""
    k = min(0.0015, border * 0.3)
    rings(part, [(rounded(w, h, r), back), (rounded(w, h, r), front - k), (rounded(w - 2 * k, h - 2 * k, r - k), front),
                 (rounded(w - 2 * border + k, h - 2 * border + k, max(r - border, 0.002)), front),
                 (rounded(w - 2 * border, h - 2 * border, max(r - border, 0.002)), front - k),
                 (rounded(w - 2 * border, h - 2 * border, max(r - border, 0.002)), deep)], put, mat)


def skin(part, u0, u1, v0, v1, at, lift, mat, nu=14, nv=8, flip=False, edge=0.004):
    """Panneau posé sur une surface courbe, bords arrondis ; at(u, v, l) -> point à la hauteur l."""
    def steps(a, b, n):
        e = min(edge, (b - a) / 4)
        low = lift * 0.55
        inner = [(q, lift) for q in np.linspace(a + e, b - e, n)[1:-1]]
        return [(a, -0.004), (a, low), (a + e * 0.35, lift * 0.9), (a + e, lift)] + inner + [(b - e, lift), (b - e * 0.35, lift * 0.9), (b, low), (b, -0.004)]
    us, vs = steps(u0, u1, nu), steps(v0, v1, nv)
    part.grid([[tuple(at(u, v, min(lu, lv))) for v, lv in vs] for u, lu in us], mat, flip=flip)


def knob(part, put, rot, r, h, mat="plastique_lisse", ribs=0, mark=True):
    turn = rot @ RX(math.pi / 2)
    part.lathe(put(0, 0, 0), [(r * 1.10, 0.0), (r * 1.10, 0.0016), (r, 0.0024), (r * 0.95, h - 0.0012), (r * 0.86, h), (0.0, h)], mat, seg=28, rot=turn)
    for i in range(ribs):
        a = 2 * math.pi * i / ribs
        part.box(put(math.cos(a) * r * 0.985, math.sin(a) * r * 0.985, h * 0.5), (0.0014, h * 0.72, 0.0014), mat, rot=rot @ RY(-a), segments=1)
    if mark:
        part.box(put(r * 0.30, r * 0.52, h + 0.0002), (0.0016, 0.0010, r * 0.62), "lettres", rot=rot @ RY(math.radians(30)))


def vent(part, put, rot, w, h, columns=4, blades=5):
    """Aérateur : cadre, lamelles orientables, ailettes derrière, curseur et molette."""
    frame(part, put, w, h, 0.005, "plastique_int", r=0.006, deep=-0.022)
    part.slab(rounded(w - 0.010, h - 0.010, 0.003), -0.0225, -0.0215, "ombre", put)
    for i in range(columns):
        part.box(put((i - (columns - 1) / 2) * (w - 0.02) / columns, 0, -0.014), (0.0014, 0.010, h - 0.011), "plastique_lisse", rot=rot)
    for i in range(blades):
        part.box(put(0, (i - (blades - 1) / 2) * (h - 0.012) / blades, -0.0030), (w - 0.011, 0.0135, 0.0017), "plastique_int", bevel=0.0006, rot=rot @ RX(math.radians(-20)), segments=1)
    part.box(put(0, 0, 0.0035), (0.013, 0.009, 0.0075), "plastique_lisse", bevel=0.0015, rot=rot, segments=1)
    for i in (-1, 0, 1):
        part.box(put(i * 0.0035, 0, 0.0083), (0.0012, 0.0012, 0.0055), "plastique_gris", rot=rot)
    part.cylinder(put(w / 2 - 0.0085, 0, -0.0030), 0.0098, 0.0042, "tapis", axis="x", segments=20, rot=rot)


def screw(part, at, way, r=0.0042):
    rot = Vector((0, 0, 1)).rotation_difference(Vector(way).normalized()).to_matrix()
    part.lathe(at, [(r, -0.001), (r, 0.0007), (r * 0.8, 0.0014), (0.0, 0.0016)], "acier_noir", seg=12, rot=rot)
    for a in (0, 90):
        part.box(Vector(at) + rot @ Vector((0, 0, 0.0014)), (r * 1.1, r * 0.22, 0.0007), "ombre", rot=rot @ RZ(math.radians(a)))


class Cabin:
    """Cotes d'un habitacle, les mêmes que celles du modèle simple."""

    def __init__(self, name):
        g = self.g = D.Gabarit(name)
        self.name, self.st, self.c, self.k, self.b = name, STYLES[name], g.c, g.k, g.b
        self.ws1, self.seat_y, self.back, self.floor = g.c["windshield"]["base"][0], g.k["seat_y"], g.k["cabin_back"], 0.255
        self.w = g.half(self.seat_y, 0.45) - 0.075
        self.top = g.belt(self.ws1 - 0.1) - 0.030
        self.hub = Vector((-0.36, self.seat_y + 0.525, self.top - 0.080))
        self.face_y = self.hub.y + 0.115
        self.dash_w = self.w - 0.015
        base = [(0.02, -0.06), (-0.10, 0.000), (-0.45, 0.006), (-0.80, -0.004), (-0.93, -0.022), (-1.00, -0.060),
                (-1.00, -0.115), (-0.955, -0.165), (-0.90, -0.215), (-0.72, -0.270), (-0.40, -0.300), (0.0, -0.310)]
        ks = np.arange(len(base), dtype=float)
        self.ts = np.linspace(0, len(base) - 1, 45)
        cy, cz = (H.Curve(list(zip(ks, [q[i] for q in base])), 0.32, 0.01) for i in (0, 1))
        self.base = [(float(cy(t)), float(cz(t))) for t in self.ts]
        self.rows = {}
        # flancs et ligne de caisse relevés une fois : les garnitures les suivent sans refaire le calcul en chaque point
        self.ys = np.linspace(self.back - 0.05, self.ws1 + 0.15, 30)
        self.zs = np.linspace(0.28, 1.05, 12)
        self.belts = [g.belt(float(y)) for y in self.ys]
        self.sides = RegularGridInterpolator((self.ys, self.zs), np.array([[g.half(float(y), float(z)) for z in self.zs] for y in self.ys]), bounds_error=False, fill_value=None)

    def belt(self, y):
        return float(np.interp(y, self.ys, self.belts))

    def half(self, y, z):
        return float(self.sides((y, z)))

    def section(self, x):
        """Profil de la planche de bord en x : du pare-brise au dessous, casquette comprise."""
        key = round(float(x), 4)
        if key not in self.rows:
            hood = 1.0 / (1.0 + abs((x + 0.36) / 0.205) ** 7)
            passenger = 1.0 / (1.0 + abs((x - 0.40) / 0.30) ** 6)
            end = (abs(x) / self.dash_w) ** 10
            row = []
            for t, (y, z) in zip(self.ts, self.base):
                y2 = self.ws1 + y * (self.ws1 - self.face_y)
                y2 -= 0.018 * hood * math.exp(-((t - 4.2) / 0.9) ** 2)
                y2 += 0.012 * passenger * math.exp(-((t - 6.0) / 1.2) ** 2)
                y2 += 0.035 * end * (1 if t > 3 else 0.3)
                row.append((y2, self.top + z + 0.060 * hood * math.exp(-((t - 3.1) / 1.15) ** 2)))
            self.rows[key] = row
        return self.rows[key]

    def face(self, x, z):
        row = [q for t, q in zip(self.ts, self.section(x)) if t > 4.7]
        return float(np.interp(-z, [-q[1] for q in row], [q[0] for q in row]))

    def over(self, x, y):
        row = [q for t, q in zip(self.ts, self.section(x)) if t < 4.4]
        return float(np.interp(-y, [-q[0] for q in row], [q[1] for q in row]))


def floor_and_tunnel(I, C):
    w, floor = C.w, C.floor
    ys, xs = np.linspace(C.back, C.ws1 - 0.05, 46), np.linspace(-w, w, 48)
    I.grid([[(x, y, floor + 0.0022 * math.sin(x * 23 + y * 7) * math.sin(y * 17 - x * 5)) for y in ys] for x in xs], "moquette")
    ridge = [(-0.114, 0.0), (-0.106, 0.45), (-0.098, 0.80), (-0.082, 0.96), (-0.05, 1.0), (0.05, 1.0), (0.082, 0.96), (0.098, 0.80), (0.106, 0.45), (0.114, 0.0)]
    rise = lambda y: 0.11 + 0.02 * (y - C.back) / (C.ws1 - C.back)
    I.grid([[(x, y, floor + k * rise(y)) for y in ys] for x, k in ridge], "moquette")
    y, z = C.ws1, floor + 0.30
    I.quad([(-w, y - 0.06, floor), (w, y - 0.06, floor), (w, y - 0.045, z), (-w, y - 0.045, z)], "moquette", toward=(0, C.seat_y, 0.6))
    I.quad([(-w, y - 0.045, z), (w, y - 0.045, z), (w, y - 0.02, C.top - 0.02), (-w, y - 0.02, C.top - 0.02)], "isolant", toward=(0, C.seat_y, 0.6))
    y0, y1 = C.seat_y + 0.27, C.face_y + 0.10
    for side in (-1, 1):
        mid = Vector((side * 0.375, (y0 + y1) / 2, floor + 0.002))
        put = lambda a, b, h, m=mid: m + Vector((a, b, h))
        I.slab(rounded(0.40, y1 - y0, 0.035), 0.0, 0.007, "tapis", put, bevel=0.003)
        for i in range(int((y1 - y0 - 0.07) / 0.021)):
            I.box(mid + Vector((0, y0 - mid.y + 0.045 + i * 0.021, 0.0080)), (0.335, 0.008, 0.0030), "tapis", bevel=0.0010, segments=1)
        if side < 0:
            I.slab(rounded(0.17, 0.12, 0.015), 0.007, 0.0112, "tapis", lambda a, b, h, m=mid: m + Vector((a - 0.01, b + 0.115, h)), bevel=0.0015)


def dashboard(I, C):
    st, top, dw = C.st, C.top, C.dash_w
    xs = np.linspace(-dw, dw, 65)
    cut = next(i for i, t in enumerate(C.ts) if t >= 6.75)
    I.grid([[(x, *q) for q in C.section(x)[:cut + 1]] for x in xs], "planche", flip=True)
    I.grid([[(x, *q) for q in C.section(x)[cut:]] for x in xs], "planche_bas", flip=True)
    for side in (-1, 1):
        I.quad([(side * dw, y, z) for y, z in C.section(dw)], "planche_bas", toward=(side * 9, C.face_y, top))
    face = lambda u, v, l: (u, C.face(u, v) - l, v)
    over = lambda u, v, l: (u, v, C.over(u, v) + l)
    # baguette, boîte à gants, panneau sous la colonne
    for a, b in ((-dw + 0.015, -0.132), (0.132, dw - 0.015)):
        skin(I, a, b, top - 0.113, top - 0.094, face, 0.0045, st["decor"], nu=26, nv=4, edge=0.0025)
    skin(I, 0.196, 0.574, top - 0.243, top - 0.117, face, 0.0010, "ombre", nu=20, nv=10, edge=0.001)
    skin(I, 0.200, 0.570, top - 0.239, top - 0.121, face, 0.0075, "planche_bas", nu=20, nv=10, edge=0.006)
    z = top - 0.140
    put = place((0.385, C.face(0.385, z) - 0.0075, z), RX(math.radians(-6)))
    frame(I, put, 0.078, 0.026, 0.004, "plastique_int", r=0.006, front=0.004, deep=0.0005)
    I.slab(rounded(0.066, 0.015, 0.004), 0.0, 0.0030, "plastique_lisse", put, bevel=0.0012)
    I.lathe(put(0.055, 0, 0), [(0.0065, 0.0), (0.0065, 0.002), (0.0052, 0.003), (0.0, 0.003)], "chrome", seg=20, rot=RX(math.radians(84)))
    I.box(put(0.055, 0, 0.0032), (0.0011, 0.001, 0.0055), "ombre")
    skin(I, -0.585, -0.150, top - 0.282, top - 0.126, face, 0.0035, "planche_bas", nu=20, nv=10, edge=0.004)
    for x in (-0.565, -0.170):
        for zz in (top - 0.145, top - 0.262):
            screw(I, (x, C.face(x, zz) - 0.0042, zz), (0, -1, 0.1))
    # fentes de désembuage et haut-parleurs du dessus
    y = C.ws1 - 0.16 * (C.ws1 - C.face_y)
    for x0, x1 in ((-0.56, -0.10), (0.10, 0.56)):
        skin(I, x0 - 0.008, x1 + 0.008, y - 0.019, y + 0.019, over, 0.0030, "plastique_int", nu=16, nv=3, edge=0.003)
        skin(I, x0, x1, y - 0.012, y + 0.012, over, 0.0036, "ombre", nu=16, nv=3, edge=0.001)
        for i in range(24):
            x = x0 + (i + 0.5) * (x1 - x0) / 24
            I.box((x, y, C.over(x, y) + 0.0032), (0.0022, 0.0245, 0.0030), "plastique_int")
    y = C.ws1 - 0.50 * (C.ws1 - C.face_y)
    for side in (-1, 1):
        x = side * (dw - 0.115)
        n = Vector((0, -(C.over(x, y + 0.03) - C.over(x, y - 0.03)) / 0.06, 1)).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(n).to_matrix()
        at = Vector((x, y, C.over(x, y)))
        I.lathe(at, [(0.052, -0.003), (0.052, 0.0022), (0.050, 0.0034), (0.047, 0.0026)], "plastique_int", seg=36, rot=rot)
        I.label(at + n * 0.0022, n, (0, 1, 0), 0.094, "hp", "cadran")
        # aérateurs latéraux
        x = side * (dw - 0.085)
        rot = RX(math.radians(-5))
        vent(I, place((x, C.face(x, top - 0.060) - 0.006, top - 0.062), rot), rot, 0.092, 0.056)
    if st["badge"]:
        z = top - 0.066
        I.text(st["badge"], (0.40, C.face(0.40, z) - 0.0012, z), 0.019, (1, 0, 0), (0, 0.12, 1), "lettres", depth=0.0009)


def cluster(I, C):
    """Combiné : fond imprimé, cerclages, visière, jauges à aiguille et vitre."""
    turn = RX(math.radians(-16))
    put = place((-0.36, C.face_y - 0.004, C.top - 0.012), turn)
    axis = turn @ RX(math.pi / 2)
    normal, up = turn @ Vector((0, -1, 0)), turn @ Vector((0, 0, 1))
    I.slab(rounded(0.337, 0.120, 0.016), -0.012, -0.0006, "ombre", put)
    I.label(put(0, 0, -0.0008), normal, up, 0.335, PRINTS["@voitures"][C.name], "cadran")
    ring = "chrome" if C.st["decor"] in ("bois", "alu_fin") else "plastique_lisse"
    for dx in (-0.074, 0.074):
        I.lathe(put(dx, 0.004, 0), [(0.0545, -0.001), (0.0545, 0.0060), (0.0536, 0.0072), (0.0524, 0.0064), (0.0514, 0.0004)], ring, seg=64, rot=axis, caps=False)
    for dx, code in ((-0.1475, 0.3), (0.1475, 1.0)):
        at = put(dx, -0.015, 0.0)
        I.turn = (code, at.x, at.z)
        I.box(put(dx, -0.0055, 0.0030), (0.0015, 0.0010, 0.024), "plastique_rouge", rot=turn)
        I.lathe(put(dx, -0.015, 0.0006), [(0.0042, 0.0), (0.0042, 0.0035), (0.0030, 0.0045), (0.0, 0.0045)], "plastique_lisse", seg=18, rot=axis)
        I.turn = None
    peak = lambda a, b, h: put(a, b, h + (0.012 * max(0.0, b / 0.075) ** 2 if h > 0.01 else 0.0))
    big, small = (0.371, 0.150), (0.333, 0.116)
    rings(I, [(rounded(*big, 0.034, 9), -0.055), (rounded(*big, 0.034, 9), 0.013), (rounded(big[0] - 0.003, big[1] - 0.003, 0.033, 9), 0.0165),
              (rounded(big[0] - 0.010, big[1] - 0.010, 0.030, 9), 0.0185), (rounded(small[0] + 0.006, small[1] + 0.006, 0.020, 9), 0.0180),
              (rounded(*small, 0.017, 9), 0.0155), (rounded(*small, 0.017, 9), -0.002)], peak, "planche")
    I.add([tuple(put(a, b, 0.0128 + 0.004 * b / 0.058)) for a, b in rounded(0.332, 0.115, 0.016, 6)], [list(range(24))], "verre")
    I.lathe(put(0.0, -0.046, 0.0), [(0.0022, 0.0), (0.0022, 0.0160), (0.0, 0.0165)], "plastique_lisse", seg=12, rot=axis)


def column(I, C):
    lean = RX(math.radians(-24))
    hub = C.hub
    long_ = C.face_y - hub.y + 0.055
    put = lambda a, b, h: hub + lean @ Vector((-a, h, b))
    rings(I, [(rounded(0.050, 0.046, 0.015), 0.030), (rounded(0.074, 0.062, 0.018), 0.0315), (rounded(0.080, 0.068, 0.020), 0.036),
              (rounded(0.092, 0.080, 0.022), 0.075), (rounded(0.106, 0.098, 0.026), long_)], put, "plastique_int")
    for s in (-1, 1):
        I.box(put(s * 0.0462, -0.002, 0.075), (0.0030, 0.085, 0.0016), "ombre", rot=lean)
    # contacteur, clé et porte-clés
    at = put(-0.047, -0.014, 0.080)
    I.lathe(at, [(0.0150, -0.006), (0.0150, 0.006), (0.0135, 0.008), (0.0100, 0.0082), (0.0, 0.0082)], "chrome", seg=26, rot=lean @ RY(math.pi / 2))
    I.box(at + lean @ Vector((0.014, 0, 0)), (0.016, 0.0024, 0.0080), "zinc", rot=lean, bevel=0.0006, segments=1)
    I.box(at + lean @ Vector((0.032, 0, 0)), (0.024, 0.0060, 0.0240), "plastique_lisse", rot=lean, bevel=0.0025)
    I.torus(at + lean @ Vector((0.045, 0, -0.012)), 0.0120, 0.0009, "zinc", axis="y", seg=22, sub=6, rot=lean)
    I.slab(rounded(0.024, 0.048, 0.006), -0.0015, 0.0015, "plastique_rouge" if C.name in ("coupe", "tempesta", "citadine") else "cuir_volant",
           lambda a, b, h: at + Vector((0.050 + a, 0.004 + h, -0.047 + b)), bevel=0.0008)
    # commodos : mêmes places que ceux du modèle simple
    normal, up = lean @ Vector((0, -1, 0)), lean @ Vector((0, 0, 1))
    for side, length in ((-1, 0.135), (1, 0.130)):
        a = hub + lean @ Vector((side * 0.030, 0.048, 0.006))
        d = hub + lean @ Vector((side * length, 0.026, 0.024))
        I.sweep([a, a.lerp(d, 0.35), a.lerp(d, 0.7), d], [0.0060, 0.0064, 0.0090, 0.0094, 0.0080], "plastique_int", sides=14, flat=0.72, up=normal, n=5)
        I.label(a.lerp(d, 0.74) + normal * 0.0069, normal, up, 0.042, "commodo_g" if side < 0 else "commodo_d", "cadran", height=0.0102)
        I.lathe(d, [(0.0082, -0.002), (0.0082, 0.004), (0.0065, 0.0060), (0.0, 0.0060)], "plastique_gris", seg=18, rot=lean @ RY(side * math.pi / 2))


def radio(I, put, here, lean, kind):
    """Autoradio à cassette."""
    normal, up = lean @ Vector((0, -1, 0)), lean @ Vector((0, 0, 1))
    I.slab(rounded(0.186, 0.057, 0.005), 0.0088, 0.0122, "plastique_lisse", lambda a, b, h: put(a, b + 0.0265, h), bevel=0.0012)
    I.label(put(0, 0.0265, 0.0118), normal, up, 0.180, "radio_" + kind, "cadran")
    if kind != "b":
        for sx in (-1, 1):
            knob(I, here(sx * 0.0745, 0.0290, 0.0120), lean, 0.0104, 0.0150, ribs=18)
            I.lathe(put(sx * 0.0745, 0.0290, 0.0118), [(0.0132, 0.0), (0.0132, 0.0022), (0.0122, 0.0030), (0.0112, 0.0030)], "chrome", seg=30, rot=lean @ RX(math.pi / 2))
    for i in range(6):
        I.box(put((132 + i * 51 + 22.5 - 282) / 564 * 0.180, 0.0265 + (84 - 138) / 564 * 0.180, 0.0124), (0.0137, 0.0034, 0.0066), "plastique_gris", bevel=0.0009, rot=lean, segments=1)
    I.box(put(0, 0.0265 + (84 - 92) / 564 * 0.180, 0.0130), (0.094, 0.0030, 0.0022), "plastique_int", bevel=0.0008, rot=lean, segments=1)


def touch_screen(I, put, here, lean):
    """Écran tactile posé en avant de la planche, aérateurs fins au-dessus, molette de volume."""
    normal, up = lean @ Vector((0, -1, 0)), lean @ Vector((0, 0, 1))
    for sx in (-1, 1):
        vent(I, here(sx * 0.0525, 0.1010, 0.0095), lean, 0.100, 0.024, columns=3, blades=2)
    at = lambda a, b, h: put(a, b + 0.0400, h)
    I.slab(rounded(0.216, 0.0965, 0.007), 0.0060, 0.0215, "plastique_lisse", at, bevel=0.0030, seg=3)
    I.slab(rounded(0.206, 0.0880, 0.004), 0.0210, 0.0218, "ombre", at)
    I.label(at(0, 0.0015, 0.0222), normal, up, 0.1870, "ecran", "cadran")
    knob(I, here(0.0, -0.0128, 0.0150), lean, 0.0062, 0.0090, ribs=14, mark=False)


def console(I, C):
    st = C.st
    lean = RX(math.radians(-8))
    put = place((0.0, C.face_y + 0.004, C.top - 0.150), lean)
    normal, up = lean @ Vector((0, -1, 0)), lean @ Vector((0, 0, 1))
    here = lambda a, b, h: place(put(a, b, h), lean)
    mid = lambda a, b, h: put(a, b - 0.020, h)
    rings(I, [(rounded(0.249, 0.302, 0.020), -0.095), (rounded(0.249, 0.302, 0.020), 0.0070), (rounded(0.246, 0.299, 0.019), 0.0098), (rounded(0.238, 0.291, 0.016), 0.0110),
              (rounded(0.222, 0.276, 0.010), 0.0106), (rounded(0.219, 0.273, 0.009), 0.0082)], mid, "planche", cap=True)
    I.slab(rounded(0.217, 0.271, 0.008), 0.0082, 0.0090, "plastique_int", mid)
    if st["radio"] == "ecran":
        touch_screen(I, put, here, lean)
    else:
        for sx in (-1, 1):
            vent(I, here(sx * 0.0525, 0.088, 0.0095), lean, 0.100, 0.052)
        radio(I, put, here, lean, st["radio"])
    # chauffage
    if st["clim"] == "ronds":
        for i, name in enumerate(("clim_temp", "clim_vent", "clim_dir")):
            a = (i - 1) * 0.0640
            I.label(put(a, -0.0350, 0.0088), normal, up, 0.0490, name, "cadran")
            knob(I, here(a, -0.0350, 0.0092), lean, 0.0142, 0.0100, mark=False)
            spin = lean @ RY(math.radians((40, -35, 10)[i]))
            I.box(put(a, -0.0350, 0.0205), (0.0062, 0.0085, 0.0260), "plastique_lisse", bevel=0.0020, rot=spin)
            I.box(put(a, -0.0350, 0.0205) + spin @ Vector((0, -0.0044, 0.0085)), (0.0013, 0.0008, 0.0070), "lettres", rot=spin)
    else:
        I.label(put(0, -0.0350, 0.0088), normal, up, 0.192, "clim_curseurs", "cadran")
        for b, a in ((0.0137, 0.030), (0.0, -0.022), (-0.0137, 0.046)):
            I.box(put(a, -0.0350 + b, 0.0140), (0.0120, 0.0120, 0.0082), "plastique_lisse", bevel=0.0016, rot=lean)
            I.box(put(a, -0.0350 + b, 0.0202), (0.0012, 0.0008, 0.0070), "lettres", rot=lean)
    # interrupteurs, cendrier, allume-cigare
    names = ("feux", "brouillard", "warning", "degivre", "recyclage")
    for i, name in enumerate(names):
        a, tilt = (i - 2) * 0.0385, lean @ RX(math.radians(7 if i % 2 else -6))
        frame(I, here(a, -0.0755, 0.0086), 0.0365, 0.0215, 0.0016, "plastique_lisse", r=0.003, front=0.0022, back=-0.001, deep=-0.001)
        I.box(put(a, -0.0755, 0.0092), (0.0326, 0.0066, 0.0176), "plastique_int", bevel=0.0012, rot=tilt)
        I.label(put(a, -0.0755, 0.0092) + tilt @ Vector((0, -0.0034, 0)), tilt @ Vector((0, -1, 0)), tilt @ Vector((0, 0, 1)), 0.0270, "t_" + name, "cadran")
    recent = st["radio"] == "ecran"
    ash = lambda a, b, h: put(a - 0.030, b - 0.1140, h)
    I.slab(rounded(0.132, 0.0440, 0.005), 0.0086, 0.0094, "ombre", ash)
    I.slab(rounded(0.129, 0.0410, 0.005), 0.0086, 0.0128, "plastique_int", ash, bevel=0.0016)
    I.box(ash(0, 0.0130, 0.0140), (0.050, 0.0060, 0.0050), "plastique_int", bevel=0.0018, rot=lean)
    at = put(0.0720, -0.1140, 0.0090)
    I.lathe(at, [(0.0165, 0.0), (0.0165, 0.0022), (0.0150, 0.0034), (0.0128, 0.0030), (0.0128, -0.004)], "chrome", seg=30, rot=lean @ RX(math.pi / 2), caps=False)
    I.lathe(at, [(0.0118, -0.004), (0.0118, 0.0075), (0.0105, 0.0092), (0.0, 0.0092)], "plastique_lisse", seg=26, rot=lean @ RX(math.pi / 2))
    I.label(at + normal * 0.0090, normal, up, 0.0130, "usb" if recent else "allume", "cadran")
    if st["montre"]:
        x, z = 0.40, C.top - 0.062
        rot = RX(math.radians(-10))
        p = place((x, C.face(x, z) - 0.003, z), rot)
        I.lathe(p(0, 0, 0), [(0.0300, -0.004), (0.0300, 0.0040), (0.0285, 0.0060), (0.0260, 0.0050), (0.0258, 0.0010)], "chrome", seg=44, rot=rot @ RX(math.pi / 2), caps=False)
        I.label(p(0, 0, 0.0004), rot @ Vector((0, -1, 0)), rot @ Vector((0, 0, 1)), 0.0510, "horloge", "cadran")


def levers(I, C):
    """Levier de vitesses, son soufflet, bac à monnaie et frein à main, aux places du modèle simple."""
    floor, seat_y = C.floor, C.seat_y
    gear = Vector((0, seat_y + 0.345, floor + 0.135))
    put = lambda a, b, h: gear + Vector((a, b, h))
    I.slab(rounded(0.152, 0.262, 0.030, 7), -0.050, 0.0350, "planche_bas", put, bevel=0.010, seg=3)
    boot = lambda a, b, h: put(a, b - 0.012, h + 0.0350)
    frame(I, boot, 0.112, 0.118, 0.009, C.st["decor"], r=0.018, front=0.0040, back=-0.002, deep=0.0)
    folds = [(0.0470, 0.0), (0.0460, 0.010), (0.0400, 0.0150), (0.0420, 0.0210), (0.0345, 0.0270), (0.0360, 0.0330), (0.0280, 0.0400), (0.0290, 0.0460),
             (0.0205, 0.0540), (0.0150, 0.0650), (0.0100, 0.0760), (0.0088, 0.0880)]
    rings(I, [(rounded(2 * r, 2 * r, r * 0.55, 6), h) for r, h in folds], boot, "cuir_volant")
    tray = lambda a, b, h: put(a, b + 0.088, h + 0.0350)
    frame(I, tray, 0.112, 0.064, 0.005, "plastique_int", r=0.010, front=0.0030, back=-0.002, deep=-0.012)
    I.slab(rounded(0.102, 0.054, 0.006), -0.0125, -0.0118, "tapis", tray)
    for a, b, r, m in ((-0.030, 0.006, 0.0112, "laiton"), (-0.012, -0.010, 0.0098, "cuivre"), (0.028, 0.008, 0.0120, "zinc"), (0.012, 0.010, 0.0098, "cuivre")):
        I.lathe(tray(a, b, -0.0118), [(r, 0.0), (r, 0.0016), (r * 0.9, 0.0019), (r * 0.86, 0.0014), (0.0, 0.0014)], m, seg=22)
    I.cylinder(gear + Vector((0, -0.004, 0.140)), 0.0055, 0.120, "chrome", segments=14, rot=RX(math.radians(4)))
    lean = RX(math.radians(4))
    at = gear + Vector((0, -0.010, 0.200))
    I.lathe(at, [(0.0085, -0.034), (0.0120, -0.030), (0.0165, -0.016), (0.0212, 0.000), (0.0228, 0.009), (0.0222, 0.016), (0.0190, 0.0225), (0.0145, 0.0250), (0.0, 0.0250)],
            "cuir_volant" if C.st["motif"] == 6 or C.st["volant"] == "sport" else "plastique_lisse", seg=32, rot=lean)
    I.lathe(at, [(0.0128, -0.0302), (0.0140, -0.0285), (0.0128, -0.0265)], "chrome", seg=24, rot=lean, caps=False)
    I.label(at + lean @ Vector((0, 0, 0.0246)), lean @ Vector((0, 0, 1)), (0, 1, 0), 0.0235, "grille6" if C.st["radio"] == "ecran" else "grille", "cadran")
    # frein à main
    hb = Vector((0.015, seat_y - 0.03, floor + 0.165))
    rot = RX(math.radians(14))
    I.slab(rounded(0.088, 0.31, 0.020, 6), -0.060, -0.012, "planche_bas", lambda a, b, h: hb + Vector((a - 0.015, b - 0.06, h)), bevel=0.008, seg=3)
    I.box(hb + Vector((0, 0.0, -0.0115)), (0.030, 0.150, 0.002), "ombre")
    I.sweep([hb + rot @ Vector((0, -0.085, -0.012)), hb + rot @ Vector((0, 0.0, 0.0)), hb + rot @ Vector((0, 0.060, 0.0))], [0.0105, 0.0105, 0.0110], "plastique_int", sides=14, n=4)
    I.sweep([hb + rot @ Vector((0, 0.050, 0.0)), hb + rot @ Vector((0, 0.10, 0.0)), hb + rot @ Vector((0, 0.150, 0.0))], [0.0125, 0.0160, 0.0150, 0.0165, 0.0155, 0.0170, 0.0150], "cuir_volant", sides=18, n=8)
    I.lathe(hb + rot @ Vector((0, 0.150, 0.0)), [(0.0072, 0.0), (0.0072, 0.0100), (0.0055, 0.0120), (0.0, 0.0120)], "chrome", seg=18, rot=rot @ RX(-math.pi / 2))
    # deux cassettes derrière le frein à main
    for i, name in enumerate(("cassette_a", "cassette_b") if C.st["radio"] != "ecran" else ()):
        at = Vector((-0.022 + 0.010 * i, seat_y - 0.265 - 0.012 * i, floor + 0.128 + 0.0170 * i))
        spin = RZ(math.radians(20 - 34 * i))
        I.box(at, (0.109, 0.069, 0.0155), "plastique_lisse", bevel=0.0012, rot=spin, segments=1)
        I.label(at + Vector((0, 0, 0.0076)), (0, 0, 1), spin @ Vector((0, 1, 0)), 0.100, name, "etiquette_int")


def pedals(I, C):
    for i, x in enumerate((-0.475, -0.385, -0.275)):
        rot = RX(math.radians(-32))
        q = Vector((x, C.face_y + 0.185, C.floor + 0.12))
        sx, sz = (0.058, 0.055) if i < 2 else (0.044, 0.120)
        put = place(q, rot)
        I.slab(rounded(sx, sz, 0.007), -0.0070, -0.0010, "acier_noir", put, bevel=0.0010)
        I.slab(rounded(sx - 0.003, sz - 0.003, 0.006), -0.0010, 0.0050, "tapis", put, bevel=0.0016)
        for j in range(int((sz - 0.010) / 0.0095)):
            I.box(put(0, -sz / 2 + 0.0095 + j * 0.0095, 0.0056), (sx - 0.012, 0.0030, 0.0040), "tapis", bevel=0.0009, rot=rot, segments=1)
        I.sweep([q + Vector((0, 0.012, 0.010)), q + Vector((0, 0.034, 0.10)), q + Vector((0, 0.045, 0.22))], 0.0088, "acier_noir", sides=10, flat=0.45, up=(1, 0, 0), n=5)


def seats(I, C):
    b, floor, w, seat_y = C.b, C.floor, C.w, C.seat_y
    for side in (-1, 1):
        x = side * 0.36
        at = Vector((x, seat_y, floor))
        H.build_seat(I, at, b.skin_z(0.46, seat_y - 0.44) - 0.060)
        pillar = Vector((side * (C.g.half(seat_y - 0.34, C.g.belt(seat_y) + 0.28) - 0.060), seat_y - 0.36, C.g.belt(seat_y) + 0.28))
        low = Vector((side * (w - 0.03), seat_y - 0.34, floor + 0.12))
        buckle = Vector((x - side * 0.245, seat_y - 0.13, floor + 0.215))
        hang = pillar + Vector((-side * 0.010, 0.012, -0.30))
        H.strap(I, [pillar, pillar.lerp(hang, 0.5), hang, low], 0.046, "sangle", (side, 0.2, 0))
        # renvoi, languette et boucle à bouton rouge
        I.box(pillar + Vector((-side * 0.006, 0, 0)), (0.018, 0.060, 0.046), "plastique_int", bevel=0.008)
        I.box(pillar + Vector((-side * 0.0155, 0, -0.012)), (0.003, 0.050, 0.004), "chrome", bevel=0.001, segments=1)
        tongue = pillar.lerp(hang, 0.80) + Vector((-side * 0.004, 0, 0))
        I.box(tongue, (0.010, 0.056, 0.022), "plastique_int", bevel=0.003)
        I.box(tongue + Vector((0, 0.0, -0.026)), (0.0024, 0.024, 0.034), "chrome", bevel=0.001, segments=1)
        I.sweep([buckle + Vector((side * 0.012, -0.02, -0.12)), buckle + Vector((0, 0, -0.03))], 0.010, "plastique_int", sides=10, flat=0.5, up=(1, 0, 0), n=4)
        I.box(buckle, (0.024, 0.036, 0.074), "plastique_int", bevel=0.005)
        I.box(buckle + Vector((0, 0.002, 0.0355)), (0.018, 0.022, 0.006), "plastique_rouge", bevel=0.0015)
    # banquette
    ry = max(C.back + 0.36, seat_y - 0.86)
    rw = C.g.half(ry, 0.62) - 0.11
    for side in (-1, 1) if not C.k.get("two_seats") else ():
        rot = RX(math.radians(20))
        H.cushion(I, (side * rw * 0.5, ry, floor + 0.175), (rw * 0.99, 0.46, 0.150), "siege", power=0.30, puff=0.12)
        H.cushion(I, (side * rw * 0.5, ry + 0.01, floor + 0.205), (rw * 0.62, 0.36, 0.115), "tissu", power=0.32, puff=0.16, seams=4)
        H.cushion(I, (side * rw * 0.5, ry - 0.265, floor + 0.435), (rw * 0.99, 0.135, 0.50), "siege", rot=rot, power=0.30, puff=0.10)
        H.cushion(I, (side * rw * 0.5, ry - 0.232, floor + 0.445), (rw * 0.62, 0.110, 0.40), "tissu", rot=rot, power=0.32, puff=0.0)
        I.box((side * rw * 0.16, ry - 0.150, floor + 0.262), (0.024, 0.030, 0.060), "plastique_int", bevel=0.005, rot=rot)
        I.box((side * rw * 0.16, ry - 0.150, floor + 0.294), (0.017, 0.018, 0.006), "plastique_rouge", bevel=0.0012, rot=rot)
    ty0, ty1 = ry - 0.36, C.c["backlight"]["base"][0] - (0.02 if not C.g.hatch else -0.05)
    tz = C.g.belt(ty0) - (0.015 if not C.g.hatch else 0.060)
    tw = min(C.g.half(ty0, 0.85), C.g.half(ty1, 0.85)) - 0.08
    if C.k.get("partition"):
        yp = seat_y - 0.60
        steps = np.linspace(floor, b.skin_z(0.45, yp) - 0.075, 12)
        wide = [C.g.half(yp, max(z, 0.45)) - 0.075 for z in steps]
        for d in (0.006, -0.006):
            I.grid([[(-h, yp + d, z), (h, yp + d, z)] for h, z in zip(wide, steps)], "ciel", flip=d < 0)
    elif ty0 - ty1 > 0.08:
        I.box((0, (ty0 + ty1) / 2, tz), (tw * 2, ty0 - ty1, 0.022), "moquette", bevel=0.004)
        for side in (-1, 1):
            at = Vector((side * tw * 0.66, (ty0 + ty1) / 2, tz + 0.011))
            I.lathe(at, [(0.076, 0.0), (0.076, 0.006), (0.072, 0.010), (0.066, 0.008)], "plastique_int", seg=40)
            I.label(at + Vector((0, 0, 0.0072)), (0, 0, 1), (0, -1, 0), 0.138, "hp", "cadran")


def ceiling(I, C):
    c, b, ws1 = C.c, C.b, C.ws1
    t = 0.86
    ys = ws1 + (c["windshield"]["top"][0] - ws1) * t
    zs = c["windshield"]["base"][1] + (c["windshield"]["top"][1] - c["windshield"]["base"][1]) * t
    m = Vector((0, ys - 0.055, zs - 0.075))
    tm = Matrix.Rotation(math.radians(-10), 3, "Z") @ RX(math.radians(-6))
    H.cushion(I, tuple(m), (0.238, 0.036, 0.073), "plastique_int", rot=tm, power=0.35, nu=30, nv=14)
    I.box(m + tm @ Vector((0, -0.0168, 0)), (0.206, 0.002, 0.053), "mirror", bevel=0.0008, rot=tm)
    I.box(m + tm @ Vector((0, -0.010, -0.0375)), (0.020, 0.012, 0.007), "plastique_lisse", bevel=0.002, rot=tm)
    I.sweep([m, m + Vector((0, 0.030, 0.034)), m + Vector((0, 0.058, 0.055))], [0.0095, 0.0070, 0.0110], "plastique_int", sides=14, n=6)
    for side in (-1, 1):
        yv = c["windshield"]["top"][0] - 0.100
        za, zb = b.skin_z(0.30, yv - 0.07), b.skin_z(0.30, yv + 0.07)
        rot = RX(math.atan2(zb - za, 0.14))
        at = Vector((side * 0.315, yv, (za + zb) / 2 - 0.043))
        I.slab(rounded(0.350, 0.142, 0.022, 6), -0.0065, 0.0065, "ciel", lambda a, d, h, o=at, r=rot: o + r @ Vector((-a, d, -h)), bevel=0.0045, seg=3)
        I.cylinder(at + rot @ Vector((0, 0.066, 0.001)), 0.0046, 0.385, "plastique_gris", axis="x", segments=12, rot=rot)
        I.box(at + rot @ Vector((-side * 0.184, 0.066, 0.006)), (0.016, 0.020, 0.020), "plastique_gris", bevel=0.004, rot=rot)
    yl = c["windshield"]["top"][0] - 0.26
    lamp = lambda a, d, h: Vector((-a, yl + d, b.skin_z(0, yl) - 0.036 - h))
    I.slab(rounded(0.124, 0.070, 0.012), -0.006, 0.008, "plastique_gris", lamp, bevel=0.003)
    I.slab(rounded(0.076, 0.052, 0.008), 0.008, 0.0125, "ciel", lambda a, d, h: lamp(a - 0.014, d, h), bevel=0.002)


def steering(C):
    """Volant : jante gainée, branches, coussin d'avertisseur, écusson."""
    lean = RX(math.radians(-24))
    W = Mec("steering", origin=tuple(C.hub), rotation=(math.radians(-24), 0, 0))
    W.alias = ALIAS
    kind, put = C.st["volant"], place(C.hub, lean)
    sport = kind == "sport"
    skin_ = "cuir_volant" if sport or C.st["motif"] == 6 else "plastique_int"
    radius, tube, seg, sub = 0.178, 0.0150, 96, 16
    verts, faces = [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        grip = sum(math.exp(-((math.degrees(a) - g + 180) % 360 - 180) ** 2 / 90.0) for g in ((28, 152) if sport else ()))
        for j in range(sub):
            f = 2 * math.pi * j / sub
            t = tube * (1 + 0.16 * grip) * (1 - (0.0 if sport or math.cos(f) > -0.2 else 0.07 * (i % 2)))      # crans pour les doigts
            r = radius + t * math.cos(f) * 0.96
            verts.append(tuple(put(r * math.cos(a), r * math.sin(a), t * math.sin(f) * 1.05)))
    for i in range(seg):
        for j in range(sub):
            n, m = (i + 1) % seg, (j + 1) % sub
            faces.append([i * sub + j, n * sub + j, n * sub + m, i * sub + m])
    W.add(verts, faces, skin_)
    if skin_ == "cuir_volant":                   # couture du côté du moyeu
        for i in range(110):
            a = 2 * math.pi * i / 110
            r = radius - tube * 0.965
            W.box(put(r * math.cos(a), r * math.sin(a), 0.0), (0.0012, 0.0066, 0.0016), "plastique_rouge" if C.name in ("coupe", "tempesta") else "plastique_gris",
                  rot=lean @ RY(-a) @ RX(math.radians(28)))
    angles = {"deux": (-10, 190), "trois": (8, 172, 270), "sport": (8, 172, 270), "quatre": (14, 166, 232, 308)}[kind]
    for angle in angles:
        u = Vector((math.cos(math.radians(angle)), math.sin(math.radians(angle))))
        line = [put(u.x * r, u.y * r, h) for r, h in ((0.030, -0.011), (0.080, -0.009), (0.125, -0.005), (0.170, -0.001))]
        if sport:
            W.sweep(line, [0.030, 0.021, 0.0165, 0.0150, 0.0190], "alu_fin", sides=18, flat=0.16, up=lean @ Vector((0, -1, 0)), n=7)
            for r, s in ((0.088, 0.0085), (0.111, 0.0068), (0.131, 0.0052)):
                W.lathe(put(u.x * r, u.y * r, -0.0045), [(s, 0.0), (s, 0.0012), (0.0, 0.0012)], "ombre", seg=20, rot=lean @ RX(math.pi / 2))
        else:
            wide = {"deux": 1.45, "trois": 1.0, "quatre": 0.82}[kind]
            W.sweep(line, [0.034 * wide, 0.027 * wide, 0.021 * wide, 0.019 * wide, 0.022 * wide], skin_, sides=20, flat=0.34 / wide, up=lean @ Vector((0, -1, 0)), n=8)
    pad = {"deux": rounded(0.215, 0.088, 0.034, 8, cy=-0.010), "trois": rounded(0.128, 0.112, 0.040, 8, cy=-0.004), "quatre": rounded(0.172, 0.118, 0.028, 8, cy=-0.006),
           "sport": [(0.047 * math.cos(a), 0.047 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 41)[:-1]]}[kind]
    W.slab(pad, -0.024, 0.0175, "planche" if not sport else "cuir_volant", put, bevel=0.0085, seg=4)
    axis = lean @ RX(math.pi / 2)
    if sport:
        for i in range(6):
            a = math.radians(30 + 60 * i)
            W.lathe(put(0.0395 * math.cos(a), 0.0395 * math.sin(a), 0.0120), [(0.0036, 0.0), (0.0036, 0.0040), (0.0024, 0.0040), (0.0, 0.0026)], "acier", seg=6, rot=axis)
    else:
        for s in (-1, 1) if kind != "trois" else ():
            W.label(put(s * 0.062, -0.012, 0.0172), lean @ Vector((0, -1, 0)), lean @ Vector((0, 0, 1)), 0.0150, "klaxon", "cadran")
    W.lathe(put(0, 0, 0.0172), [(0.0195, 0.0), (0.0195, 0.0018), (0.0180, 0.0030), (0.0162, 0.0024), (0.0, 0.0024)], "chrome", seg=36, rot=axis)
    W.lathe(put(0, 0, 0.0172), [(0.0160, 0.0024), (0.0160, 0.0028), (0.0, 0.0030)], "plastique_bleu" if C.name in ("berline", "sechs", "moineau") else "plastique_lisse", seg=32, rot=axis)
    W.text(C.name[0].upper(), put(0, 0, 0.0204), 0.0205, lean @ Vector((1, 0, 0)), lean @ Vector((0, 0, 1)), "lettres", depth=0.0007)
    return W


def card(C, side):
    """Garniture d'une portière avant : rouleau, tissu, accoudoir, bac, haut-parleur, manivelle ou lève-vitre."""
    k, st = C.k, C.st
    P = Mec("card_l" if side < 0 else "card_r")
    P.alias = ALIAS
    yh = k["handle"][0]
    ya = yh + 0.36
    za = C.belt(ya) - 0.215
    xa = C.half(ya, za) - 0.085
    y0, y1 = k["door_rear"][0] + 0.055, k["door_front"][0] - 0.075
    at = lambda y, z, l: (side * (C.half(y, z) - 0.071 - l), y, z)
    flip = side > 0
    under = lambda y: C.belt(y) - 0.058
    line = lambda lo, hi: (lambda y, v, l: at(y, lo(y) + (hi(y) - lo(y)) * v, l))
    skin(P, y0, y1, 0.0, 1.0, line(lambda y: under(y) - 0.040, under), 0.0100, "planche", nu=22, nv=6, flip=flip, edge=0.012)
    skin(P, y0 + 0.01, y1 - 0.01, 0.0, 1.0, line(lambda y: under(y) - 0.054, lambda y: under(y) - 0.042), 0.0055, st["decor"], nu=22, nv=4, flip=flip, edge=0.003)
    skin(P, y0 + 0.02, y1 - 0.05, 0.0, 1.0, line(lambda y: za + 0.030, lambda y: under(y) - 0.062), 0.0085, "tissu", nu=24, nv=10, flip=flip, edge=0.010)
    skin(P, y0 + 0.01, y1 - 0.01, 0.0, 1.0, line(lambda y: 0.325, lambda y: za + 0.018), 0.0050, "garni", nu=24, nv=12, flip=flip, edge=0.006)
    # accoudoir et bac, autour de ceux du modèle simple
    H.cushion(P, (side * (xa - 0.018), ya - 0.03, za + 0.001), (0.070, 0.42, 0.056), "garni", power=0.38, nu=28, nv=14)
    P.box((side * (xa - 0.020), ya + 0.060, za + 0.0285), (0.032, 0.110, 0.004), "ombre", bevel=0.0015, segments=1)
    P.box((side * (xa - 0.007), ya - 0.02, 0.385), (0.052, 0.47, 0.100), "garni", bevel=0.014, segments=3)
    P.box((side * (xa - 0.008), ya - 0.02, 0.4345), (0.034, 0.445, 0.004), "ombre", bevel=0.001, segments=1)
    P.box((side * (xa - 0.034), ya - 0.02, 0.432), (0.004, 0.46, 0.010), "plastique_int", bevel=0.0015, segments=1)
    inward = RY(-side * math.pi / 2)             # axe z des pièces tournées -> vers l'intérieur
    # haut-parleur en bas à l'avant
    ys, zs = y1 - 0.115, 0.500
    q = Vector(at(ys, zs, 0.004))
    P.lathe(q, [(0.0740, -0.004), (0.0740, 0.0080), (0.0710, 0.0115), (0.0660, 0.0100), (0.0640, 0.0060)], "plastique_int", seg=44, rot=inward)
    P.label(q + Vector((-side * 0.0068, 0, 0)), (-side, 0, 0), (0, 0, 1), 0.133, "hp", "cadran")
    # poignée d'ouverture dans sa cuvette
    q = Vector((side * (xa + 0.002), ya - 0.215, za + 0.075))
    cup = lambda a, b, h: q + Vector((-side * h, side * a, b))
    frame(P, cup, 0.118, 0.048, 0.006, "plastique_int", r=0.010, front=0.0130, back=0.0, deep=0.0050)
    P.slab(rounded(0.106, 0.036, 0.006), 0.0040, 0.0052, "ombre", cup)
    P.box(q + Vector((-side * 0.0135, 0, 0.003)), (0.0070, 0.088, 0.0190), "chrome", bevel=0.0028)
    pivot = Vector((side * (xa + 0.004), ya + 0.02, za + 0.075))
    if st["manivelle"]:
        P.lathe(pivot, [(0.0270, 0.0), (0.0270, 0.0130), (0.0245, 0.0150), (0.0180, 0.0155), (0.0170, 0.0240), (0.0150, 0.0265), (0.0, 0.0265)], "plastique_int", seg=32, rot=inward)
        a, d = pivot + Vector((-side * 0.0215, 0.004, 0.0)), pivot + Vector((-side * 0.0245, -0.078, -0.022))
        P.sweep([a, a.lerp(d, 0.5) + Vector((-side * 0.003, 0, 0)), d], [0.0125, 0.0100, 0.0090], "plastique_lisse", sides=14, flat=0.42, up=(1, 0, 0), n=6)
        P.lathe(d, [(0.0085, 0.0), (0.0125, 0.0040), (0.0130, 0.0190), (0.0110, 0.0240), (0.0, 0.0245)], "plastique_int", seg=24, rot=inward)
    else:
        P.slab(rounded(0.110, 0.050, 0.008), 0.0, 0.016, "plastique_int", lambda a, b, h: pivot + Vector((-side * h, side * a, b)), bevel=0.003)
        for i in (-1, 1):
            P.box(pivot + Vector((-side * 0.0185, i * 0.024, 0)), (0.0080, 0.034, 0.026), "plastique_lisse", bevel=0.0026, rot=RY(math.radians(6 * i)))
    # bouton de verrouillage
    yb = k["door_rear"][0] + 0.095
    P.lathe((side * (C.half(yb, C.belt(yb)) - 0.052), yb, C.belt(yb) - 0.030), [(0.0062, 0.0), (0.0062, 0.030), (0.0048, 0.036), (0.0, 0.0365)], "plastique_lisse", seg=16)
    return P


def build(name, out, quick):
    t0 = time.time()
    D.bpy.ops.wm.read_factory_settings(use_empty=True)
    C = Cabin(name)
    I = Mec("interior")
    I.alias = ALIAS
    for work in (floor_and_tunnel, dashboard, cluster, column, console, levers, pedals, seats, ceiling):
        t1 = time.time()
        work(I, C)
        print("  %s %.1f s" % (work.__name__, time.time() - t1), flush=True)
    t1 = time.time()
    others = (steering(C), card(C, -1), card(C, 1))
    print("  volant et portieres %.1f s" % (time.time() - t1), flush=True)
    objects = [p.build() for p in (I, *others)]
    print("  assemblage %.1f s" % (time.time() - t1), flush=True)
    if not quick:
        D.bake(objects, samples=20, distance=0.35)
    path = os.path.join(out, name + ".glb")
    D.export(objects, path)
    print(name, {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objects}, "%.1f Mo, %.0f s" % (os.path.getsize(path) / 1e6, time.time() - t0), flush=True)
    st = C.st
    return {"couleurs": {"planche": st["top"], "planche_bas": st["low"], "garni": st["garni"], "moquette": st["sol"]}, "motif": st["motif"], "a": st["a"], "b": st["b"], "lueur": st["lueur"]}


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("project")
    p.add_argument("--only", default="")
    p.add_argument("--quick", action="store_true")
    o = p.parse_args()
    cars = os.path.join(o.project, "assets", "cars")
    folder = os.path.join(cars, "cabine")
    os.makedirs(folder, exist_ok=True)
    book = os.path.join(folder, "cabine.json")
    info = json.load(open(book)) if os.path.exists(book) else {}
    for n in o.only.split(",") if o.only else STYLES:
        info[n] = build(n, folder, o.quick)
        json.dump(info, open(book, "w"), indent=0, sort_keys=True)
    D.write_palette(os.path.join(cars, "meca", "palette.json"))
