"""Compartiments moteur détaillés, chargés par le jeu seulement capot ouvert (car_detail.gd).

Chaque famille a son moteur : quatre cylindres en travers (carburateur, injection, diesel), en long,
six en ligne, à plat. Les pièces gardent les noms et l'origine de celles de make_cars.py.

Usage : python3 moteurs.py <dossier du projet> [--only a,b] [--quick]
"""
import json
import math
import os
import random
import sys
import warnings

warnings.filterwarnings("ignore")

import bpy  # doit être importé avant bmesh
import numpy as np
from mathutils import Matrix, Vector

import detail
from detail import RX, RY, RZ, Gabarit, Mec, hull, rounded, smooth
from habitacle import bay_front

# kind : famille de moteur ; cover : cache-culbuteurs ; feed : alimentation ; colors : couleurs propres (palette)
STYLES = {
    "citadine": dict(kind="travers", cover="tole", feed="carbu", text="", colors={"cache": (0.030, 0.032, 0.036)}, block="fonte"),
    "berline": dict(kind="travers", cover="fonte", feed="injection", text="CASTEL", colors={"cache": (0.33, 0.33, 0.33)}, block="fonte"),
    "griffe": dict(kind="travers", cover="double", feed="injection", text="16 SOUPAPES", colors={"cache": (0.32, 0.020, 0.014)}, block="fonte_peinte"),
    "kompakt": dict(kind="travers", cover="tole", feed="mecanique", text="", colors={"cache": (0.016, 0.016, 0.017)}, block="fonte"),
    "moineau": dict(kind="travers", cover="double", feed="injection", text="TURBO", colors={"cache": (0.33, 0.33, 0.34)}, block="fonte_peinte", small=True),
    "tempesta": dict(kind="travers", cover="double", feed="injection", text="VALTIERI", colors={"cache": (0.36, 0.014, 0.010)}, block="fonte"),
    "fourgon": dict(kind="travers", cover="diesel", feed="diesel", text="DIESEL", colors={"cache": (0.30, 0.30, 0.30)}, block="fonte"),
    "coupe": dict(kind="long", cover="double", feed="injection", text="TURBO 16S", colors={"cache": (0.020, 0.021, 0.024)}, block="fonte"),
    "tsubame": dict(kind="long", cover="double", feed="injection", text="16 VALVE", colors={"cache": (0.30, 0.30, 0.31)}, block="fonte_peinte"),
    "levant": dict(kind="long", cover="double", feed="injection", text="MIZORA", colors={"cache": (0.55, 0.55, 0.55)}, block="fonte_peinte"),
    "sechs": dict(kind="six", cover="fonte", feed="injection", text="HARTMANN", colors={"cache": (0.30, 0.30, 0.31)}, block="fonte"),
    "kaze": dict(kind="six", cover="double", feed="injection", text="TWIN TURBO", colors={"cache": (0.13, 0.13, 0.14)}, block="fonte_peinte"),
    "zenith": dict(kind="six", cover="double", feed="injection", text="24 SOUPAPES", colors={"cache": (0.26, 0.012, 0.010)}, block="fonte_peinte"),
    "pivert": dict(kind="travers", cover="double", feed="injection", text="", colors={"cache": (0.030, 0.031, 0.033)}, block="alu", count=4, lid="1.3 TURBO", small=True, factory=True),
    "raiju": dict(kind="travers", cover="double", feed="injection", text="", colors={"cache": (0.33, 0.33, 0.335)}, block="alu", count=3, lid="1.6 TURBO", factory=True),
    "levant2": dict(kind="plat", cover="plat", feed="injection", text="MIZORA", colors={"cache": (0.055, 0.056, 0.060)}, block="alu"),
    "rallye": dict(kind="plat", cover="plat", feed="injection", text="KITA", colors={"cache": (0.20, 0.20, 0.205)}, block="alu"),
}


class Rep:
    """Repère moteur : u le long du vilebrequin (poulies côté +), v en travers, w vers le haut."""

    def __init__(self, part, origin, lengthwise, side=1):
        self.part, self.o, self.long = part, Vector(origin), lengthwise
        self.r = RZ(math.radians(90)) if lengthwise else Matrix.Identity(3)
        self.side = side

    def on(self, part):
        return Rep(part, self.o, self.long, self.side)

    def at(self, u, v, w):
        return self.o + self.r @ Vector((u, v * self.side, w))

    def way(self, u, v, w):
        return self.r @ Vector((u, v * self.side, w))

    def rot(self, m=None):
        return self.r @ m if m is not None else self.r

    def box(self, u, v, w, su, sv, sw, mat, bevel=0.0, rot=None, segments=2):
        self.part.box(self.at(u, v, w), (su, sv, sw), mat, bevel=bevel, rot=self.rot(rot), segments=segments)

    def lathe(self, u, v, w, profile, mat, axis="z", seg=24, rot=None, caps=True):
        self.part.lathe(self.at(u, v, w), profile, mat, axis=axis, seg=seg, rot=self.rot(rot), caps=caps)

    def slab_u(self, outline, u0, u1, mat, bevel=0.0):
        """Plaque perpendiculaire au vilebrequin : contour (v, w), de u0 à u1 (u1 = face visible)."""
        self.part.slab(outline, u0, u1, mat, lambda a, b, h: self.at(h, a, b), bevel=bevel)

    def slab_w(self, outline, w0, w1, mat, bevel=0.0):
        """Plaque horizontale : contour (u, v), de w0 à w1 (w1 = dessus)."""
        self.part.slab(outline, w0, w1, mat, lambda a, b, h: self.at(a, b, h), bevel=bevel)

    def slab_v(self, outline, v0, v1, mat, bevel=0.0):
        """Plaque verticale en long : contour (u, w), de v0 à v1."""
        self.part.slab(outline, v0, v1, mat, lambda a, b, h: self.at(a, h, b), bevel=bevel)

    def pts(self, points):
        return [self.at(*p) for p in points]

    def bolt(self, u, v, w, way=(0, 0, 1), radius=0.006, mat="zinc_jaune", height=0.005):
        self.part.bolt(self.at(u, v, w), self.way(*way), radius, height, mat)


# ---------------------------------------------------------------------------
# Tôlerie du compartiment, accessoires fixés à la caisse
# ---------------------------------------------------------------------------
class Bay:
    """Cotes du compartiment d'une voiture."""

    def __init__(self, car, style):
        c, k, b = car.c, car.k, car.b
        self.car, self.c, self.k, self.b, self.s = car, c, k, b, style
        self.yc = c["windshield"]["base"][0] + 0.060
        self.half = c["track"] / 2 - c["tire_w"] / 2 - 0.052
        self.yf = bay_front(car, self.half)
        self.floor = 0.235
        self.mid = (self.yc + self.yf) / 2
        self.ay = b.axles[0]
        self.zc = self.roof(self.yc) + 0.010
        self.front = self.roof(self.yf - 0.04)
        self.lamp = [q[1] for q in k["headlight"]]

    def roof(self, y):
        return self.b.skin_z(0.0, y) - 0.045

    def wing(self, y, x=None):
        return self.b.skin_z(self.half + 0.06 if x is None else x, y) - 0.045


def build_bay(g):
    p = Mec("bay")
    yc, yf, half, floor = g.yc, g.yf, g.half, g.floor
    ay = g.ay
    # Joues d'aile : tôle emboutie, longeron en saillie, nervures, découpe derrière l'optique
    n, m = 44, 18
    ys = np.linspace(yc - 0.03, yf + 0.05, n)
    lamp_y = g.b.skin_y(half, sum(g.lamp) / len(g.lamp)) - 0.215
    top = [g.wing(y) for y in ys]
    towers = []
    for way in (1, -1):
        rows = []
        for i, y in enumerate(ys):
            row = []
            for j in range(m):
                z = floor + (top[i] - floor) * j / (m - 1)
                t = max(0.0, min(1.0, (0.43 - z) / 0.03))
                rail = 0.060 * t * t * (3 - 2 * t)                       # longeron
                rib = 0.0
                for y0 in (ay - 0.30, ay + 0.24):                        # nervures embouties
                    e = max(abs(y - y0) - 0.028, 0.0) + max(abs(z - (top[i] - 0.13)) - 0.055, 0.0)
                    rib += 0.007 * max(0.0, 1.0 - e / 0.014)
                step = 0.012 * max(0.0, min(1.0, (z - top[i] + 0.055) / 0.02))
                row.append((way * (half - rail - rib + step), y, z))
            rows.append(row)
        keep = Mec("k")
        hole = [[ys[i] > lamp_y and min(g.lamp) - 0.030 < rows[i][j][2] < max(g.lamp) + 0.030 for j in range(m)] for i in range(n)]
        verts = [q for r in rows for q in r]
        faces = []
        for i in range(n - 1):
            for j in range(m - 1):
                if hole[i][j] and hole[i + 1][j + 1]:
                    continue
                f = [i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1]
                faces.append(f if way > 0 else f[::-1])
        p.add(verts, [f[::-1] for f in faces], "tole")
        # dessus d'aile, avec sa gouttière et ses vis de fixation
        ledge = []
        for i, y in enumerate(ys):
            z = top[i]
            xo = max(half + 0.015, g.car.half(y, min(0.72, z)) - 0.05)
            x0 = half + 0.012
            ledge.append([(way * x0, y, z), (way * (x0 + 0.006), y, z + 0.004), (way * (x0 + (xo - x0) * 0.55), y, z + 0.004),
                          (way * (x0 + (xo - x0) * 0.62), y, z - 0.004), (way * (xo - 0.004), y, z - 0.004), (way * xo, y, z)])
        p.grid(ledge, "tole", flip=way < 0)
        for t in (0.08, 0.30, 0.52, 0.74, 0.93):
            i = int(t * (n - 1))
            xo = max(half + 0.015, g.car.half(ys[i], min(0.72, top[i])) - 0.05)
            p.bolt((way * (half + 0.012 + (xo - half) * 0.25), ys[i], top[i] + 0.004), (0, 0, 1), 0.0075, 0.007, "zinc_jaune")
        # cordon de mastic le long de l'arête et points de soudure
        line = [(way * (half + 0.004), ys[i], top[i] - 0.004 + 0.0012 * math.sin(i * 2.7)) for i in range(0, n, 1)]
        p.sweep(line, [0.0042 + 0.0012 * math.sin(i * 1.7) for i in range(16)], "mastic", sides=6, n=1)
        for i in range(3, n - 3, 2):
            p.lathe((way * (half + 0.010), ys[i], top[i] - 0.020), [(0.0046, 0.0), (0.0040, 0.0008), (0.0026, 0.0003)], "tole", axis="x", seg=8,
                    rot=RZ(math.pi) if way > 0 else None)
        # chapelle d'amortisseur : cône embouti, coupelle, trois goujons
        zt = min(g.roof(ay), g.b.skin_z(half - 0.02, ay)) - 0.030
        tx = way * (half - 0.034)
        towers.append((tx, ay, zt))
        p.lathe((tx, ay, zt), [(0.170, -0.30), (0.150, -0.17), (0.133, -0.075), (0.124, -0.026), (0.114, -0.007), (0.100, 0.0), (0.066, 0.0), (0.060, 0.007), (0.050, 0.007)],
                "tole", seg=40, caps=False)
        p.torus((tx, ay, zt - 0.080), 0.136, 0.0050, "mastic", seg=40, sub=6)
        p.lathe((tx, ay, zt + 0.002), [(0.056, 0.0), (0.056, 0.006), (0.050, 0.013), (0.030, 0.017), (0.024, 0.017)], "durite", seg=28)
        p.lathe((tx, ay, zt + 0.016), [(0.022, 0.0), (0.022, 0.004), (0.0125, 0.005), (0.0125, 0.014)], "zinc_jaune", seg=6)
        p.lathe((tx, ay, zt + 0.026), [(0.0065, 0.0), (0.0065, 0.016), (0.005, 0.018)], "acier", seg=10)
        for q in range(3):
            a = 2 * math.pi * q / 3 + 0.5
            at = (tx + math.cos(a) * 0.084, ay + math.sin(a) * 0.084, zt)
            p.bolt(at, (0, 0, 1), 0.0085, 0.008, "zinc_jaune")
            p.lathe((at[0], at[1], zt + 0.007), [(0.0042, 0.0), (0.0042, 0.012), (0.0032, 0.013)], "zinc_jaune", seg=8)
    # Tablier : tôle, isolant piqué, agrafes, traversées
    nx, nz = 26, 10
    wall = [[(x, yc + 0.010 * math.exp(-((z - 0.50) / 0.03) ** 2), z) for z in np.linspace(floor, g.zc, nz)] for x in np.linspace(-half, half, nx)]
    p.grid(wall, "tole", flip=False)
    z0, z1 = 0.38, g.zc - 0.045
    pad = []
    for x in np.linspace(-half + 0.26, half - 0.30, 30):
        col = []
        for z in np.linspace(z0, z1, 14):
            e = min(1.0, min(abs(x + half - 0.26), abs(half - 0.30 - x), z - z0, z1 - z) / 0.022)
            col.append((x, yc + 0.004 + 0.024 * math.sqrt(max(e, 0.0)) + 0.002 * math.sin(x * 31) * math.sin(z * 27), z))
        pad.append(col)
    p.grid(pad, "isolant")
    for x in np.linspace(-half + 0.32, half - 0.36, 5):
        for z in (z0 + 0.05, z1 - 0.035):
            p.lathe((x, yc + 0.026, z), [(0.013, 0.0), (0.012, 0.003), (0.004, 0.0045)], "plastique_lisse", axis="y", seg=14)
    # caniveau d'auvent et joint de capot
    p.box((0, yc - 0.012, g.zc + 0.004), (half * 2, 0.050, 0.010), "tole", bevel=0.003)
    p.sweep([(x, yc + 0.012, g.zc + 0.012) for x in np.linspace(-half + 0.02, half - 0.02, 12)], 0.0085, "durite", sides=8, n=1)
    # Fond : traverse, protections, longerons ; rien ne reste vide sous le moteur
    p.box((0, (yc + yf) / 2, floor - 0.012), (half * 2, yf - yc + 0.10, 0.010), "ombre")
    p.box((0, ay - 0.02, floor + 0.025), (half * 2 - 0.10, 0.130, 0.050), "acier_noir", bevel=0.012)
    p.lathe((0.02, ay - 0.10, floor + 0.075), [(0.021, -0.30), (0.021, 0.30)], "alu", axis="x", seg=14)
    for way in (1, -1):
        p.sweep([(way * 0.30, ay - 0.10, floor + 0.075), (way * 0.38, ay - 0.10, floor + 0.075), (way * 0.47, ay - 0.09, floor + 0.07)],
                [0.030, 0.026, 0.031, 0.024, 0.029, 0.022, 0.026, 0.012], "durite", sides=14, n=6)
    # Traverse avant : caisson, serrure, butées, béquille, étiquettes
    xl = g.k["headlight"][0][0] - 0.02
    zx = min(g.front - 0.020, g.b.skin_z(xl, yf + 0.03) - 0.055)
    beam = [(-0.026, -0.022), (-0.030, -0.004), (-0.026, 0.018), (-0.016, 0.0225), (0.016, 0.0225), (0.026, 0.018), (0.028, -0.022)]
    p.grid([[(x, yf + 0.030 + a, zx + b) for a, b in beam] for x in np.linspace(-xl, xl, 24)], "tole", flip=True)
    p.box((0, yf + 0.030, floor + 0.05), (half * 2, 0.055, 0.075), "tole", bevel=0.008)
    yh = g.b.skin_y(g.k["indicator"], (g.k["headlight"][0][1] + g.k["headlight"][1][1]) / 2) - 0.125
    for way in (1, -1):
        end = (way * half, yh, min(g.front, g.b.skin_z(half, yh) - 0.05))
        p.sweep([(way * (xl - 0.03), yf + 0.025, zx), (way * (xl + 0.05), yf + 0.01, zx), end], 0.020, "tole", sides=8, flat=0.7)
        p.lathe((way * (xl - 0.055), yf + 0.030, zx + 0.022), [(0.013, 0.0), (0.013, 0.006), (0.010, 0.016), (0.006, 0.018)], "durite", seg=16)
        p.bolt((way * (xl - 0.10), yf + 0.022, zx + 0.022), (0, 0, 1), 0.0075, 0.006)
    p.box((0, yf + 0.030, zx + 0.030), (0.070, 0.046, 0.014), "zinc_jaune", bevel=0.003)
    p.box((0, yf + 0.030, zx + 0.040), (0.014, 0.030, 0.012), "acier", bevel=0.003)
    p.sweep([(-0.020, yf + 0.016, zx + 0.040), (0.020, yf + 0.016, zx + 0.040)], 0.0045, "acier", sides=8, n=1)
    for way in (1, -1):
        p.bolt((way * 0.045, yf + 0.030, zx + 0.022), (0, 0, 1), 0.007, 0.006)
    p.sweep([(-0.03, yf + 0.020, zx + 0.034), (-0.12, yf + 0.004, zx + 0.030), (-xl + 0.03, yf - 0.006, zx + 0.022), (-half + 0.03, yf - 0.12, zx + 0.03),
             (-half + 0.022, g.mid, top[n // 2] - 0.030), (-half + 0.030, yc + 0.02, g.zc - 0.10)], 0.0028, "fil_noir", sides=6)
    rod = [(xl - 0.08, yf + 0.004, zx + 0.030), (xl - 0.20, yf + 0.002, zx + 0.032), (-xl + 0.18, yf + 0.002, zx + 0.032), (-xl + 0.165, yf + 0.012, zx + 0.032)]
    p.sweep(rod, 0.0042, "acier_noir", sides=8, n=3)
    p.label((0.19, yf + 0.030, zx + 0.0228), (0, 0, 1), (0, 1, 0), 0.092, "ventilateur")
    p.label((-0.17, yf + 0.030, zx + 0.0228), (0, 0, 1), (0, 1, 0), 0.080, "allumage")
    sb = brakes(p, g)
    boxes(p, g, top, ys)
    looms(p, g, towers, sb, zx, xl)
    return p, towers


def brakes(p, g):
    """Servofrein, maître-cylindre, bocal, tubes de frein."""
    yc, half = g.yc, g.half
    sx = -(half - 0.150)
    zb = min(g.zc - 0.125, g.front + 0.02)
    big = g.s["kind"] == "six"
    mat = "zinc_jaune" if g.s["kind"] in ("travers", "plat") and g.s["feed"] != "diesel" else "acier_noir"
    p.lathe((sx, yc + 0.028, zb), [(0.100, 0.0), (0.104, 0.030), (0.114, 0.036), (0.1165, 0.040), (0.1165, 0.048), (0.112, 0.052), (0.106, 0.060), (0.090, 0.086),
                                  (0.052, 0.102), (0.044, 0.104), (0.040, 0.112)], mat, axis="y", seg=44)
    for a in range(8):
        t = 2 * math.pi * a / 8
        p.box((sx + math.cos(t) * 0.1165, yc + 0.072, zb + math.sin(t) * 0.1165), (0.010, 0.010, 0.004), mat, bevel=0.001, rot=RY(-t + math.pi / 2), segments=1)
    p.label((sx + 0.030, yc + 0.1235, zb + 0.030), (0, 1, 0.45), (0, -0.45, 1), 0.040, "code")
    my = yc + 0.145
    p.lathe((sx, my - 0.012, zb), [(0.030, 0.0), (0.030, 0.008), (0.021, 0.010), (0.021, 0.034), (0.019, 0.036), (0.019, 0.076), (0.021, 0.078), (0.021, 0.110), (0.015, 0.114), (0.015, 0.122)], "alu", axis="y", seg=24)
    for way in (-1, 1):
        p.bolt((sx + way * 0.034, my - 0.006, zb), (0, 1, 0), 0.0075, 0.008)
        p.box((sx + way * 0.030, my - 0.008, zb), (0.030, 0.010, 0.022), "alu", bevel=0.004)
    # bocal translucide à deux compartiments, niveau visible
    level = zb + 0.056
    r0 = len(p.verts)
    p.slab(rounded(0.062, 0.115, 0.016), 0.0, 0.050, "bac", lambda a, b, h: (sx + a, my + 0.045 + b, zb + 0.026 + h), bevel=0.010, seg=3)
    p.box((sx, my + 0.045, zb + 0.051), (0.0655, 0.1185, 0.004), "bac", bevel=0.0015, segments=1)
    fluid(p, r0, level, 2)
    for dy in (0.016, 0.074):
        p.lathe((sx, my + dy, zb + 0.012), [(0.011, 0.0), (0.011, 0.018)], "durite", seg=14)
    cap = (sx, my + 0.030, zb + 0.075)
    p.lathe(cap, [(0.024, 0.0), (0.024, 0.014), (0.022, 0.017), (0.008, 0.017)], "plastique_jaune", seg=20)
    ribs(p, cap, 0.0245, 0.002, 0.012, 20, "plastique_jaune")
    p.label((cap[0], cap[1], cap[2] + 0.0168), (0, 0, 1), (0, 1, 0), 0.030, "bouchon_frein")
    p.plug((sx, my + 0.030, zb + 0.102), (0, 0, 1), (0.014, 0.012, 0.018), "plastique_lisse", up=(0, 1, 0))
    p.sweep([(sx, my + 0.030, zb + 0.110), (sx + 0.01, my + 0.02, zb + 0.130), (sx + 0.06, yc + 0.06, zb + 0.125), (sx + 0.13, yc + 0.030, zb + 0.10)], 0.0028, "fil_noir", sides=6)
    # tubes de frein en acier : le long du tablier et du longeron
    for i, dy in enumerate((0.010, 0.028, 0.060, 0.080)):
        x0 = sx + 0.020
        p.lathe((x0, my + dy, zb - 0.002), [(0.0062, 0.0), (0.0062, 0.013), (0.004, 0.014)], "zinc_jaune", axis="x", seg=6)
        z = zb - 0.050 - i * 0.010
        x1 = half - 0.07 - i * 0.012 if i % 2 else -half + 0.045 + i * 0.006
        path = [(x0 + 0.012, my + dy, zb - 0.002), (x0 + 0.040 + i * 0.004, my + dy, zb - 0.006), (x0 + 0.050, my + dy - 0.03, zb - 0.030), (x0 + 0.045, yc + 0.034, z)]
        path += [(0.0, yc + 0.034, z - 0.02), (x1, yc + 0.036, z - 0.02)] if i % 2 else [(sx - 0.02, yc + 0.034, z - 0.03), (x1, yc + 0.050, z - 0.04)]
        path += [(math.copysign(half - 0.070, x1), yc + 0.16, 0.44 + i * 0.008), (math.copysign(half - 0.070, x1), g.ay, 0.44 + i * 0.008)]
        p.sweep(path, 0.0026, "zinc", sides=7, n=6)
    # dépression du servofrein
    return (sx + 0.055, yc + 0.108, zb + 0.050)


def ribs(p, center, radius, depth, height, count, mat):
    """Crans d'un bouchon."""
    for i in range(count):
        a = 2 * math.pi * i / count
        p.box((center[0] + math.cos(a) * radius, center[1] + math.sin(a) * radius, center[2] + height / 2 + 0.001), (depth, 0.0026, height), mat, rot=RZ(a))


def fluid(p, first, level, color):
    """Hauteur au-dessus du niveau de liquide, pour chaque sommet d'un bac translucide."""
    for i in range(first, len(p.verts)):
        p.uvs[i] = (color / 4.0, (p.verts[i][2] - level) * 4.0 + 0.5)


def boxes(p, g, top, ys):
    """Lave-glace, vase d'expansion, boîte à fusibles, relais, bobine ou filtre à gazole, plaque de la caisse."""
    yc, yf, half = g.yc, g.yf, g.half
    # réservoir de lave-glace, à l'avant gauche
    ex, wy = -(half - 0.090), yf - 0.155
    zt = min(g.roof(yf - 0.20), g.b.skin_z(-ex, yf - 0.20)) - 0.045
    r0 = len(p.verts)
    p.slab(rounded(0.110, 0.150, 0.026, cx=0.0), 0.0, 0.150, "bac", lambda a, b, h: (ex + a, wy + b, zt - 0.160 + h), bevel=0.016, seg=3)
    p.lathe((ex, wy + 0.025, zt - 0.012), [(0.030, 0.0), (0.024, 0.010), (0.024, 0.024)], "bac", seg=20, caps=False)
    fluid(p, r0, zt - 0.075, 1)
    cap = (ex, wy + 0.025, zt + 0.010)
    p.lathe(cap, [(0.029, 0.0), (0.029, 0.010), (0.026, 0.013), (0.008, 0.013)], "plastique_bleu", seg=24)
    ribs(p, cap, 0.0292, 0.002, 0.009, 24, "plastique_bleu")
    p.label((cap[0], cap[1], cap[2] + 0.0128), (0, 0, 1), (0, 1, 0), 0.036, "bouchon_glace")
    p.lathe((ex + 0.060, wy - 0.045, zt - 0.150), [(0.013, 0.0), (0.013, 0.040), (0.010, 0.044)], "plastique_lisse", seg=14)
    p.sweep([(ex + 0.062, wy - 0.045, zt - 0.106), (ex + 0.060, wy - 0.06, zt - 0.03), (ex + 0.03, wy - 0.20, zt - 0.010), (-half + 0.055, g.mid - 0.05, top[len(top) // 2] - 0.05),
             (-half + 0.09, yc + 0.05, g.zc - 0.03), (-0.20, yc + 0.045, g.zc - 0.010)], 0.0035, "durite", sides=7)
    # boîte à fusibles sur l'aile gauche, avec ses relais
    fy = min(yc + 0.330, g.ay - 0.175) if g.ay - 0.19 > yc + 0.20 else yc + 0.30
    i = int(np.argmin(np.abs(ys - fy)))
    fx, fz = -(half - 0.072), top[i] - 0.030
    if fy < yc + 0.29:
        fy = min(g.ay + 0.235, yf - 0.33)
        fz = min(g.wing(fy), g.roof(fy)) - 0.030
    p.slab(rounded(0.105, 0.150, 0.008), 0.0, 0.052, "plastique", lambda a, b, h: (fx + a, fy + b, fz - 0.070 + h), bevel=0.0)
    p.slab(rounded(0.111, 0.156, 0.010), 0.0, 0.026, "plastique_lisse", lambda a, b, h: (fx + a, fy + b, fz - 0.018 + h), bevel=0.006, seg=2)
    p.label((fx, fy, fz + 0.0082), (0, 0, 1), (1, 0, 0), 0.120, "fusibles", height=0.078)
    for dy in (-0.080, 0.080):
        p.box((fx, fy + dy, fz - 0.014), (0.020, 0.006, 0.024), "plastique_lisse", bevel=0.0015, segments=1)
    for q, mat in enumerate(("plastique", "plastique_gris", "plastique_bleu")):
        at = (-(half - 0.030), fy + 0.115 + q * 0.034, fz - 0.018)
        if at[1] < g.ay - 0.135 or at[1] > g.ay + 0.135:
            p.box(at, (0.028, 0.028, 0.034), mat, bevel=0.003)
            p.box((at[0], at[1], at[2] - 0.022), (0.026, 0.024, 0.012), "plastique", bevel=0.001, segments=1)
            p.box((at[0] - 0.012, at[1], at[2]), (0.006, 0.012, 0.020), "zinc", bevel=0.001, segments=1)
    # vase d'expansion sur l'aile droite (refroidissement en circuit fermé)
    vx = half - 0.085
    vy = yf - 0.170 if g.s["kind"] == "travers" else g.ay + 0.235
    vz = min(g.roof(vy), g.b.skin_z(vx, vy)) - 0.075
    r0 = len(p.verts)
    if g.s["kind"] == "travers":
        prof = [(0.020, -0.062), (0.044, -0.055), (0.058, -0.032), (0.0615, -0.003), (0.0655, -0.003), (0.0655, 0.003), (0.0615, 0.003), (0.058, 0.028), (0.044, 0.048), (0.026, 0.056), (0.026, 0.066)]
        p.lathe((vx, vy, vz), prof, "bac", seg=28)
    else:
        p.slab(rounded(0.105, 0.150, 0.022), 0.0, 0.105, "bac", lambda a, b, h: (vx + a, vy + b, vz - 0.055 + h), bevel=0.014, seg=3)
        p.lathe((vx, vy, vz + 0.048), [(0.026, 0.0), (0.026, 0.018)], "bac", seg=20)
    fluid(p, r0, vz - 0.004, 0)
    cap = (vx, vy, vz + 0.064)
    p.lathe(cap, [(0.030, 0.0), (0.030, 0.014), (0.026, 0.018), (0.008, 0.018)], "plastique_lisse", seg=24)
    ribs(p, cap, 0.0302, 0.003, 0.012, 16, "plastique_lisse")
    p.label((cap[0], cap[1], cap[2] + 0.0178), (0, 0, 1), (0, 1, 0), 0.040, "bouchon_eau")
    p.hose([(vx - 0.052, vy, vz + 0.030), (vx - 0.10, vy + 0.02, vz + 0.045), (vx - 0.16, yf - 0.06, vz + 0.02), (vx - 0.20, yf - 0.045, vz - 0.02)], 0.0065, "durite", sides=10)
    # bobine d'allumage ou filtre à gazole, sur le tablier à droite
    bx, by, bz = half - 0.300, yc + 0.062, g.zc - 0.105
    if g.s["feed"] == "diesel":
        p.lathe((bx, by + 0.012, bz - 0.055), [(0.012, -0.012), (0.034, -0.008), (0.040, 0.0), (0.040, 0.082), (0.043, 0.084), (0.043, 0.090), (0.036, 0.096)], "acier_noir", seg=28)
        p.lathe((bx, by + 0.012, bz + 0.040), [(0.042, 0.0), (0.042, 0.018), (0.020, 0.022), (0.016, 0.046), (0.022, 0.050), (0.020, 0.058)], "alu", seg=24)
        p.label((bx, by + 0.0535, bz - 0.015), (0, 1, 0), (0, 0, 1), 0.060, "filtre_huile")
        for dx in (-0.03, 0.03):
            p.hose([(bx + dx, by + 0.012, bz + 0.052), (bx + dx * 2.4, by + 0.04, bz + 0.060), (bx * 0.55 + dx, by + 0.14, bz + 0.03)], 0.0055, "durite", sides=9)
    else:
        p.lathe((bx, by, bz), [(0.026, -0.052), (0.0275, -0.048), (0.0275, 0.040), (0.0285, 0.044), (0.0285, 0.050), (0.026, 0.052)], "alu_fin", axis="x", seg=26)
        p.lathe((bx + 0.052, by, bz), [(0.025, 0.0), (0.023, 0.010), (0.011, 0.016), (0.010, 0.034), (0.007, 0.036)], "plastique_lisse", axis="x", seg=20)
        p.lathe((bx - 0.005, by, bz), [(0.0295, -0.012), (0.0295, 0.012)], "zinc", axis="x", seg=24)
        p.box((bx - 0.005, by - 0.022, bz - 0.012), (0.024, 0.036, 0.040), "zinc", bevel=0.002, segments=1)
        p.label((bx - 0.030, by + 0.020, bz + 0.0193), (0, 0.72, 0.70), (0, -0.70, 0.72), 0.036, "allumage")
        for dy in (-0.013, 0.013):
            p.lathe((bx + 0.060, by + dy, bz + 0.014), [(0.0035, 0.0), (0.0035, 0.010)], "laiton", seg=6)
        p.sweep([(bx + 0.060, by + 0.013, bz + 0.022), (bx + 0.03, by + 0.02, bz + 0.045), (bx - 0.10, yc + 0.045, g.zc - 0.050)], 0.0026, "fil_bleu", sides=6)
        p.sweep([(bx + 0.060, by - 0.013, bz + 0.022), (bx + 0.02, by, bz + 0.050), (bx - 0.10, yc + 0.040, g.zc - 0.045)], 0.0026, "fil_noir", sides=6)
    # moteur d'essuie-glace et plaque du constructeur
    ox = 0.10 if g.s["kind"] == "travers" else half - 0.20
    p.label((-0.02, yc + 0.0345, g.zc - 0.085), (0, 1, 0), (0, 0, 1), 0.105, "constructeur")
    j = int(0.62 * (len(ys) - 1))
    p.label((-half + 0.030, ys[j], top[j] + 0.0045), (0, 0, 1), (-1, 0, 0), 0.075, "pneus")
    j = int(0.30 * (len(ys) - 1))
    p.label((half - 0.004, ys[j] - 0.02, top[j] - 0.115), (-1, 0, 0), (0, 0, 1), 0.10, "moteur")


def looms(p, g, towers, sb, zx, xl):
    """Faisceaux le long des ailes, tresse de masse, câbles."""
    yc, yf, half = g.yc, g.yf, g.half
    for way in (1, -1):
        tx, ay, zt = towers[0] if way > 0 else towers[1]
        x = way * (half - 0.016)
        path = [(way * 0.15, yc + 0.036, g.zc - 0.025), (way * (half - 0.10), yc + 0.036, g.zc - 0.040), (x, yc + 0.09, g.wing(yc + 0.1) - 0.045),
                (x - way * 0.004, ay - 0.16, g.wing(ay - 0.16) - 0.050), (tx - way * 0.128, ay - 0.03, zt - 0.030), (tx - way * 0.124, ay + 0.05, zt - 0.034),
                (x, ay + 0.17, g.wing(ay + 0.17) - 0.055), (way * (half - 0.03), yf - 0.09, zx - 0.005), (way * xl, yf - 0.012, zx - 0.022), (way * 0.12, yf - 0.006, zx - 0.026)]
        p.loom(path, 0.0085 if way < 0 else 0.0070, clips=9)
        a = (way * (half - 0.05), yf - 0.045, zx - 0.02)
        p.sweep([a, (way * (half - 0.07), yf - 0.01, zx - 0.05), (way * (half - 0.11), yf + 0.03, zx - 0.07)], 0.005, "gaine", sides=8)
        p.plug((way * (half - 0.115), yf + 0.032, zx - 0.072), (way * -0.6, 0.8, -0.1), (0.026, 0.020, 0.030), "plastique")
    # deux faisceaux secondaires, posés sur le tablier
    p.sweep([(-0.32, yc + 0.040, g.zc - 0.055), (0.0, yc + 0.042, g.zc - 0.062), (0.34, yc + 0.040, g.zc - 0.060)], 0.0045, "fil_noir", sides=7)
    p.sweep([(half - 0.09, yc + 0.20, g.wing(yc + 0.2) - 0.02), (half - 0.12, yc + 0.27, g.wing(yc + 0.2) - 0.08), (0.24, yc + 0.32, 0.46)], [0.007, 0.0085, 0.007], "tresse", sides=8, flat=0.4)


# ---------------------------------------------------------------------------
# Moteurs en ligne
# ---------------------------------------------------------------------------
def inline_engine(g, count):
    """Bloc, culasse, distribution, alimentation, échappement ; rend les pièces attachées au moteur."""
    s, car = g.s, g.car
    lengthwise = s["kind"] in ("long", "six")
    pitch = 0.094 if not s.get("small") else 0.084
    L = pitch * count + 0.084
    round_filter = s["feed"] == "carbu"
    if lengthwise:
        oy = g.yc + 0.075 + L / 2
        head = min(g.roof(oy + L / 2 + 0.06), g.roof(oy - L / 2)) - (0.050 if s["cover"] == "double" else 0.055)
        origin, side = (0.0, oy, head), -1
        if count == 4:
            origin = (0.0, g.yc + 0.115 + L / 2, min(g.roof(g.yc + 0.115 + L + 0.05), g.roof(g.yc)) - 0.050)
    else:
        oy = (g.yc + g.yf) / 2 - 0.030
        head = min(g.roof(oy + 0.13), g.roof(oy)) - (0.118 if round_filter else 0.050)
        origin, side = (0.085, oy, head), 1
    e = Mec("engine")
    e.shake = 1.0
    f = Rep(e, origin, lengthwise, side)
    us = [-(count - 1) * pitch / 2 + i * pitch for i in range(count)]
    iron = s["block"]
    # --- bloc : fonte nervurée, bouchons de sablage, carter d'huile en tôle
    f.slab_w(rounded(L, 0.225, 0.020), -0.390, -0.185, iron, bevel=0.004)
    f.slab_w(rounded(L + 0.012, 0.245, 0.020), -0.200, -0.184, iron, bevel=0.003)
    f.slab_w(rounded(L + 0.010, 0.250, 0.022), -0.402, -0.388, iron, bevel=0.003)
    for v in (-1, 1):
        for i in range(count + 1):
            f.box(us[0] - pitch / 2 + i * pitch, v * 0.1145, -0.292, 0.011, 0.012, 0.180, iron, bevel=0.003, segments=1)
        for u in us:
            f.lathe(u, v * 0.1125, -0.280, [(0.021, 0.0), (0.0205, 0.0020), (0.017, 0.0024), (0.015, -0.0010)], "zinc_jaune", axis="y", seg=20, rot=None if v * side > 0 else RX(math.pi))
            f.box(u, v * 0.1145, -0.335, pitch * 0.94, 0.008, 0.010, iron, bevel=0.002, segments=1)
    f.slab_w(rounded(L * 0.95, 0.205, 0.030), -0.500, -0.412, "acier_noir")
    f.slab_w(rounded(L + 0.004, 0.246, 0.024), -0.412, -0.404, "acier_noir", bevel=0.002)
    for v in (-1, 1):
        for i in range(count * 2):
            f.bolt(-L / 2 + 0.03 + i * (L - 0.06) / (count * 2 - 1), v * 0.114, -0.404, (0, 0, 1), 0.0045, "zinc_jaune", 0.004)
    # --- culasse aluminium, joint, goujons
    f.box(0, 0, -0.181, L * 0.995, 0.218, 0.0035, "cuivre")
    f.slab_w(rounded(L * 0.985, 0.206, 0.014), -0.179, -0.088, "alu", bevel=0.004)
    for v in (-1, 1):
        for i, u in enumerate(us):
            f.box(u + pitch / 2 * (1 if i < count - 1 else 0.86), v * 0.1035, -0.134, 0.009, 0.008, 0.076, "alu", bevel=0.002, segments=1)
        f.box(0, v * 0.104, -0.096, L * 0.98, 0.008, 0.010, "alu", bevel=0.002, segments=1)
    f.box(0, 0, -0.0865, L * 0.975, 0.198, 0.0035, "durite")
    top = cover(f, s, us, L, pitch)
    timing(f, s, L, lengthwise, g)
    gearbox(f, L, lengthwise)
    # jauge, filtre à huile, sondes, patte de levage
    f.part.sweep(f.pts([(us[-1] - 0.02, 0.118, -0.36), (us[-1] - 0.018, 0.140, -0.22), (us[-1] - 0.010, 0.128, -0.07), (us[-1] - 0.008, 0.126, top + 0.012)]), 0.0042, "zinc_jaune", sides=8)
    ring = f.at(us[-1] - 0.008, 0.126, top + 0.028)
    e.torus(ring, 0.012, 0.0030, "plastique_jaune", axis="x", seg=18, sub=6)
    f.lathe(us[0] + 0.03, -0.118, -0.335, [(0.030, 0.0), (0.038, 0.006), (0.038, 0.082), (0.034, 0.090), (0.020, 0.091)], "plastique_jaune", axis="y", seg=26, rot=RX(math.pi) if side > 0 else None)
    f.box(-L / 2 + 0.004, 0.060, -0.075, 0.005, 0.036, 0.070, "zinc_jaune", bevel=0.002, segments=1)
    f.box(L / 2 - 0.030, -0.106, -0.090, 0.036, 0.005, 0.070, "zinc_jaune", bevel=0.002, segments=1)
    parts = {"engine": e}
    plugs = Mec("spark_plugs")
    plugs.shake = 1.0
    intake = {"carbu": carburettor, "injection": injection, "mecanique": injection, "diesel": diesel}[s["feed"]]
    throat = intake(g, f, s, us, L, pitch, top, plugs)
    exhaust(g, f, s, us, L, pitch, lengthwise)
    if s.get("lid"):
        coils(f.on(plugs), us, L)
        lid(f, s, L, top)
    elif s["feed"] != "diesel":
        ignition(g, f.on(plugs), s, us, L, top)
    parts["spark_plugs"] = plugs
    parts["alternator"] = alternator(g, f, s, L)
    parts["frame"] = (f, L, us, throat, top)
    return parts


def cover(f, s, us, L, pitch):
    """Cache-culbuteurs ; rend la hauteur de son sommet."""
    e, style, count = f.part, s["cover"], len(us)
    if style == "tole":
        # tôle emboutie : ceinture, dôme arrondi, trois écrous borgnes
        f.slab_w(rounded(L * 0.965, 0.178, 0.022), -0.085, -0.079, "cache", bevel=0.002)
        n, m = 26, 13
        rows = []
        for i in range(n):
            a = -1 + 2 * i / (n - 1)
            row = []
            for j in range(m):
                b = -1 + 2 * j / (m - 1)
                ea, eb = (1 - abs(a) ** 9), (1 - abs(b) ** 4.5)
                h = 0.058 * max(ea, 0.0) ** 0.42 * max(eb, 0.0) ** 0.42
                h += 0.004 * (abs(b) < 0.36) * (abs(a) < 0.90)
                row.append(f.at(a * L * 0.468, b * 0.080, -0.079 + h))
            rows.append(row)
        e.grid(rows, "cache", flip=f.side < 0)
        for u in np.linspace(-L * 0.34, L * 0.34, 3):
            f.lathe(u, 0.0, -0.018, [(0.0165, 0.0), (0.0165, 0.003), (0.0085, 0.004), (0.0085, 0.010), (0.006, 0.0145), (0.002, 0.016)], "chrome", seg=18)
        top, fv = -0.017, 0.0
        fu = L * 0.20
    elif style in ("fonte", "diesel"):
        f.slab_w(rounded(L * 0.965, 0.182, 0.020), -0.085, -0.074, "cache", bevel=0.002)
        f.slab_w(rounded(L * 0.935, 0.150, 0.030), -0.074, -0.024, "cache", bevel=0.012)
        for i in range(9 if count == 4 else 13):
            u = -L * 0.40 + i * L * 0.80 / (8 if count == 4 else 12)
            if style == "fonte" and abs(u) < L * 0.22:
                continue
            f.box(u, 0.0, -0.0245, 0.0075, 0.112, 0.009, "cache", bevel=0.002, segments=1)
        for v in (-1, 1):
            for i in range(count + 1):
                f.bolt(-L * 0.44 + i * L * 0.88 / count, v * 0.083, -0.074, (0, 0, 1), 0.0055, "zinc_jaune", 0.006)
        if s["text"]:
            f.box(0, 0.0, -0.0235, L * 0.42, 0.052, 0.004, "cache", bevel=0.0015, segments=1)
            right = f.way(1, 0, 0) if not f.long else Vector((1, 0, 0))
            e.text(s["text"], f.at(0, 0, -0.0205), 0.030, *facing(f), space=1.02)
        top, fv, fu = -0.020, 0.0, L * 0.33
    else:
        # double arbre : deux berceaux, vallée des bougies fermée par une plaque
        f.slab_w(rounded(L * 0.965, 0.200, 0.016), -0.085, -0.075, "cache", bevel=0.002)
        for v in (-0.057, 0.057):
            prof = []
            for i in range(26):
                a = -1 + 2 * i / 25
                row = []
                for j in range(13):
                    t = math.pi * j / 12
                    h = max(1 - abs(a) ** 14, 0.0) ** 0.5
                    row.append(f.at(a * L * 0.470, v + math.cos(t) * 0.040 * (0.88 + 0.12 * h), -0.076 + (abs(math.sin(t)) ** 0.62) * 0.062 * h))
                prof.append(row)
            e.grid(prof, "cache", flip=f.side > 0)
            for i in range(count - 1):
                f.box(us[i] + pitch / 2, v, -0.0190, 0.007, 0.050, 0.006, "cache", bevel=0.002, segments=1)
            for i in range(count + 1):
                f.bolt(-L * 0.445 + i * L * 0.89 / count, v * 1.70, -0.075, (0, 0, 1), 0.0050, "acier", 0.006)
        f.slab_w(rounded(L * 0.86, 0.040, 0.008), -0.076, -0.044, "plastique", bevel=0.003)
        for u in np.linspace(-L * 0.39, L * 0.39, 4):
            f.bolt(u, 0.0, -0.044, (0, 0, 1), 0.0050, "acier", 0.004)
        if s["text"]:
            e.text(s["text"], f.at(0, 0, -0.0435), 0.027, *facing(f), space=1.05)
        top, fv, fu = -0.014, 0.057, L * 0.30
    # bouchon de remplissage d'huile
    f.lathe(fu, fv, top - 0.006, [(0.024, 0.0), (0.024, 0.006), (0.020, 0.007)], "cache", seg=22)
    cap = f.at(fu, fv, top + 0.001)
    e.lathe(cap, [(0.0265, 0.0), (0.0265, 0.012), (0.0235, 0.015), (0.006, 0.015)], "plastique_lisse", seg=22)
    ribs(e, cap, 0.0268, 0.003, 0.011, 14, "plastique_lisse")
    e.label((cap.x, cap.y, cap.z + 0.0148), (0, 0, 1), (0, 1, 0), 0.036, "bouchon_huile")
    # reniflard
    e.hose(f.pts([(-L * 0.36, -0.045, top - 0.006), (-L * 0.37, -0.085, top + 0.012), (-L * 0.33, -0.150, top - 0.02), (-L * 0.28, -0.185, -0.030)]), 0.0085, "durite", sides=12)
    return top


def facing(f):
    """Sens d'écriture lisible depuis l'avant de la voiture."""
    return (Vector((-1, 0, 0)), Vector((0, -1, 0))) if not f.long else (Vector((0, -1, 0)), Vector((1, 0, 0)))


def pulley(f, u, v, w, radius, ratio, grooves=1, spokes=0, mat="poulie", width=0.022, hub="zinc_jaune"):
    """Poulie qui tourne : gorge(s), moyeu, trous."""
    e = f.part
    if ratio:
        c = f.at(0, v, w)
        e.turn = (0.1 + ratio / 5.0, c.x if f.long else c.y, c.z)
    half = width / 2
    prof = [(radius * 0.45, -half), (radius, -half)]
    for i in range(grooves):
        a, b = -half + width * i / grooves, -half + width * (i + 1) / grooves
        prof += [(radius, a + 0.001), (radius - 0.006, (a + b) / 2 - 0.002), (radius - 0.006, (a + b) / 2 + 0.002), (radius, b - 0.001)]
    prof += [(radius, half), (radius - 0.004, half), (radius - 0.007, half - 0.007), (radius * 0.42, half - 0.009), (radius * 0.40, half - 0.002), (0.001, half - 0.001)]
    f.lathe(u, v, w, prof, mat, axis="x", seg=30)
    for i in range(spokes):
        a = 2 * math.pi * i / spokes
        f.lathe(u + half - 0.0085, v + math.cos(a) * radius * 0.66, w + math.sin(a) * radius * 0.66, [(radius * 0.15, 0.0), (radius * 0.15, 0.0006)], "ombre", axis="x", seg=12)
    for i in range(3 if radius > 0.03 else 1):
        a = 2 * math.pi * i / 3 + 0.4
        r = radius * 0.24 if radius > 0.03 else 0.0
        f.bolt(u + half - 0.001, v + math.cos(a) * r, w + math.sin(a) * r, (1, 0, 0), 0.0045 if radius > 0.03 else 0.008, hub, 0.004)
    e.turn = None


def belt(f, u, pulleys, width=0.012):
    """Courroie tendue autour de poulies (v, w, rayon), dans l'ordre du contour."""
    n = len(pulleys)
    line = []
    for i in range(n):
        (v0, w0, r0), (v1, w1, r1) = pulleys[i], pulleys[(i + 1) % n]
        d = math.hypot(v1 - v0, w1 - w0)
        base = math.atan2(w1 - w0, v1 - v0)
        off = math.acos(max(-1.0, min(1.0, (r0 - r1) / d)))
        line.append((v0 + math.cos(base - off) * r0, w0 + math.sin(base - off) * r0, i, base - off))
        line.append((v1 + math.cos(base - off) * r1, w1 + math.sin(base - off) * r1, (i + 1) % n, base - off))
    path = []
    for i in range(n):
        a, b = line[2 * i], line[2 * i + 1]
        for t in np.linspace(0, 1, 7)[:-1]:
            path.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[3]))
        k = (i + 1) % n
        v, w, r = pulleys[k]
        a0, a1 = b[3], line[2 * k][3]
        while a1 < a0 - 1e-6:
            a1 += 2 * math.pi
        for t in np.linspace(0, 1, 9)[:-1]:
            q = a0 + (a1 - a0) * t
            path.append((v + math.cos(q) * r, w + math.sin(q) * r, q))
    total, lengths = 0.0, [0.0]
    for a, b in zip(path, path[1:] + path[:1]):
        total += math.hypot(b[0] - a[0], b[1] - a[1])
        lengths.append(total)
    verts, uv, faces = [], [], []
    path.append(path[0])
    for (v, w, q), l in zip(path, lengths):
        n_ = (math.cos(q), math.sin(q))
        for du, h in ((-0.5, 0.0015), (0.5, 0.0015), (0.36, -0.0045), (-0.36, -0.0045)):
            verts.append(tuple(f.at(u + du * width, v + n_[0] * h, w + n_[1] * h)))
            uv.append((l / total * round(total / 0.02) * 0.02, 0.0 if du < 0 else 1.0))
    for i in range(len(path) - 1):
        for k in range(4):
            m = (k + 1) % 4
            quad = [i * 4 + k, i * 4 + m, (i + 1) * 4 + m, (i + 1) * 4 + k]
            faces.append(quad if f.side > 0 else quad[::-1])
    f.part.add(verts, faces, "courroie", uv=uv)


def timing(f, s, L, lengthwise, g):
    """Carter de distribution, poulies du moteur, pompe à eau, ventilateur mécanique."""
    e = f.part
    twin = s["cover"] == "double"
    tops = [(-0.057, -0.090, 0.058), (0.057, -0.090, 0.058)] if twin else [(0.0, -0.095, 0.080)]
    outline = hull(tops + [(0.0, -0.360, 0.080), (0.045, -0.250, 0.060)])
    f.slab_u(outline, L / 2 + 0.001, L / 2 + 0.040, "plastique", bevel=0.008)
    small = hull([(v * 0.96, w - 0.004, r - 0.016) for v, w, r in tops] + [(0.0, -0.300, 0.050)])
    f.slab_u(small, L / 2 + 0.040, L / 2 + 0.044, "plastique", bevel=0.003)
    f.box(L / 2 + 0.036, 0, -0.205, 0.010, 0.140, 0.006, "ombre")
    for v, w in ((-0.080, -0.160), (0.080, -0.160), (-0.070, -0.030 if twin else -0.050), (0.070, -0.030 if twin else -0.050), (-0.075, -0.330), (0.075, -0.330)):
        f.bolt(L / 2 + 0.036, v, w, (1, 0, 0), 0.0050, "zinc_jaune", 0.005)
    pu = L / 2 + 0.062
    pulley(f, pu, 0.0, -0.360, 0.066, 1.0, grooves=2, spokes=0, width=0.034)
    f.lathe(L / 2 + 0.030, -0.012, -0.205, [(0.032, 0.0), (0.030, 0.012), (0.018, 0.016), (0.018, 0.026)], "alu", axis="x", seg=22)
    pulley(f, pu, -0.012, -0.205, 0.048, 1.35, grooves=1, spokes=4)
    if lengthwise:
        # ventilateur à viscocoupleur, entraîné par la pompe à eau
        w0 = -0.205
        reach = min(0.150, max(0.105, (f.at(0, 0, w0).z - g.floor) - 0.02))
        c = f.at(0, -0.012, w0)
        e.turn = (0.1 + 1.35 / 5.0, c.x, c.z)
        f.lathe(pu + 0.030, -0.012, w0, [(0.012, -0.018), (0.012, 0.0), (0.050, 0.002), (0.052, 0.008), (0.050, 0.022), (0.030, 0.026), (0.010, 0.026)], "alu", axis="x", seg=26)
        for i in range(20):
            a = 2 * math.pi * i / 20
            f.box(pu + 0.052, -0.012 + math.cos(a) * 0.036, w0 + math.sin(a) * 0.036, 0.008, 0.026, 0.0022, "alu", rot=RX(a * f.side))
        for i in range(7):
            a = 2 * math.pi * i / 7
            blade(f, pu + 0.032, -0.012, w0, a, 0.046, reach, 0.055, "plastique_jaune" if s["kind"] == "six" and not twin else "plastique")
        e.turn = None


def blade(f, u, v, w, a, r0, r1, chord, mat, pitch=0.62):
    """Pale vrillée."""
    rows = []
    for back in (0, 1):
        for i in range(6):
            t = i / 5
            r = r0 + (r1 - r0) * t
            c = chord * (0.75 + 0.45 * t)
            tw = pitch * (1.15 - 0.45 * t)
            row = []
            for j in range(5):
                q = (j / 4 - 0.5)
                along, deep = q * c * math.cos(tw), q * c * math.sin(tw) + 0.004 * (1 - 4 * q * q) + 0.0022 * back
                ang = a + along / r
                row.append(f.at(u + deep, v + math.cos(ang) * r, w + math.sin(ang) * r))
            rows.append(row)
    f.part.grid(rows[:6], mat, flip=f.side > 0)
    f.part.grid(rows[6:], mat, flip=f.side < 0)


def gearbox(f, L, lengthwise):
    """Cloche d'embrayage et boîte de vitesses, démarreur."""
    e = f.part
    u0 = -L / 2
    bell = hull([(0.0, -0.330, 0.128), (0.0, -0.250, 0.085)])
    f.slab_u(bell, u0 - 0.018, u0, "alu", bevel=0.002)
    out = [(v * 0.93, (w + 0.33) * 0.93 - 0.33) for v, w in bell]
    f.slab_u(out, u0 - 0.018, u0 - 0.075, "alu", bevel=0.018)
    for i in range(9):
        a = math.radians(-30 + i * 30)
        f.bolt(u0 - 0.018, math.cos(a) * 0.118, -0.330 + math.sin(a) * 0.118, (-1, 0, 0), 0.0065, "zinc_jaune", 0.007)
    if lengthwise:
        f.slab_u(rounded(0.150, 0.160, 0.040, cy=-0.340), u0 - 0.075, u0 - 0.260, "alu", bevel=0.01)
    else:
        f.slab_u(hull([(0.0, -0.335, 0.085), (-0.090, -0.400, 0.055)]), u0 - 0.075, u0 - 0.205, "alu", bevel=0.014)
        for i in range(5):
            f.box(u0 - 0.095 - i * 0.022, 0.0, -0.336, 0.005, 0.178, 0.178, "alu", bevel=0.003, segments=1, rot=RX(0.4))
        f.slab_u(hull([(0.0, -0.335, 0.060), (-0.070, -0.385, 0.040)]), u0 - 0.205, u0 - 0.225, "acier_noir", bevel=0.006)
        # commande : levier et câble d'embrayage
        f.lathe(u0 - 0.110, 0.030, -0.250, [(0.012, 0.0), (0.012, 0.030), (0.008, 0.034)], "acier_noir", seg=14)
        f.box(u0 - 0.110, 0.062, -0.222, 0.016, 0.085, 0.005, "zinc_jaune", bevel=0.002, segments=1)
        e.sweep(f.pts([(u0 - 0.110, 0.100, -0.220), (u0 - 0.115, 0.125, -0.180), (u0 - 0.140, 0.05, -0.02), (u0 - 0.09, -0.20, -0.02)]), 0.0050, "fil_noir", sides=8)
    # démarreur et son solénoïde
    f.lathe(u0 - 0.005, 0.150, -0.330, [(0.030, 0.0), (0.040, 0.004), (0.040, 0.010), (0.037, 0.012), (0.037, 0.100), (0.040, 0.102), (0.040, 0.118), (0.032, 0.126), (0.010, 0.128)], "acier_noir", axis="x", seg=24)
    f.lathe(u0 + 0.010, 0.146, -0.272, [(0.022, 0.0), (0.024, 0.004), (0.024, 0.066), (0.020, 0.070), (0.007, 0.070), (0.007, 0.082)], "zinc_jaune", axis="x", seg=18)


def injection(g, f, s, us, L, pitch, top, plugs):
    """Collecteur d'admission en alu, papillon, rampe d'injecteurs ; rend l'entrée d'air."""
    e, count = f.part, len(us)
    turbo = s.get("text", "").find("TURBO") >= 0
    pw, pv = min(0.012, top + 0.006), -0.215
    r = 0.043
    for u in us:
        # conduits galbés, avec leur bride sur la culasse
        e.sweep(f.pts([(u, -0.100, -0.128), (u, -0.140, -0.120), (u, -0.196, -0.095), (u, -0.232, -0.050), (u, pv - 0.004, pw - 0.010)]),
                [0.0225, 0.021, 0.021, 0.022, 0.026], "alu", sides=16, up=(1, 0, 0) if not f.long else (0, 1, 0))
        f.slab_v([(u + a, -0.128 + b) for a, b in rounded(0.074, 0.056, 0.016)], -0.103, -0.113, "alu", bevel=0.002)
        for a in (-0.029, 0.029):
            f.bolt(u + a, -0.113, -0.110 if a > 0 else -0.146, (0, -1, 0), 0.0055, "zinc_jaune", 0.007)
    # plénum moulé : corps ovale, nervures, inscriptions
    f.lathe(0, pv, pw, [(0.001, -L / 2 + 0.010), (r * 0.72, -L / 2 + 0.014), (r * 0.94, -L / 2 + 0.028), (r, -L / 2 + 0.050), (r, L / 2 - 0.060), (r * 0.94, L / 2 - 0.034), (r * 0.70, L / 2 - 0.022), (0.001, L / 2 - 0.018)],
            "alu", axis="x", seg=28)
    for i in range(5):
        f.box(-L * 0.24 + i * L * 0.12, pv, pw + r - 0.0015, L * 0.075, 0.0055, 0.006, "alu", bevel=0.0015, segments=1)
    f.box(0, pv + 0.026, pw + r * 0.80, L * 0.50, 0.012, 0.004, "alu", bevel=0.001, rot=RX(-0.65 * f.side), segments=1)
    # boîtier papillon à l'extrémité côté boîte
    tu = -L / 2 + 0.006
    f.slab_u(rounded(0.078, 0.078, 0.018, cx=pv, cy=pw), tu + 0.006, tu - 0.004, "alu", bevel=0.002)
    f.lathe(tu, pv, pw, [(0.034, -0.060), (0.036, -0.052), (0.033, -0.048), (0.033, -0.004)], "alu", axis="x", seg=24)
    for a in (-0.029, 0.029):
        for b in (-0.029, 0.029):
            f.bolt(tu - 0.004, pv + a, pw + b, (-1, 0, 0), 0.0050, "zinc_jaune", 0.006)
    f.lathe(tu - 0.030, pv + 0.030, pw, [(0.007, 0.0), (0.007, 0.022), (0.022, 0.023), (0.022, 0.028), (0.006, 0.029)], "zinc_jaune", axis="y", seg=20)     # came du papillon
    e.sweep(f.pts([(tu - 0.030, pv + 0.058, pw + 0.020), (tu - 0.010, pv + 0.064, pw + 0.040), (tu + 0.10, pv - 0.010, pw + 0.066), (tu + 0.16, pv - 0.10, pw + 0.05), (tu + 0.14, pv - 0.16, pw + 0.035)] if not f.long
                  else [(tu - 0.030, pv + 0.058, pw + 0.020), (tu - 0.060, pv + 0.064, pw + 0.036), (tu - 0.105, pv + 0.02, pw + 0.030)]), 0.0032, "fil_noir", sides=7)
    f.box(tu - 0.030, pv - 0.044, pw + 0.004, 0.034, 0.026, 0.038, "plastique_lisse", bevel=0.004)
    e.plug(f.at(tu - 0.030, pv - 0.060, pw + 0.026), f.way(0, -0.4, 1), (0.018, 0.012, 0.020), "plastique_gris")
    throat = (tu - 0.060, pv, pw)
    if s["feed"] == "mecanique":
        # injection mécanique : doseur et tresses vers chaque cylindre
        dx, dy, dz = -(g.half - 0.17), g.yf - 0.30, min(g.roof(g.yf - 0.22), g.b.skin_z(g.half - 0.10, g.yf - 0.22)) - 0.030
        for i, u in enumerate(us):
            e.sweep([tuple(f.at(u, -0.120, -0.075)), tuple(f.at(u, -0.100, 0.020)), tuple(f.at(u * 0.6 - 0.10, 0.05, 0.034 + i * 0.004)), (dx + 0.15, dy - 0.02, dz + 0.03), (dx + 0.02 + 0.016 * i, dy + 0.01, dz + 0.012)],
                    0.0042, "tresse", sides=8, shake=(1.0, 0.0), n=9)
            f.lathe(u, -0.119, -0.086, [(0.010, 0.0), (0.010, 0.012), (0.007, 0.014), (0.007, 0.026)], "laiton", seg=12, rot=RX(0.35 * f.side))
        return throat
    # rampe d'injecteurs
    ru, rv, rw = 0, -0.128, -0.058
    f.lathe(0, rv, rw, [(0.0085, -L * 0.42), (0.0100, -L * 0.42 + 0.004), (0.0100, L * 0.42 - 0.004), (0.0085, L * 0.42)], "alu_fin" if s["cover"] != "tole" else "laiton", axis="x", seg=14)
    tint = {"berline": "plastique_bleu", "griffe": "plastique_vert", "sechs": "plastique_gris"}.get(g.car.name, "plastique")
    for i, u in enumerate(us):
        at = f.at(u, rv - 0.004, rw - 0.020)
        rot = RX(0.30 * f.side)
        f.lathe(u, rv - 0.004, rw - 0.022, [(0.0065, -0.028), (0.0065, -0.012), (0.0110, -0.010), (0.0110, 0.012), (0.0075, 0.014)], tint, seg=14, rot=rot)
        e.plug(f.at(u, rv - 0.028, rw - 0.010), f.way(0, -1, 0.5), (0.017, 0.013, 0.020), "plastique_gris" if tint != "plastique_gris" else "plastique")
        e.sweep(f.pts([(u, rv - 0.040, rw - 0.002), (u - 0.012, rv - 0.036, rw + 0.022), (u - 0.030, rv - 0.012, rw + 0.026)]), 0.0032, "fil_noir", sides=6)
    e.loom(f.pts([(L * 0.40, rv - 0.012, rw + 0.026), (0.0, rv - 0.010, rw + 0.028), (-L * 0.40, rv - 0.012, rw + 0.026), (-L * 0.56, -0.150, -0.030), (-L * 0.62, -0.24, -0.05)]), 0.0070, clips=6)
    f.lathe(L * 0.42 + 0.006, rv, rw, [(0.010, 0.0), (0.021, 0.004), (0.021, 0.014), (0.016, 0.022), (0.006, 0.024), (0.006, 0.034)], "zinc_jaune", axis="x", seg=20)
    back = f.at(-L * 0.30, -0.30, -0.10)
    e.hose(f.pts([(-L * 0.42, rv, rw), (-L * 0.47, rv - 0.01, rw + 0.004), (-L * 0.52, -0.19, -0.05), (-L * 0.50, -0.27, -0.10)]), 0.0060, "durite", sides=10)
    e.hose(f.pts([(L * 0.42 + 0.018, rv - 0.016, rw), (L * 0.42 + 0.020, rv - 0.05, rw + 0.01), (L * 0.40, -0.25, -0.06), (L * 0.30, -0.29, -0.12)]), 0.0060, "durite", sides=10)
    e.sweep(f.pts([(L * 0.42 + 0.040, rv, rw), (L * 0.42 + 0.044, rv - 0.03, rw + 0.05), (L * 0.32, pv + 0.01, pw + r + 0.002)]), 0.0032, "durite", sides=7)
    return throat


def carburettor(g, f, s, us, L, pitch, top, plugs):
    """Tubulure et carburateur double corps, sous le gros filtre à air rond."""
    e = f.part
    for u in us:
        e.sweep(f.pts([(u, -0.100, -0.128), (u * 0.92, -0.140, -0.124), (u * 0.55, -0.180, -0.104), (u * 0.22, -0.190, -0.088)]), [0.024, 0.022, 0.021, 0.024], "alu", sides=14)
        f.slab_v([(u + a, -0.128 + b) for a, b in rounded(0.070, 0.056, 0.016)], -0.103, -0.112, "alu", bevel=0.002)
        for a in (-0.028, 0.028):
            f.bolt(u + a, -0.112, -0.128, (0, -1, 0), 0.0055, "zinc_jaune", 0.007)
    cu, cv, cw = 0.0, -0.182, -0.070
    f.slab_w(rounded(0.110, 0.080, 0.014, cx=cu, cy=cv), cw - 0.020, cw - 0.008, "alu", bevel=0.002)
    f.box(cu, cv, cw - 0.005, 0.104, 0.074, 0.005, "durite")
    f.slab_w(rounded(0.088, 0.064, 0.010, cx=cu, cy=cv), cw - 0.002, cw + 0.034, "alu", bevel=0.003)
    f.slab_w(rounded(0.104, 0.070, 0.012, cx=cu + 0.010, cy=cv), cw + 0.034, cw + 0.062, "alu", bevel=0.004)
    f.box(cu + 0.050, cv + 0.012, cw + 0.030, 0.034, 0.050, 0.052, "alu", bevel=0.006)
    f.lathe(cu + 0.066, cv - 0.006, cw + 0.010, [(0.016, 0.0), (0.016, 0.012), (0.010, 0.018), (0.004, 0.020)], "laiton", axis="x", seg=18)
    for du, dv in ((-0.030, 0.026), (0.030, 0.026), (-0.030, -0.026), (0.030, -0.026), (0.052, 0.020)):
        f.bolt(cu + du, cv + dv, cw + 0.062, (0, 0, 1), 0.0045, "laiton", 0.003)
    f.lathe(cu - 0.054, cv + 0.004, cw + 0.046, [(0.024, 0.0), (0.024, 0.012), (0.018, 0.020), (0.010, 0.022)], "plastique_lisse", axis="x", seg=20, rot=RY(math.pi))
    f.box(cu - 0.052, cv - 0.022, cw + 0.010, 0.004, 0.050, 0.014, "zinc_jaune", bevel=0.001, segments=1)
    f.lathe(cu - 0.052, cv + 0.012, cw + 0.010, [(0.018, 0.0), (0.018, 0.004)], "zinc_jaune", axis="x", seg=18)
    e.sweep(f.pts([(cu - 0.054, cv - 0.044, cw + 0.010), (cu - 0.060, cv - 0.07, cw + 0.03), (cu - 0.12, cv - 0.12, cw + 0.06), (cu - 0.16, cv - 0.17, cw + 0.06)]), 0.0030, "fil_noir", sides=7)
    # filtre à essence transparent et sa durite
    fp = f.at(cu + 0.115, cv + 0.030, cw + 0.050)
    e.lathe(fp, [(0.004, -0.030), (0.012, -0.022), (0.013, -0.016), (0.013, 0.016), (0.012, 0.022), (0.004, 0.030)], "bac", axis="x", seg=18)
    for q in range(len(e.verts) - 6 * 18, len(e.verts)):
        e.uvs[q] = (0.0, 0.8)
    e.hose(f.pts([(cu + 0.066, cv + 0.030, cw + 0.050), (cu + 0.076, cv + 0.030, cw + 0.051), (cu + 0.088, cv + 0.030, cw + 0.050)]), 0.0048, "durite", sides=9, clamps=(False, False))
    e.hose(f.pts([(cu + 0.142, cv + 0.030, cw + 0.050), (cu + 0.17, cv + 0.05, cw + 0.04), (L / 2 - 0.03, 0.02 - 0.12, -0.10), (L / 2 - 0.05, 0.112, -0.22)]), 0.0048, "durite", sides=9, clamps=(False, True))
    # pompe à essence mécanique
    f.lathe(L / 2 - 0.060, 0.108, -0.250, [(0.016, 0.0), (0.016, 0.010), (0.030, 0.012), (0.030, 0.026), (0.026, 0.036), (0.012, 0.040)], "alu", axis="y", seg=22)
    return (cu, cv, cw + 0.064)


def diesel(g, f, s, us, L, pitch, top, plugs):
    """Pompe d'injection, tubes d'acier vers les injecteurs, admission en fonte d'alu."""
    e = f.part
    throat = injection_plain(f, us, L)
    # pompe rotative, à l'avant du bloc côté distribution
    pu, pv, pw = L / 2 - 0.075, 0.165, -0.215
    f.lathe(pu, pv, pw, [(0.044, 0.070), (0.050, 0.066), (0.050, 0.020), (0.042, 0.012), (0.042, -0.036), (0.034, -0.044), (0.034, -0.060), (0.020, -0.064)], "alu", axis="x", seg=26)
    f.box(pu - 0.005, pv, pw + 0.040, 0.082, 0.060, 0.034, "alu", bevel=0.006)
    f.box(pu - 0.005, pv, pw + 0.062, 0.070, 0.050, 0.010, "alu", bevel=0.003)
    f.box(pu + 0.010, pv + 0.010, pw + 0.073, 0.012, 0.060, 0.005, "zinc_jaune", bevel=0.001, segments=1)
    q = plugs
    h = f.on(q)
    for i, u in enumerate(us):
        a = 2 * math.pi * i / 4 + 0.5
        sv, sw = pv + math.cos(a) * 0.022, pw + math.sin(a) * 0.022
        h.lathe(pu - 0.064, sv, sw, [(0.0075, -0.014), (0.0075, 0.0)], "zinc_jaune", axis="x", seg=6)
        q.sweep(h.pts([(pu - 0.078, sv, sw), (pu - 0.110 - i * 0.008, sv, sw + 0.004), (pu - 0.130 - 0.010 * i, 0.150 + 0.006 * i, pw + 0.09), (u + 0.045, 0.140, -0.040 + 0.004 * i), (u + 0.010, 0.106, -0.006), (u, 0.098, -0.020)]),
                0.0032, "zinc", sides=8, n=8)
        h.lathe(u, 0.096, -0.088, [(0.015, 0.0), (0.015, 0.018), (0.011, 0.020), (0.011, 0.046), (0.0075, 0.048), (0.0075, 0.066)], "acier", seg=14)
        h.lathe(u, 0.096, -0.030, [(0.0105, 0.0), (0.0105, 0.012)], "zinc_jaune", seg=6)
        if i < 3:
            q.sweep(h.pts([(u + 0.010, 0.104, -0.052), (u + 0.045, 0.110, -0.040), (u + pitch - 0.010, 0.104, -0.052)]), 0.0032, "tresse", sides=7)
        # bougies de préchauffage et leur barrette
        h.lathe(u + 0.034, 0.108, -0.118, [(0.0065, 0.0), (0.0065, 0.012), (0.004, 0.014), (0.004, 0.026)], "acier", axis="y", seg=8)
    q.sweep(h.pts([(us[0] + 0.03, 0.136, -0.118), (us[-1] + 0.04, 0.136, -0.118)]), 0.0032, "laiton", sides=6, n=1)
    return throat


def injection_plain(f, us, L):
    """Collecteur d'admission simple (diesel)."""
    e = f.part
    pv, pw = -0.170, -0.085
    for u in us:
        e.sweep(f.pts([(u, -0.100, -0.128), (u, -0.130, -0.122), (u, pv + 0.010, pw - 0.010)]), [0.024, 0.022, 0.026], "alu", sides=14)
        f.slab_v([(u + a, -0.128 + b) for a, b in rounded(0.070, 0.056, 0.016)], -0.103, -0.112, "alu", bevel=0.002)
        for a in (-0.028, 0.028):
            f.bolt(u + a, -0.112, -0.128, (0, -1, 0), 0.0055, "zinc_jaune", 0.007)
    f.lathe(0, pv, pw, [(0.001, -L / 2 + 0.02), (0.030, -L / 2 + 0.024), (0.036, -L / 2 + 0.040), (0.036, L / 2 - 0.050), (0.030, L / 2 - 0.034), (0.001, L / 2 - 0.030)], "alu", axis="x", seg=24)
    f.lathe(-L / 2 + 0.024, pv, pw, [(0.034, -0.040), (0.036, -0.032), (0.032, -0.028), (0.032, 0.0)], "alu", axis="x", seg=24)
    f.lathe(L * 0.18, pv, pw + 0.030, [(0.018, 0.0), (0.018, 0.008), (0.030, 0.010), (0.030, 0.030), (0.024, 0.036), (0.008, 0.037)], "zinc_jaune", seg=22)
    return (-L / 2 - 0.016, pv, pw)


def exhaust(g, f, s, us, L, pitch, lengthwise):
    """Collecteur d'échappement bleui, brides, écran embouti."""
    e, count = f.part, len(us)
    turbo = s.get("factory") or "TURBO" in s["text"] or g.car.name in ("tempesta", "zenith", "kaze", "coupe", "moineau")
    groups = [us] if count <= 4 else [us[:3], us[3:]]
    for group in groups:
        mid = sum(group) / len(group)
        for u in group:
            f.slab_v([(u + a, -0.140 + b) for a, b in rounded(0.066, 0.052, 0.014)], 0.103, 0.113, "echappement", bevel=0.002)
            for a, b in ((-0.027, 0.016), (0.027, -0.016)):
                f.bolt(u + a, 0.113, -0.140 + b, (0, 1, 0), 0.0058, "cuivre", 0.008)
            e.heat = 0.95
            pts = f.pts([(u, 0.104, -0.140), (u, 0.140, -0.143), (u + (mid - u) * 0.45, 0.172, -0.180), (u + (mid - u) * 0.90, 0.176, -0.250), (mid, 0.170, -0.330)])
            first = len(e.verts)
            e.sweep(pts, [0.0205, 0.0195, 0.0190, 0.0190, 0.0230], "echappement" if not s["cover"] == "double" else "inox", sides=14)
            size = len(e.verts) - first
            for i in range(size):                       # la chaleur baisse en s'éloignant de la culasse
                e.uvs[first + i] = (1.0 - 0.65 * (i // 14) / max(size // 14 - 1, 1), 0.0)
        e.heat = 0.45
        e.sweep(f.pts([(mid, 0.170, -0.320), (mid, 0.165, -0.370), (mid - 0.02, 0.120, -0.460), (mid - 0.04, 0.03, -0.500)]), [0.030, 0.027, 0.026], "echappement", sides=16)
        f.slab_w(rounded(0.090, 0.072, 0.02, cx=mid, cy=0.166), -0.366, -0.354, "echappement", bevel=0.002)
    e.heat = 0.30
    if not turbo:
        # écran thermique embouti, percé, posé sur deux entretoises
        rows = []
        for i in range(25):
            a = -1 + 2 * i / 24
            row = []
            for j in range(9):
                b = j / 8
                bead = 0.0035 * (abs(math.sin(a * math.pi * 2.5)) > 0.93)
                v = 0.150 + 0.052 * math.sin(min(b * 1.25, 1.0) * math.pi / 2) + bead
                row.append(f.at(a * L * 0.43, v, -0.108 - 0.128 * b + 0.010 * math.cos(b * 3.1)))
            rows.append(row)
        e.grid(rows, "ecran", flip=f.side > 0)
        back = [[Vector(q) - f.way(0, 0.0012, 0) for q in r] for r in rows]
        e.grid(back, "ecran", flip=f.side < 0)
        for u in (-L * 0.30, L * 0.30):
            f.bolt(u, 0.196, -0.150, (0, 1, 0.3), 0.0060, "zinc_jaune", 0.006)
    # sonde lambda
    if s["feed"] == "injection":
        f.lathe(sum(groups[0]) / len(groups[0]) + 0.034, 0.170, -0.345, [(0.009, 0.0), (0.011, 0.008), (0.007, 0.012), (0.007, 0.040)], "acier", axis="x", seg=12)
    e.heat = 0.5


def ignition(g, h, s, us, L, top):
    """Allumeur, faisceau haute tension, capuchons."""
    q, count = h.part, len(us)
    twin = s["cover"] == "double"
    red = "durite_rouge" if g.car.name in ("griffe", "tempesta", "coupe", "tsubame") else "silicone_bleue" if g.car.name in ("moineau", "zenith") else "fil_noir"
    du, dv, dw = -L / 2 - 0.004, 0.052 if twin else 0.030, -0.062
    # corps et tête d'allumeur
    h.lathe(du, dv, dw, [(0.024, 0.004), (0.028, -0.006), (0.028, -0.030), (0.034, -0.034), (0.034, -0.040)], "alu", axis="x", seg=24)
    h.lathe(du - 0.040, dv, dw, [(0.0355, 0.0), (0.0355, -0.012), (0.032, -0.030), (0.026, -0.036), (0.004, -0.037)], "plastique", axis="x", seg=26)
    for way in (-1, 1):
        h.box(du - 0.046, dv, dw + way * 0.0365, 0.034, 0.008, 0.0025, "acier", bevel=0.0005, segments=1)
    n = count
    for i in range(n + 1):
        a = 2 * math.pi * i / n + 0.6
        r = 0.020 if i < n else 0.0
        tip = (du - 0.092, dv + math.cos(a) * r, dw + math.sin(a) * r)
        h.lathe(du - 0.070, tip[1], tip[2], [(0.0075, 0.0), (0.0065, -0.016), (0.0075, -0.018), (0.0062, -0.032)], "durite" if red == "fil_noir" else red, axis="x", seg=12)
        if i == n:
            coil = (g.half - 0.300 + 0.092, g.yc + 0.062, g.zc - 0.105)
            q.sweep([tuple(h.at(*tip)), tuple(h.at(tip[0] - 0.020, tip[1], tip[2] + 0.015)), tuple(h.at(du - 0.02, dv - 0.10, 0.055)), (coil[0] - 0.02, coil[1] + 0.09, coil[2] + 0.04), (coil[0] + 0.03, coil[1] + 0.02, coil[2] + 0.02), coil],
                    0.0040, red, sides=8, shake=(1.0, 0.0), n=9)
            continue
        u = us[(i * 2 + (i >= n // 2)) % n] if n == 4 else us[i]
        if twin:
            end = (u, 0.0, -0.040)
            h.lathe(u, 0.0, -0.046, [(0.0150, 0.0), (0.0150, 0.010), (0.0100, 0.014), (0.0085, 0.030), (0.0065, 0.032)], "durite" if red == "fil_noir" else red, seg=14)
            path = [tip, (tip[0] - 0.018, tip[1], tip[2] + 0.012), (-L / 2 - 0.03, 0.010 + 0.004 * i, -0.004 + 0.004 * i), (u - 0.05, 0.012 - 0.008 * i, 0.004 + 0.003 * i), (u - 0.012, 0.0, -0.006), end]
        else:
            tilt = RX(-0.75 * h.side)
            h.lathe(u, 0.116, -0.084, [(0.0105, -0.030), (0.0105, 0.002), (0.0125, 0.006), (0.0100, 0.030), (0.0065, 0.034)], "durite" if red == "fil_noir" else red, seg=14, rot=tilt)
            h.lathe(u, 0.102, -0.099, [(0.0120, -0.012), (0.0120, 0.0)], "acier", seg=6, rot=tilt)
            end = (u, 0.138, -0.060)
            path = [tip, (tip[0] - 0.018, tip[1] + 0.005, tip[2] + 0.014), (-L / 2 - 0.035, 0.100 + 0.004 * i, -0.030 + 0.007 * i), (max(u - 0.10, -L / 2), 0.128 + 0.003 * i, -0.034 + 0.008 * i), (u - 0.028, 0.150, -0.030), end]
        q.sweep(h.pts(path), 0.0038, red, sides=8, n=9)
    # peignes qui rangent les câbles
    for u in (-L * 0.36, -L * 0.05):
        h.box(u, 0.0 if twin else 0.132, 0.002 if twin else -0.022, 0.008, 0.030, 0.020, "plastique_lisse", bevel=0.002, segments=1)
    q.sweep(h.pts([(du - 0.020, dv + 0.030, dw), (du - 0.03, dv + 0.05, dw + 0.02), (du - 0.02, dv - 0.02, dw + 0.07), (-L * 0.40, -0.17, 0.02)]), 0.0032, "durite", sides=7)


def coils(h, us, L):
    """Moteurs récents : une bobine posée sur chaque bougie, un seul faisceau."""
    q = h.part
    for u in us:
        h.box(u, 0.0, -0.030, 0.034, 0.046, 0.020, "plastique_lisse", bevel=0.004)
        h.lathe(u, 0.0, -0.060, [(0.0120, 0.0), (0.0120, 0.022), (0.0100, 0.024)], "durite", seg=14)
        h.bolt(u + 0.012, 0.026, -0.030, (0, 0, 1), 0.0048, "zinc_jaune", 0.005)
        q.plug(h.at(u, -0.032, -0.028), h.way(0, -1, 0.2), (0.016, 0.012, 0.018), "plastique_gris")
    q.loom(h.pts([(us[-1], -0.046, -0.026), (0.0, -0.048, -0.024), (us[0], -0.046, -0.026), (-L * 0.56, -0.090, -0.020), (-L * 0.60, -0.16, -0.05)]), 0.0060, clips=4)


def lid(f, s, L, top):
    """Cache en plastique des moteurs récents : coque bombée, nervures, inscription, clips."""
    n, m, rows = 27, 17, []
    for i in range(n):
        a = -1 + 2 * i / (n - 1)
        row = []
        for j in range(m):
            b = -1 + 2 * j / (m - 1)
            edge = max(1 - abs(a) ** 12, 0.0) ** 0.4 * max(1 - abs(b) ** 8, 0.0) ** 0.4
            step = 0.007 * (0.30 < abs(b) < 0.86) * (abs(a) < 0.90)
            row.append(f.at(a * L * 0.440, 0.010 + b * 0.088 * (1.0 - 0.07 * a * a), top - 0.030 + 0.052 * edge - step))
        rows.append(row)
    f.part.grid(rows, "plastique", flip=f.side < 0)
    f.box(0.0, 0.010, top + 0.0225, L * 0.52, 0.034, 0.003, "plastique_lisse", bevel=0.0012, segments=1)
    f.part.text(s["lid"], f.at(0, 0.010, top + 0.0243), 0.022, *facing(f), space=1.06)
    for u in (-L * 0.38, L * 0.38):
        for v in (-0.052, 0.072):
            f.lathe(u, v, top + 0.012, [(0.0085, 0.0), (0.0085, 0.008), (0.0060, 0.010), (0.0, 0.010)], "plastique_lisse", seg=16)


def alternator(g, f, s, L):
    """Alternateur à carter ajouré, poulies auxiliaires et courroies."""
    a = Mec("alternator")
    a.shake = 1.0
    h = f.on(a)
    u, v, w = L / 2 - 0.030, 0.168, -0.255
    if s["feed"] == "diesel":
        v, w = -0.170, -0.240
    h.lathe(u, v, w, [(0.030, -0.078), (0.052, -0.072), (0.060, -0.060), (0.060, -0.026), (0.064, -0.025), (0.064, -0.013), (0.060, -0.012), (0.060, 0.018), (0.056, 0.030), (0.040, 0.038), (0.018, 0.040)], "alu", axis="x", seg=36)
    for i in range(14):                                       # ouïes, cuivre du bobinage derrière
        t = 2 * math.pi * i / 14
        for uu, mat in ((u + 0.006, "ombre"), (u - 0.045, "ombre")):
            h.box(uu, v + math.cos(t) * 0.0592, w + math.sin(t) * 0.0592, 0.020, 0.0145, 0.0030, mat, rot=RX(t * h.side + math.pi / 2))
        h.box(u - 0.045, v + math.cos(t) * 0.0596, w + math.sin(t) * 0.0596, 0.016, 0.0090, 0.0030, "cuivre", rot=RX(t * h.side + math.pi / 2))
        h.box(u + 0.0345, v + math.cos(t) * 0.040, w + math.sin(t) * 0.040, 0.003, 0.020, 0.0050, "ombre", rot=RX(t * h.side))
    for t in (0.6, 2.7, 4.8):
        h.lathe(u - 0.070, v + math.cos(t) * 0.066, w + math.sin(t) * 0.066, [(0.0042, 0.0), (0.0042, 0.100), (0.0065, 0.100), (0.0065, 0.106)], "zinc_jaune", axis="x", seg=8)
    a.label(h.at(u - 0.019, v + 0.0645 * 0.72, w + 0.0645 * 0.72), h.way(0, 0.72, 0.72), h.way(0, -0.72, 0.72), 0.040, "alternateur", height=0.018)
    pu = L / 2 + 0.062
    ratio = 0.066 / 0.031
    pulley(h, pu, v, w, 0.031, ratio, grooves=1, spokes=0, width=0.020, hub="zinc")
    c = h.at(0, v, w)
    a.turn = (0.1 + ratio / 5.0, c.x if h.long else c.y, c.z)
    for i in range(12):                                       # ailettes de refroidissement derrière la poulie
        t = 2 * math.pi * i / 12
        h.box(pu - 0.016, v + math.cos(t) * 0.034, w + math.sin(t) * 0.034, 0.008, 0.022, 0.0018, "zinc", rot=RX(t * h.side + 0.4))
    h.lathe(pu - 0.022, v, w, [(0.045, 0.0), (0.045, 0.0016)], "zinc", axis="x", seg=24)
    a.turn = None
    # tendeur coulissant
    h.slab_u(hull([(v, w + 0.070, 0.012), (v - 0.10 * (1 if v > 0 else -1), w + 0.095, 0.010)]), u + 0.030, u + 0.035, "zinc_jaune", bevel=0.001)
    h.bolt(u + 0.035, v - 0.02 * (1 if v > 0 else -1), w + 0.074, (1, 0, 0), 0.0075, "zinc_jaune", 0.008)
    ring = [(0.0, -0.360, 0.066), (v, w, 0.031), (-0.012, -0.205, 0.048)]
    if v < 0:
        ring = [(0.0, -0.360, 0.066), (-0.012, -0.205, 0.048), (v, w, 0.031)]
    belt(h, pu - 0.004, ring)
    # direction assistée ou compresseur, de l'autre côté
    sv = -1 if v > 0 else 1
    if g.car.name not in ("citadine", "fourgon", "moineau", "griffe"):
        h.lathe(L / 2 - 0.030, sv * 0.160, -0.290, [(0.020, -0.050), (0.040, -0.046), (0.044, -0.030), (0.044, 0.016), (0.034, 0.030), (0.016, 0.034)], "alu", axis="x", seg=26)
        pulley(h, pu + 0.014, sv * 0.160, -0.290, 0.055, 1.2, grooves=1, spokes=5, width=0.018)
        two = [(0.0, -0.360, 0.066), (sv * 0.160, -0.290, 0.055)]
        belt(h, pu + 0.012, two if sv > 0 else two)
        a.hose(h.pts([(L / 2 - 0.045, sv * 0.160, -0.248), (L / 2 - 0.05, sv * 0.17, -0.20), (L / 2 - 0.12, sv * 0.21, -0.12), (L / 2 - 0.20, sv * 0.24, -0.10)]), 0.0075, "durite", sides=10)
    a.plug(h.at(u - 0.086, v + 0.020, w + 0.020), h.way(-1, 0, 0), (0.020, 0.014, 0.020), "plastique")
    a.sweep(h.pts([(u - 0.100, v + 0.020, w + 0.022), (u - 0.13, v + 0.015, w + 0.05), (0.0, v - 0.01, -0.21), (-L * 0.40, v * 0.9, -0.20)]), 0.0055, "gaine", sides=8)
    return a


# ---------------------------------------------------------------------------
# Quatre cylindres à plat, turbo et échangeur sur le dessus
# ---------------------------------------------------------------------------
def flat_engine(g):
    s = g.s
    L = 0.340
    oy = g.yf - 0.245 - L / 2
    head = min(g.roof(oy + 0.18), g.roof(oy)) - 0.150
    e = Mec("engine")
    e.shake = 1.0
    f = Rep(e, (0.0, oy, head), True, -1)
    top = 0.0
    # carter, cylindres et culasses de chaque côté
    f.slab_w(rounded(L, 0.300, 0.030), -0.330, -0.120, "alu", bevel=0.008)
    for i in range(5):
        f.box(-L / 2 + 0.03 + i * (L - 0.06) / 4, 0.0, -0.118, 0.010, 0.280, 0.010, "alu", bevel=0.003, segments=1)
    f.slab_w(rounded(L * 0.86, 0.240, 0.03), -0.420, -0.330, "acier_noir", bevel=0.0)
    for way in (-1, 1):
        f.slab_v(rounded(L * 0.98, 0.160, 0.020, cy=-0.235), way * 0.150, way * 0.265, "alu", bevel=0.004)
        f.slab_v(rounded(L * 0.95, 0.150, 0.026, cy=-0.240), way * 0.265, way * 0.325, "cache", bevel=0.014)
        for u in (-L * 0.42, -L * 0.14, L * 0.14, L * 0.42):
            for w in (-0.178, -0.300):
                f.bolt(u, way * 0.268, w, (0, way, 0), 0.0055, "zinc_jaune", 0.008)
        for i in range(4):
            f.box(-L * 0.30 + i * L * 0.2, way * 0.3265, -0.240, 0.006, 0.006, 0.110, "cache", bevel=0.002, segments=1)
        # carter de courroie de chaque arbre
        f.slab_u(hull([(way * 0.235, -0.235, 0.080), (way * 0.10, -0.250, 0.075)]), L / 2 + 0.002, L / 2 + 0.036, "plastique", bevel=0.008)
        e.heat = 0.8
        for u in (-0.095, 0.095):
            e.sweep(f.pts([(u, way * 0.215, -0.315), (u, way * 0.215, -0.360), (u * 0.5, way * 0.15, -0.430), (-0.02, 0.0, -0.450)]), [0.022, 0.020, 0.020], "echappement", sides=12)
        e.heat = 0.5
    f.slab_u(hull([(0.0, -0.250, 0.095), (0.0, -0.170, 0.060)]), L / 2 + 0.002, L / 2 + 0.040, "plastique", bevel=0.008)
    pu = L / 2 + 0.062
    pulley(f, pu, 0.0, -0.265, 0.066, 1.0, grooves=2, width=0.034)
    # collecteur d'admission en araignée, boîtier papillon à l'avant du plénum
    f.lathe(-0.010, 0.0, 0.020, [(0.001, -0.115), (0.034, -0.110), (0.044, -0.092), (0.046, -0.070), (0.046, 0.075), (0.042, 0.095), (0.034, 0.104)], "alu", axis="x", seg=28)
    for u in (-0.095, 0.095):
        for way in (-1, 1):
            e.sweep(f.pts([(u * 0.55, way * 0.030, 0.012), (u * 0.85, way * 0.085, 0.022), (u, way * 0.150, -0.020), (u, way * 0.195, -0.095), (u, way * 0.205, -0.158)]), [0.024, 0.022, 0.021, 0.021, 0.024], "alu", sides=16)
            f.slab_w(rounded(0.076, 0.056, 0.016, cx=u, cy=way * 0.206), -0.160, -0.148, "alu", bevel=0.002)
            for a in (-0.029, 0.029):
                f.bolt(u + a, way * 0.206, -0.148, (0, 0, 1), 0.0055, "zinc_jaune", 0.007)
            f.lathe(u, way * 0.182, -0.118, [(0.0065, -0.030), (0.0110, -0.010), (0.0110, 0.014), (0.0075, 0.016)], "plastique_vert", seg=14, rot=RX(way * 0.35))
            e.plug(f.at(u - 0.02, way * 0.200, -0.098), f.way(0, way, 0.5), (0.017, 0.013, 0.020), "plastique_gris")
    for way in (-1, 1):
        f.lathe(0.0, way * 0.174, -0.092, [(0.0085, -0.130), (0.0100, -0.126), (0.0100, 0.126), (0.0085, 0.130)], "alu_fin", axis="x", seg=14)
        e.loom(f.pts([(0.13, way * 0.215, -0.095), (0.0, way * 0.225, -0.092), (-0.14, way * 0.215, -0.09), (-0.20, way * 0.12, -0.05), (-0.24, way * 0.03, -0.04)]), 0.0070, clips=4)
    f.box(-0.010, 0.0, 0.0672, 0.120, 0.056, 0.005, "cache", bevel=0.002, segments=1)
    e.text(s["text"], f.at(-0.010, 0, 0.0705), 0.026, *facing(f), space=1.05)
    tu = 0.096
    f.slab_u(rounded(0.086, 0.086, 0.018, cy=0.020), tu, tu + 0.010, "alu", bevel=0.002)
    f.lathe(tu + 0.010, 0.0, 0.020, [(0.036, 0.0), (0.036, 0.040), (0.040, 0.044), (0.040, 0.050), (0.036, 0.054)], "alu", axis="x", seg=24)
    # remplissage d'huile, jauge
    f.lathe(L * 0.40, 0.120, -0.120, [(0.020, 0.0), (0.020, 0.085)], "acier_noir", seg=18)
    cap = f.at(L * 0.40, 0.120, -0.034)
    e.lathe(cap, [(0.0265, 0.0), (0.0265, 0.012), (0.0235, 0.015), (0.006, 0.015)], "plastique_jaune", seg=22)
    ribs(e, cap, 0.0268, 0.003, 0.011, 14, "plastique_jaune")
    e.label((cap.x, cap.y, cap.z + 0.0148), (0, 0, 1), (0, 1, 0), 0.036, "bouchon_huile")
    e.sweep(f.pts([(-0.02, -0.120, -0.120), (-0.02, -0.128, -0.05), (-0.01, -0.125, 0.020)]), 0.0042, "zinc_jaune", sides=8)
    e.torus(f.at(-0.01, -0.125, 0.034), 0.012, 0.0030, "plastique_jaune", axis="x", seg=18, sub=6)
    gearbox_flat(f, L)
    # bobines doubles sur le dessus et faisceau vers les quatre cylindres
    plugs = Mec("spark_plugs")
    plugs.shake = 1.0
    h = f.on(plugs)
    h.box(-0.165, 0.0, 0.004, 0.070, 0.120, 0.036, "plastique_lisse", bevel=0.006)
    plugs.label(h.at(-0.165, 0, 0.0225), (0, 0, 1), (0, -1, 0), 0.050, "allumage")
    for i, (u, way) in enumerate(((-0.095, -1), (0.095, -1), (-0.095, 1), (0.095, 1))):
        v = way * (0.030 + 0.030 * (i % 2)) * 0.9
        h.lathe(-0.140, v, 0.010, [(0.0080, 0.0), (0.0080, 0.020), (0.0062, 0.030)], "durite", axis="x", seg=12)
        plugs.sweep(h.pts([(-0.112, v, 0.010), (-0.095, v + way * 0.03, 0.014), (u * 0.6 - 0.04, way * 0.140, -0.040 + 0.01 * i), (u + 0.03, way * 0.250, -0.130), (u + 0.03, way * 0.335, -0.190), (u + 0.03, way * 0.338, -0.222)]), 0.0040, "silicone_bleue", sides=8, n=9)
        h.lathe(u + 0.03, way * 0.316, -0.236, [(0.0150, 0.0), (0.0150, 0.010), (0.0100, 0.014), (0.0085, 0.030)], "silicone_bleue", axis="y", seg=14, rot=RX(0 if way * h.side > 0 else math.pi))
    # alternateur et direction assistée, haut perchés à l'avant
    alt = Mec("alternator")
    alt.shake = 1.0
    h = f.on(alt)
    u, v, w = L / 2 - 0.030, 0.105, -0.055
    h.lathe(u, v, w, [(0.030, -0.078), (0.052, -0.072), (0.060, -0.060), (0.060, -0.026), (0.064, -0.025), (0.064, -0.013), (0.060, -0.012), (0.060, 0.018), (0.056, 0.030), (0.040, 0.038), (0.018, 0.040)], "alu", axis="x", seg=36)
    for i in range(14):
        t = 2 * math.pi * i / 14
        for uu in (u + 0.006, u - 0.045):
            h.box(uu, v + math.cos(t) * 0.0592, w + math.sin(t) * 0.0592, 0.020, 0.0145, 0.0030, "ombre", rot=RX(t * h.side + math.pi / 2))
        h.box(u - 0.045, v + math.cos(t) * 0.0596, w + math.sin(t) * 0.0596, 0.016, 0.0090, 0.0030, "cuivre", rot=RX(t * h.side + math.pi / 2))
    alt.label(h.at(u - 0.019, v, w + 0.0645), (0, 0, 1), (0, -1, 0), 0.034, "alternateur", height=0.018)
    pulley(h, pu, v, w, 0.031, 2.1, grooves=1, width=0.020, hub="zinc")
    h.lathe(L / 2 - 0.030, -0.115, -0.070, [(0.020, -0.050), (0.040, -0.046), (0.044, -0.030), (0.044, 0.016), (0.034, 0.030), (0.016, 0.034)], "alu", axis="x", seg=26)
    pulley(h, pu, -0.115, -0.070, 0.055, 1.2, grooves=1, spokes=5, width=0.018)
    belt(h, pu - 0.002, [(0.0, -0.265, 0.066), (v, w, 0.031), (-0.115, -0.070, 0.055)])
    # cache de courroie
    h.slab_w(rounded(0.030, 0.330, 0.012, cx=pu + 0.004, cy=-0.005), 0.012, 0.022, "plastique", bevel=0.004)
    h.box(pu - 0.030, 0.0, 0.004, 0.050, 0.020, 0.012, "zinc_jaune", bevel=0.002, segments=1)
    throat = (tu + 0.064, 0.0, 0.020)
    return {"engine": e, "spark_plugs": plugs, "alternator": alt, "frame": (f, L, [-0.095, 0.095], throat, 0.070)}


def gearbox_flat(f, L):
    u0 = -L / 2
    f.slab_u(hull([(0.0, -0.250, 0.128)]), u0 - 0.075, u0, "alu", bevel=0.004)
    for i in range(9):
        a = math.radians(-30 + i * 30)
        f.bolt(u0 - 0.030, math.cos(a) * 0.130, -0.250 + math.sin(a) * 0.130, (0, math.cos(a), math.sin(a)), 0.0065, "zinc_jaune", 0.007)
    f.slab_u(rounded(0.170, 0.170, 0.040, cy=-0.260), u0 - 0.260, u0 - 0.075, "alu", bevel=0.0)


# ---------------------------------------------------------------------------
# Batterie, radiateur, filtre à air, turbo
# ---------------------------------------------------------------------------
def build_battery(g, e):
    b = Mec("battery")
    lengthwise = g.s["kind"] != "travers"
    bx, by = g.half - 0.150, g.yc + (0.140 if not lengthwise else 0.128)
    bz = min(g.roof(by + 0.09), g.b.skin_z(bx, by + 0.09)) - 0.060
    sx, sy = 0.228, 0.170
    # bac, couvercle, cannelures des flancs
    b.slab(rounded(sx - 0.008, sy - 0.008, 0.006), 0.0, 0.150, "plastique", lambda x, y, h: (bx + x, by + y, bz - 0.178 + h))
    b.slab(rounded(sx, sy, 0.008), 0.0, 0.030, "plastique_lisse", lambda x, y, h: (bx + x, by + y, bz - 0.029 + h), bevel=0.004)
    for i in range(12):
        x = -sx / 2 + 0.018 + i * (sx - 0.036) / 11
        for way in (-1, 1):
            b.box((bx + x, by + way * (sy / 2 - 0.004), bz - 0.150), (0.005, 0.004, 0.030), "plastique", bevel=0.0012, segments=1)
    b.label((bx - 0.004, by - 0.026, bz + 0.0012), (0, 0, 1), (0, -1, 0), 0.172, "batterie_dessus")
    b.label((bx, by + sy / 2 - 0.0036, bz - 0.080), (0, 1, 0), (0, 0, 1), 0.170, "batterie_face")
    b.box((bx, by + 0.046, bz + 0.004), (0.150, 0.026, 0.008), "plastique", bevel=0.003)
    # bornes plomb, cosses, écrous, capuchon rouge
    ends = {}
    for way, wire in ((-1, "fil_noir"), (1, "fil_rouge")):
        px, py = bx + way * 0.090, by + 0.050
        b.lathe((px, py, bz), [(0.0125, 0.0), (0.0125, 0.003), (0.0095, 0.004), (0.0088, 0.020), (0.0075, 0.021)], "acier", seg=18)
        b.lathe((px, py, bz + 0.004), [(0.0155, 0.0), (0.0155, 0.012), (0.0135, 0.0135)], "laiton", seg=16)
        b.box((px - way * 0.020, py + 0.004, bz + 0.010), (0.022, 0.016, 0.011), "laiton", bevel=0.002, segments=1)
        b.bolt((px - way * 0.022, py - 0.004, bz + 0.010), (0, -1, 0), 0.0065, 0.008, "zinc")
        if way > 0:
            b.box((px - 0.008, py + 0.006, bz + 0.022), (0.050, 0.036, 0.016), "plastique_rouge", bevel=0.006)
        ends[way] = (px - way * 0.026, py + 0.012, bz + 0.012)
    # câbles : gros câble rouge vers le démarreur, tresse noire vers la caisse
    ex, ey, ez = ends[1]
    goal = e["frame"][0].at(-e["frame"][1] / 2 - 0.02, 0.135, -0.24)
    b.sweep([ends[1], (ex - 0.02, ey + 0.05, ez + 0.012), (ex - 0.06, by + sy / 2 + 0.030, bz - 0.030), (ex - 0.13, by + sy / 2 + 0.050, bz - 0.13), ((ex + goal.x) / 2, (ey + goal.y) / 2, 0.40), tuple(goal)], 0.0062, "fil_rouge", sides=9, shake=(0.0, 1.0))
    b.sweep([(ex, ey, ez + 0.004), (ex + 0.02, ey + 0.05, ez + 0.02), (g.half - 0.05, by + sy / 2 + 0.05, bz - 0.01), (g.half - 0.03, by + sy / 2 + 0.14, bz - 0.02)], 0.0040, "fil_rouge", sides=8)
    nx, ny, nz = ends[-1]
    b.sweep([ends[-1], (nx + 0.004, ny + 0.05, nz + 0.012), (nx - 0.03, by + sy / 2 + 0.045, bz - 0.05), (nx - 0.05, by + sy / 2 + 0.03, bz - 0.17)], 0.0062, "fil_noir", sides=9)
    # bride et bac en tôle
    b.box((bx, by, bz - 0.186), (sx + 0.026, sy + 0.024, 0.008), "acier_noir", bevel=0.003)
    b.box((bx, by - 0.086, bz + 0.004), (sx + 0.020, 0.014, 0.006), "acier_noir", bevel=0.002)
    for way in (-1, 1):
        b.lathe((bx + way * (sx / 2 + 0.006), by - 0.086, bz - 0.180), [(0.003, 0.0), (0.003, 0.196)], "zinc_jaune", seg=8)
        b.bolt((bx + way * (sx / 2 + 0.006), by - 0.086, bz + 0.007), (0, 0, 1), 0.0065, 0.007, "zinc_jaune")
    # dépôt blanchâtre au pied des bornes : laissé au shader (rouille)
    return b


def build_radiator(g, e):
    r = Mec("radiator")
    f, L = e["frame"][0], e["frame"][1]
    ry = g.yf - 0.030
    z0, z1 = g.floor + 0.045, g.front - 0.045
    h, w = z1 - z0, min(0.62, g.half * 1.28)
    mid = (z0 + z1) / 2
    lengthwise = g.s["kind"] != "travers"
    # faisceau à ailettes, caisses à eau en plastique nervuré serties sur l'alu
    for way in (1, -1):
        rows = [[(x, ry + way * 0.015, z) for z in np.linspace(z0, z1, 5)] for x in np.linspace(-w / 2, w / 2, 9)]
        r.grid(rows, "ailettes", flip=way < 0)
    r.box((0, ry, z1), (w, 0.036, 0.006), "alu_fin", bevel=0.001, segments=1)
    r.box((0, ry, z0), (w, 0.036, 0.006), "alu_fin", bevel=0.001, segments=1)
    for way in (-1, 1):
        cx = way * (w / 2 + 0.020)
        r.slab(rounded(0.042, 0.048, 0.013), 0.0, h + 0.010, "plastique", lambda a, b, q: (cx + a, ry + b, z0 - 0.005 + q), bevel=0.004)
        r.box((way * (w / 2 + 0.001), ry, mid), (0.008, 0.054, h + 0.008), "alu_fin", bevel=0.0015, segments=1)
        for i in range(9):
            r.box((cx + way * 0.0035, ry, z0 + 0.03 + i * (h - 0.06) / 8), (0.041, 0.052, 0.005), "plastique", bevel=0.0015, segments=1)
        r.box((way * (w / 2 - 0.03), ry, z1 + 0.014), (0.030, 0.026, 0.026), "durite", bevel=0.006)
    # bouchon sous pression
    cap = (w / 2 + 0.020, ry, z1 + 0.008)
    r.lathe(cap, [(0.016, -0.004), (0.016, 0.006), (0.025, 0.007), (0.026, 0.012), (0.024, 0.016), (0.008, 0.018)], "zinc", seg=24)
    r.label((cap[0], cap[1], cap[2] + 0.0172), (0, 0, 1), (0, 1, 0), 0.032, "bouchon_eau")
    # buse et ventilateur
    fr = min(h * 0.44, 0.160)
    if lengthwise:
        fan = Vector((f.at(0, -0.012, 0).x, ry - 0.045, f.at(0, 0, -0.205 if g.s["kind"] != "plat" else 0).z))
        fx, fz = (fan.x, max(z0 + fr + 0.01, min(z1 - fr - 0.004, fan.z)))
    else:
        fx, fz = -w * 0.17, mid
    n = 36
    ring, plate = [], []
    for i in range(n + 1):
        a = 2 * math.pi * i / n
        cx, cz = math.cos(a), math.sin(a)
        k = 1.0 / max(abs(cx), abs(cz), 1e-6)
        ex = max(-w / 2 + 0.004, min(w / 2 - 0.004, fx + cx * k * (0.26 if not lengthwise else 0.40)))
        ez = max(z0 + 0.004, min(z1 - 0.004, fz + cz * k * 0.40))
        plate.append([(ex, ry - 0.020, ez), (ex, ry - 0.030, ez), (fx + cx * (fr + 0.022), ry - 0.036, fz + cz * (fr + 0.022)), (fx + cx * (fr + 0.010), ry - 0.048, fz + cz * (fr + 0.010)),
                      (fx + cx * (fr + 0.008), ry - 0.066, fz + cz * (fr + 0.008)), (fx + cx * (fr + 0.005), ry - 0.066, fz + cz * (fr + 0.005)), (fx + cx * (fr + 0.005), ry - 0.030, fz + cz * (fr + 0.005))])
    r.grid(plate, "plastique")
    r.grid([[(fx + math.cos(2 * math.pi * i / n) * q, ry - 0.0175, fz + math.sin(2 * math.pi * i / n) * q) for q in (0.0, fr * 0.5, fr + 0.006)] for i in range(n + 1)], "ailettes", flip=True)
    if not lengthwise:
        # motoventilateur électrique : bras, moteur, pales
        for a in (0.5, 2.6, 4.7):
            r.sweep([(fx + math.cos(a) * 0.030, ry - 0.074, fz + math.sin(a) * 0.030), (fx + math.cos(a) * (fr + 0.006), ry - 0.064, fz + math.sin(a) * (fr + 0.006))], 0.0065, "plastique", sides=8, n=1, flat=0.5)
        r.lathe((fx, ry - 0.062, fz), [(0.010, -0.048), (0.034, -0.046), (0.040, -0.040), (0.040, 0.0), (0.034, 0.004)], "acier_noir", axis="y", seg=24)
        r.label((fx, ry - 0.1105, fz), (0, -1, 0), (0, 0, 1), 0.030, "code")
        r.turn = (1.0, fx, fz)
        r.lathe((fx, ry - 0.036, fz), [(0.038, -0.010), (0.038, 0.012), (0.010, 0.014)], "plastique", axis="y", seg=24)
        fake = Rep(r, (0, 0, 0), True, -1)
        for i in range(6):
            blade(fake, ry - 0.036, fx, fz, 2 * math.pi * i / 6, 0.036, fr - 0.002, 0.052, "plastique")
        r.turn = None
        r.sweep([(fx + 0.03, ry - 0.095, fz + 0.02), (fx + 0.08, ry - 0.09, fz + 0.08), (fx + 0.12, ry - 0.045, z1 - 0.02), (fx + 0.12, ry + 0.01, z1 + 0.03)], 0.0040, "gaine", sides=8)
    r.label((w * 0.27, ry - 0.0165, z1 - 0.055), (0, -1, 0), (0, 0, 1), 0.075, "prudence")
    # durites : haute vers le boîtier de thermostat, basse vers la pompe
    if g.s["kind"] == "plat":
        hot, cold = f.at(0.05, 0.03, -0.10), f.at(L / 2 - 0.02, 0.10, -0.33)
        side = 1
    elif lengthwise:
        hot, cold = f.at(L / 2 - 0.010, 0.045, -0.105), f.at(L / 2 + 0.02, -0.055, -0.245)
        side = -1
    else:
        hot, cold = f.at(-L / 2 - 0.020, -0.030, -0.125), f.at(L / 2 - 0.055, 0.128, -0.330)
        side = -1
    # boîtier de thermostat, fixé au moteur
    r.shake = 1.0
    t = Vector(hot)
    way = Vector((0.0, 1.0, 0.25)).normalized()
    rot = Vector((0, 0, 1)).rotation_difference(way).to_matrix()
    r.lathe(t, [(0.032, -0.022), (0.032, -0.014), (0.024, -0.008), (0.018, 0.004), (0.017, 0.030)], "alu", seg=22, rot=rot)
    r.shake = 0.0
    top_ = (side * (w / 2 + 0.018), ry - 0.022, z1 - 0.040)
    a = t + way * 0.020
    r.lathe((top_[0], ry - 0.018, top_[2]), [(0.0185, -0.028), (0.0185, 0.0)], "plastique", axis="y", seg=18)
    lift = min(g.roof(ry - 0.12) - 0.030, max(a.z, top_[2]) + 0.012)
    r.hose([(top_[0], ry - 0.030, top_[2]), (top_[0], ry - 0.075, top_[2] + 0.004), (top_[0] * 0.80 + a.x * 0.2, ry - 0.125, lift), ((top_[0] + a.x) / 2, (ry + a.y) / 2 + 0.02, lift), tuple(a + way * 0.075), tuple(a)],
           0.0205, "durite", shake=(0.0, 1.0), sides=18)
    low = (-side * (w / 2 + 0.018), ry - 0.022, z0 + 0.045)
    r.lathe((low[0], ry - 0.018, low[2]), [(0.0185, -0.028), (0.0185, 0.0)], "plastique", axis="y", seg=18)
    r.hose([(low[0], ry - 0.030, low[2]), (low[0], ry - 0.080, low[2]), ((low[0] + cold.x) / 2, (ry + cold.y) / 2 + 0.04, low[2] - 0.005), (cold.x, cold.y + 0.06, cold.z), tuple(cold)], 0.0205, "durite", shake=(0.0, 1.0), sides=18)
    # chauffage : deux durites vers le tablier
    for i, dx in enumerate((0.055, 0.110)):
        end = (dx + 0.03, g.yc + 0.034, g.zc - 0.150)
        start = f.at(-L / 2 + 0.02 if not lengthwise else -L * 0.30, -0.095, -0.150)
        r.hose([tuple(start), tuple(start + f.way(0, -0.05, 0.02)), (end[0] + 0.01 * i, end[1] + 0.075, end[2] + 0.020), end], 0.0105, "durite", shake=(1.0, 0.0), sides=12)
    return r


def build_air_filter(g, e):
    a = Mec("air_filter")
    f, L, us, throat, top = e["frame"]
    lengthwise = g.s["kind"] != "travers"
    mouth = f.at(*throat)
    if g.s["feed"] == "carbu":
        # gros boîtier rond en tôle, posé sur le carburateur : couvercle, attaches, écrou papillon, trompe
        a.shake = 1.0
        c = mouth + Vector((0.0, 0.050, 0.004))
        r = 0.142
        a.lathe(c, [(0.050, 0.0), (r - 0.030, 0.001), (r - 0.010, 0.006), (r, 0.018), (r, 0.052), (r + 0.004, 0.054), (r + 0.004, 0.058), (r - 0.002, 0.061), (r - 0.012, 0.066), (r - 0.022, 0.066),
                    (r - 0.030, 0.062), (0.060, 0.062), (0.050, 0.066), (0.020, 0.066), (0.016, 0.064), (0.001, 0.064)], "acier_noir", seg=56)
        for i in range(4):
            t = 2 * math.pi * i / 4 + 0.5
            m = RZ(t)
            a.box(c + m @ Vector((r + 0.004, 0, 0.050)), (0.004, 0.014, 0.030), "zinc", bevel=0.001, rot=m, segments=1)
            a.box(c + m @ Vector((r - 0.006, 0, 0.0655)), (0.022, 0.012, 0.0025), "zinc", bevel=0.0008, rot=m, segments=1)
        a.lathe(c + Vector((0, 0, 0.064)), [(0.013, 0.0), (0.013, 0.003), (0.007, 0.004), (0.007, 0.012), (0.003, 0.014)], "zinc_jaune", seg=16)
        for way in (-1, 1):
            a.box(c + Vector((way * 0.011, 0, 0.074)), (0.014, 0.0035, 0.010), "zinc_jaune", bevel=0.0015, segments=1)
        a.label(c + Vector((0.0, 0.092, 0.0660)), (0, 0, 1), (0, -1, 0), 0.088, "filtre_air", height=0.026)
        a.label(c + Vector((-0.052, -0.030, 0.0632)), (0, 0, 1), (0, -1, 0), 0.060, "marque_" + g.c["brand"] if "marque_" + g.c["brand"] in detail.CELLS else "code")
        # trompe d'entrée d'air et tuyau d'air chaud en papier d'aluminium
        d = Vector((-0.80, 0.60, 0.0)).normalized()
        p0 = c + d * (r - 0.012) + Vector((0, 0, 0.034))
        a.sweep([p0, p0 + d * 0.06, p0 + d * 0.13 + Vector((-0.02, 0.02, -0.004)), p0 + d * 0.20 + Vector((-0.02, 0.06, -0.02))], [0.030, 0.029, 0.031, 0.034], "acier_noir", sides=18, flat=1.0)
        a.sweep([p0 + d * 0.075 + Vector((0, 0, -0.026)), p0 + d * 0.075 + Vector((0.005, 0.01, -0.07)), tuple(f.at(-L * 0.26, 0.205, -0.170))], 0.021, "soufflet", sides=14, n=12)
        a.sweep([c + Vector((r * 0.70, -0.09, 0.030)), c + Vector((r * 0.9 + 0.02, -0.10, 0.035)), tuple(f.at(L * 0.36, -0.10, -0.02))], 0.0085, "durite", sides=12)
        return a
    # boîtier en plastique : bac, couvercle nervuré, grenouillères, trompe, conduit annelé vers le papillon
    round_side = 1 if lengthwise else -1
    ax = round_side * (g.half - 0.150)
    ay = g.yf - (0.275 if not lengthwise else 0.215)
    if g.s["kind"] == "travers" and abs(ay - g.ay) < 0.20:
        ay = max(ay, g.ay + 0.215)
        ay = min(ay, g.yf - 0.150)
    az = min(g.roof(ay + 0.10), g.b.skin_z(abs(ax) + 0.06, ay + 0.10)) - 0.045
    sx, sy = 0.200, 0.190
    a.slab(rounded(sx - 0.008, sy - 0.008, 0.020), 0.0, 0.115, "plastique", lambda x, y, h: (ax + x, ay + y, az - 0.165 + h))
    a.slab(rounded(sx + 0.008, sy + 0.008, 0.022), 0.0, 0.010, "plastique", lambda x, y, h: (ax + x, ay + y, az - 0.055 + h), bevel=0.002)
    a.slab(rounded(sx, sy, 0.022), 0.0, 0.040, "plastique", lambda x, y, h: (ax + x, ay + y, az - 0.045 + h), bevel=0.010, seg=3)
    for i in range(7):
        a.box((ax - 0.066 + i * 0.022, ay - 0.028, az - 0.003), (0.0055, 0.112, 0.006), "plastique", bevel=0.0015, segments=1)
    a.label((ax, ay + 0.060, az - 0.0045), (0, 0, 1), (0, -1, 0), 0.115, "filtre_air", height=0.036)
    for qx, qy in ((-1, 0.4), (1, 0.4), (-1, -0.4), (1, -0.4), (0.4, 1), (-0.4, 1)):
        side_ = abs(qx) == 1
        at = (ax + qx * (sx / 2 + 0.005) if side_ else ax + qx * sx * 0.6, ay + qy * sy * 0.6 if side_ else ay + qy * (sy / 2 + 0.005), az - 0.050)
        a.box(at, (0.003, 0.015, 0.036) if side_ else (0.015, 0.003, 0.036), "zinc", bevel=0.0008, segments=1)
        a.box((at[0], at[1], at[2] + 0.014), (0.008, 0.017, 0.005) if side_ else (0.017, 0.008, 0.005), "zinc", bevel=0.001, segments=1)
    # prise d'air derrière la calandre
    a.sweep([(ax * 0.86, ay + sy / 2 - 0.004, az - 0.105), (ax * 0.80, ay + sy / 2 + 0.05, az - 0.105), (ax * 0.70, g.yf - 0.005, az - 0.090)], [0.034, 0.032, 0.036], "plastique", sides=18, flat=1.25)
    # débitmètre et conduit
    inner = -round_side
    start = Vector((ax, ay - sy / 2, az - 0.028)) if not lengthwise else Vector((ax + inner * sx / 2, ay - 0.045, az - 0.028))
    d = Vector((0, -1, 0)) if not lengthwise else Vector((inner, 0, 0))
    turbo = e.get("turbo_mouth")
    goal = Vector(turbo) if turbo is not None else mouth
    out = -f.way(1, 0, 0) if turbo is None else f.way(1, 0, 0)
    if g.s["kind"] == "plat" and turbo is None:
        out = f.way(1, 0, 0)
    a.lathe(start + d * 0.022, [(0.034, -0.022), (0.034, 0.022)], "alu", seg=22, rot=Vector((0, 0, 1)).rotation_difference(d).to_matrix())
    a.box(start + d * 0.022 + Vector((0, 0, 0.036)), (0.050, 0.050, 0.020), "plastique_lisse", bevel=0.004)
    a.plug(start + d * 0.022 + Vector((0, 0, 0.056)), (0, 0, 1), (0.024, 0.016, 0.020), "plastique_gris", up=(0, 1, 0))
    p0 = start + d * 0.040
    roof = lambda q: min(q.z, g.roof(q.y) - 0.048)
    m1, m2 = p0 + d * 0.07, goal + out * 0.075
    line = [p0, m1, (m1 + m2) / 2, m2, goal + out * 0.004]
    for q in line[1:4]:
        q.z = min(max(q.z, goal.z * 0.5 + p0.z * 0.5), g.roof(q.y) - 0.046)
    pts = a.sweep(line, 0.0335, "durite", sides=20, shake=(0.0, 1.0), n=11)
    for i in range(6, len(pts) - 7):
        k = (pts[i + 1] - pts[i - 1]).normalized()
        if i % 2 == 0:
            a.shake = i / len(pts)
            a.torus(pts[i], 0.0345, 0.0036, "durite", seg=20, sub=6, rot=Vector((0, 0, 1)).rotation_difference(k).to_matrix())
    for i, sh in ((1, 0.0), (len(pts) - 2, 1.0)):
        a.shake = sh
        k = (pts[i + (1 if i == 1 else 0)] - pts[i - (0 if i == 1 else 1)]).normalized()
        a.clamp(pts[i], k, 0.0345)
    a.shake = 0.0
    a.hose([tuple(pts[len(pts) // 2] + Vector((0, 0, 0.030))), tuple(pts[len(pts) // 2] + Vector((0.01, -0.02, 0.050))), tuple(f.at(L * 0.10, -0.08, top + 0.030)), tuple(f.at(L * 0.12, -0.03, top - 0.004))] if g.s["kind"] != "plat" else
           [tuple(pts[len(pts) // 2]), tuple(pts[len(pts) // 2] + Vector((0.01, -0.03, 0.02))), tuple(f.at(0.10, 0.10, -0.03))], 0.0095, "durite", shake=(0.4, 1.0), sides=12)
    return a


def volute(p, center, axis, radius, r0, r1, mat, turn=0.0, tail=None, hand=1):
    """Escargot de turbo : tube qui grossit en s'enroulant, puis sort tout droit."""
    ax = Vector(axis).normalized()
    u = ax.orthogonal().normalized()
    v = ax.cross(u)
    n = 40
    pts, radii = [], []
    for i in range(n + 1):
        t = i / n
        a = turn + hand * 2 * math.pi * t * 0.96
        r = r0 + (r1 - r0) * t
        pts.append(Vector(center) + (u * math.cos(a) + v * math.sin(a)) * (radius + r * 0.62))
        radii.append(r)
    if tail:
        d = (pts[-1] - pts[-2]).normalized()
        for i in range(1, 6):
            pts.append(pts[n] + d * tail * i / 5)
            radii.append(r1 * (1 + 0.04 * i))
    p.sweep(pts, radii, mat, sides=16, n=1)
    return pts[-1], (pts[-1] - pts[-2]).normalized()


def build_turbo(g, e):
    t = Mec("turbo")
    t.shake = 1.0
    f, L, us, throat, top = e["frame"]
    h = f.on(t)
    six = g.s["kind"] == "six"
    flat = g.s["kind"] == "plat"
    twins = [(0.13, 0.0), (-0.16, 0.0)] if six else [(0.0, 0.0)]
    mouth = None
    for k, (u0, dw) in enumerate(twins):
        cv, cw = (0.262, -0.235) if not flat else (0.0, 0.0)
        cu = u0
        if flat:
            cu, cv, cw = -L / 2 - 0.115, 0.150, -0.100
        axis = h.way(1, 0, 0)
        c = h.at(cu, cv, cw)
        t.heat = 0.95
        # carter de turbine en fonte, rouge de rouille et de chaleur
        hot = c - axis * 0.048
        volute(t, hot, axis, 0.030, 0.014, 0.027, "echappement", turn=1.0, tail=0.03)
        t.lathe(hot, [(0.046, -0.030), (0.049, -0.026), (0.049, -0.018), (0.040, -0.014), (0.044, 0.0), (0.040, 0.016), (0.030, 0.020)], "echappement", seg=28, rot=Vector((0, 0, 1)).rotation_difference(axis).to_matrix())
        t.heat = 0.7
        t.sweep([hot - axis * 0.028, hot - axis * 0.075, hot - axis * 0.110 + Vector((0, 0, -0.05)), hot - axis * 0.115 + Vector((0, 0, -0.17))], [0.036, 0.034, 0.032], "echappement", sides=18)
        rot = Vector((0, 0, 1)).rotation_difference(axis).to_matrix()
        # corps central, bride en V, arrivée et retour d'huile
        t.lathe(c, [(0.036, -0.026), (0.040, -0.022), (0.040, -0.016), (0.026, -0.012), (0.026, 0.012), (0.034, 0.016), (0.034, 0.022)], "fonte", seg=24, rot=rot)
        t.clamp(c - axis * 0.022, axis, 0.041, "acier")
        # compresseur en alu usiné
        cold = c + axis * 0.046
        t.heat = 0.5
        end, way = volute(t, cold, axis, 0.032, 0.012, 0.024, "alu", turn=2.2, tail=0.022)
        t.lathe(cold, [(0.044, -0.020), (0.050, -0.016), (0.050, -0.008), (0.040, -0.004), (0.036, 0.018), (0.034, 0.046), (0.0365, 0.050), (0.0365, 0.056), (0.030, 0.056), (0.026, 0.030)], "alu_fin", seg=30, rot=rot, caps=False)
        t.lathe(cold + axis * 0.024, [(0.028, 0.0), (0.028, 0.001)], "ombre", seg=24, rot=rot)
        for i in range(8):
            a = 2 * math.pi * i / 8
            t.box(cold + rot @ Vector((math.cos(a) * 0.014, math.sin(a) * 0.014, 0.030)), (0.022, 0.0016, 0.012), "alu_fin", rot=rot @ RZ(a) @ RX(0.7))
        t.lathe(cold + axis * 0.030, [(0.005, 0.0), (0.005, 0.012), (0.003, 0.014)], "zinc_jaune", seg=6, rot=rot)
        for i in range(6):
            a = 2 * math.pi * i / 6
            t.bolt(cold + rot @ Vector((math.cos(a) * 0.046, math.sin(a) * 0.046, -0.008)), axis, 0.0045, 0.004, "zinc_jaune")
        # poumon de régulation, sa tige et sa durite
        w0 = c + axis * 0.030 + Vector((0, 0, 0.078)) + f.way(0, 0.018, 0)
        t.lathe(w0, [(0.010, -0.020), (0.026, -0.016), (0.030, -0.010), (0.031, 0.0), (0.030, 0.008), (0.022, 0.018), (0.006, 0.020)], "zinc_jaune", seg=26, rot=rot)
        t.sweep([w0 - axis * 0.020, w0 - axis * 0.075 + Vector((0, 0, -0.012))], 0.0030, "acier", sides=8, n=1)
        t.sweep([w0 + axis * 0.020, w0 + axis * 0.036, w0 + axis * 0.040 + Vector((0, 0, -0.03)), end + Vector((0, 0, 0.022))], 0.0042, "silicone_bleue" if g.car.name in ("rallye", "zenith") else "durite", sides=8)
        t.sweep([c + Vector((0, 0, 0.026)), c + Vector((0, 0, 0.060)), c - f.way(0, 0.07, 0) + Vector((0, 0, 0.09)), h.at(cu * 0.8, 0.105 if not flat else 0.05, -0.115)], 0.0045, "tresse", sides=8)
        t.sweep([c - Vector((0, 0, 0.026)), c - Vector((0, 0, 0.09)), h.at(cu, 0.116 if not flat else 0.10, -0.370)], 0.0090, "acier_noir", sides=10)
        t.label(cold + Vector((0, 0, 0.0495)) - axis * 0.004, (0, 0, 1), f.way(0, 1, 0), 0.030, "turbo", height=0.012)
        if k == 0:
            mouth = cold + axis * 0.058
            out, away = end, way
        elif six:
            # le second souffle dans le même tuyau
            t.sweep([end, end + way * 0.05, (end + out) / 2 + Vector((0, 0, 0.06)), out + away * 0.05], 0.022, "alu_fin", sides=16)
    # refoulement : échangeur sur le dessus (à plat) ou tuyau poli jusqu'au papillon
    tb = h.at(*throat)
    rubber = {"kaze": "durite", "zenith": "silicone_bleue", "rallye": "durite", "tempesta": "durite_rouge", "coupe": "durite"}.get(g.car.name, "durite")
    if flat:
        c = h.at(-L / 2 - 0.060, -0.030, 0.052)
        sx, sy = 0.400, 0.190
        cz = min(c.z, g.roof(c.y + 0.02) - 0.055)
        for way in (1, -1):
            rows = [[(c.x + x, c.y + y, cz + way * 0.030) for y in np.linspace(-sy / 2, sy / 2, 5)] for x in np.linspace(-sx / 2, sx / 2, 9)]
            t.grid(rows, "ailettes", flip=way < 0)
        for i in range(11):
            t.box((c.x, c.y - sy / 2 + i * sy / 10, cz), (sx, 0.004, 0.061), "alu_fin")
        for way in (-1, 1):
            t.slab(rounded(0.060, sy + 0.010, 0.020), 0.0, 0.066, "alu", lambda a, b, q: (c.x + way * (sx / 2 + 0.028) + a, c.y + b, cz - 0.033 + q), bevel=0.012, seg=3)
        t.hose([tuple(out), tuple(out + away * 0.05), (c.x + sx / 2 + 0.05, c.y - 0.02, cz - 0.08), (c.x + sx / 2 + 0.035, c.y, cz - 0.030)], 0.026, rubber)
        t.hose([(c.x - sx / 2 - 0.030, c.y + sy / 2 - 0.02, cz), (c.x - sx / 2 - 0.02, c.y + sy / 2 + 0.06, cz - 0.004), tuple(tb + Vector((-0.10, 0.02, 0.01))), tuple(tb)], 0.030, rubber, sides=18)
        t.label((c.x, c.y + sy / 2 - 0.028, cz + 0.0325), (0, 0, 1), (0, -1, 0), 0.080, "turbo", height=0.030)
    else:
        roof = lambda q: Vector((q.x, q.y, min(q.z, g.roof(q.y) - 0.040)))
        around = L / 2 + 0.115 if g.s["kind"] in ("long", "six") else -L / 2 - 0.085
        inlet = h.at(throat[0], throat[1], throat[2])
        if g.s["kind"] in ("long", "six"):
            a = roof(h.at(L / 2 + 0.020, 0.170, 0.0))
            b = roof(h.at(L / 2 + 0.075, 0.0, 0.010))
            c = roof(h.at(L / 2 + 0.020, -0.215, 0.012))
            d = roof(h.at(0.0, -0.300, 0.020))
            path = [out, out + away * 0.05, a, b, c, d, roof(h.at(throat[0] - 0.060, throat[1] - 0.030, throat[2])), inlet]
        else:
            path = [out, out + away * 0.05, roof(h.at(-L * 0.18, 0.215, 0.012)), roof(h.at(-L / 2 - 0.080, 0.130, 0.020)), roof(h.at(-L / 2 - 0.120, -0.060, 0.022)), roof(h.at(throat[0] - 0.055, throat[1], throat[2] + 0.006)), inlet]
        pts = t.sweep(path, 0.0265, "alu_fin", sides=18, n=9)
        for i in (3, len(pts) // 2, len(pts) - 6):
            seg_ = pts[max(i - 2, 0):i + 3]
            d = (seg_[-1] - seg_[0]).normalized()
            t.sweep(seg_, 0.0305, rubber, sides=18, n=2)
            for q, w in ((seg_[0], 1), (seg_[-1], -1)):
                t.clamp(q + d * w * 0.010, d, 0.0310, "acier")
        # soupape de décharge
        q = pts[len(pts) * 2 // 3]
        t.lathe(q + Vector((0, 0, 0.026)), [(0.014, 0.0), (0.014, 0.012), (0.024, 0.014), (0.024, 0.034), (0.018, 0.040), (0.006, 0.041)], "alu_fin" if g.car.name != "kaze" else "plastique_lisse", seg=24)
    e["turbo_mouth"] = tuple(mouth)
    return t


def build(name, out_dir, quick=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    detail._fonts.clear()
    random.seed(sum(map(ord, name)))
    car = Gabarit(name)
    style = STYLES[name]
    g = Bay(car, style)
    bay, towers = build_bay(g)
    e = flat_engine(g) if style["kind"] == "plat" else inline_engine(g, style.get("count", 6 if style["kind"] == "six" else 4))
    turbo = build_turbo(g, e)
    mouth = e.pop("turbo_mouth")
    factory = style.get("factory", False) or name in ("coupe", "rallye", "kaze", "moineau", "tempesta", "zenith")
    if factory:
        e["turbo_mouth"] = mouth
    parts = [bay, e["engine"], e["spark_plugs"], build_battery(g, e), build_radiator(g, e), build_air_filter(g, e), e["alternator"], turbo]
    objects = [p.build(sharp_angle=42) for p in parts]
    if not quick:
        turbo_ob = objects[-1]
        turbo_ob.hide_render = not factory
        detail.bake(objects[:-1])
        turbo_ob.hide_render = False
        detail.bake([turbo_ob])
    path = os.path.join(out_dir, name + ".glb")
    detail.export(objects, path)
    f = e["frame"][0]
    info = {"axe": "z" if f.long else "x", "roulis": [round(v, 4) for v in (f.o.x, f.o.z - 0.33, -f.o.y)], "couleurs": style["colors"],
            "chaud": [round(v, 4) for v in (f.o.x, f.o.z, -f.o.y)], "long": round(e["frame"][1], 3), "vilebrequin": 0.066}
    tris = {o.name: sum(len(q.vertices) - 2 for q in o.data.polygons) for o in objects}
    print(name, sum(tris.values()), tris, "%.1f Mo" % (os.path.getsize(path) / 1e6))
    return info


def main():
    project = sys.argv[1]
    out = os.path.join(project, "assets", "cars", "meca")
    os.makedirs(out, exist_ok=True)
    names = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(STYLES)
    path = os.path.join(out, "meca.json")
    data = json.load(open(path)) if os.path.exists(path) else {}
    for name in names:
        data[name] = build(name, out, "--quick" in sys.argv)
    json.dump(data, open(path, "w"), indent=1, sort_keys=True)
    detail.write_palette(os.path.join(out, "palette.json"))


if __name__ == "__main__":
    main()
