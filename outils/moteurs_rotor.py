"""Moteurs à rotors (13B, 20B), pièce par pièce, pour l'établi du garage.

Pas de cylindres : des triangles bombés tournent dans des chambres en forme de huit, prises entre des flasques en fonte. Les cotes sont les
vraies : rayon générateur 105 mm, excentricité 15 mm, rotors de 80 mm. La pointe d'un rotor suit exactement la paroi de sa chambre, parce
qu'il tourne trois fois moins vite que l'arbre (voir _rotor() dans motor_model.gd).

Usage : python3 moteurs_rotor.py <fiches.json> <dossier de sortie> [--only 13b] [--quick]        (puis _range_moteurs.tscn, comme les autres)
"""
import json
import math
import os
import random
import sys
import time

import numpy as np
from manifold3d import CrossSection, JoinType, Manifold

import detail                             # charge Blender : doit précéder mathutils
import fonderie as fo
import moteurs_annexes as annexes
import moteurs_pieces as pieces
from detail import hull
from fonderie import Moule, Piece, arc, block, box, carve, drill, join, mark, path, plate, prism, rod, turned
from mathutils import Vector

E, RAY, WIDE = 0.015, 0.105, 0.080        # excentricité, rayon générateur, épaisseur d'un rotor
IRON, NOSE, TAIL = 0.050, 0.048, 0.052    # flasque du milieu, de devant, de derrière
FACE = -0.118                             # plan des brides d'admission et d'échappement
PORT = (-0.052, 0.060)                    # hauteur des sorties d'échappement et des entrées d'air
PLUGS = (-0.020, 0.030)                   # bougies : celle qui allume, celle qui finit
STUDS = (0, 20, 37, 51, 85, 124, 141, 158, 180, 200, 215, 254, 273, 290, 320, 340)      # tirants, en degrés depuis le haut
PHASES = {2: (0.0, 180.0), 3: (0.0, 240.0, 120.0)}


# --- la chambre et le rotor, à plat ---------------------------------------------------------------------------------------------
def on_wall(degrees, off=0.0):
    """Point de la paroi (grand axe debout), écarté de off vers l'extérieur."""
    f = math.radians(degrees)
    x, y = RAY * math.sin(f) + E * math.sin(3 * f), RAY * math.cos(f) + E * math.cos(3 * f)
    dx, dy = RAY * math.cos(f) + 3 * E * math.cos(3 * f), -RAY * math.sin(f) - 3 * E * math.sin(3 * f)
    l = math.hypot(dx, dy)
    return x - dy / l * off, y + dx / l * off


def wall(off=0.0, n=150):
    return [on_wall(-360.0 * i / n, off) for i in range(n)]


def section(points):
    q = np.array(points, float)
    if (q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum() < 0:
        q = q[::-1]
    return CrossSection([[tuple(p) for p in q.tolist()]])


def disc(x, y, r, n=24):
    return section([(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n)) for i in range(n)])


def grow(c, r):
    return c.offset(r, JoinType.Round, 2.0, 24)


def pull(c, z0, z1, mat):
    return mark(c.extrude(z1 - z0), mat).translate((0, 0, z0))


def outline():
    """Contour des carters et des flasques : la chambre et ses parois, posées sur deux pieds larges pour le carter d'huile."""
    c = section(wall(0.0235)) + section([(-0.098, -0.150), (0.098, -0.150), (0.098, -0.095), (-0.098, -0.095)])
    c = grow(grow(c, 0.014), -0.014)
    return max((np.array(p) for p in c.to_polygons()), key=len)


def rotor_shape(gap=0.0, n=26):
    """Contour du rotor, une pointe en haut ; gap le rentre."""
    top, mid = RAY - 0.0011 - gap, RAY - 2 * E - 0.0006 - gap
    half, low = top * math.sin(math.pi / 3), top * math.cos(math.pi / 3)
    s = mid - low
    big = (half * half + s * s) / (2 * s)
    turn = math.asin(half / big)
    out = []
    for k in range(3):
        way = math.radians(60 + 120 * k)
        for i in range(n):
            a = -turn + 2 * turn * i / n
            u, v = big * math.sin(a), big * math.cos(a) - (big - mid)
            out.append((v * math.sin(way) + u * math.cos(way), v * math.cos(way) - u * math.sin(way)))
    return out


def gear(teeth, pitch, inner):
    """Denture : pignon fixe ou couronne du rotor (dents vers l'intérieur)."""
    out = []
    deep = 2 * pitch / teeth
    for i in range(teeth):
        for f, h in ((-0.30, -1.0), (-0.15, 0.85), (0.15, 0.85), (0.30, -1.0)):
            a = 2 * math.pi * (i + (f if not inner else f + 0.5)) / teeth
            r = pitch + (h if not inner else -h) * deep * 0.95
            out.append((r * math.cos(a), r * math.sin(a)))
    return out


# --- le moteur -----------------------------------------------------------------------------------------------------------------------
class Rotatif:
    kind, diesel, same = "R", False, False

    def __init__(self, code, spec, count):
        self.code, self.count, self.look = code, count, pieces.LOOK[code]
        self.B, self.S, self.W, self.sk, self.deep = RAY, 2 * E, 0.098, -0.150, 0.098
        long = NOSE + count * WIDE + (count - 1) * IRON + TAIL
        self.zf, self.zr = long / 2, -long / 2
        self.zc = [self.zf - NOSE - WIDE / 2 - k * (WIDE + IRON) for k in range(count)]
        self.back = [k > 0 for k in range(count)]            # couronne vers l'arrière, sauf le premier rotor
        self.phase = PHASES[count]
        self.tail = self.zr - 0.016
        self.edge = outline()
        self.pieces, self.info = {}, {}
        # une lumière d'admission par face de rotor : (z, sens vers le rotor, numéro du rotor, rayon du conduit)
        self.ports = []
        for k, z in enumerate(self.zc):
            for s in (1, -1):
                end = (k == 0 and s > 0) or (k == count - 1 and s < 0)
                self.ports.append((z + s * (WIDE / 2 + (0.026 if end else 0.0115)), -s, k + 1, 0.0150 if end else 0.0112))

    def rings(self):
        """Passages d'eau autour de la chambre, entre les tirants."""
        c = section(wall(0.0205)) - section(wall(0.0085))
        for a in STUDS:
            c = c - disc(*on_wall(a, 0.0165), 0.0112)
        c = c - section([(0.0, 0.0)] + [on_wall(a, 0.06) for a in range(216, 253, 4)])
        c = c - section([(0.08, PLUGS[0] - 0.013), (0.14, PLUGS[0] - 0.013), (0.14, PLUGS[1] + 0.013), (0.08, PLUGS[1] + 0.013)])
        c = c - section([(-0.14, PORT[1] - 0.018), (-0.06, PORT[1] - 0.018), (-0.06, PORT[1] + 0.016), (-0.14, PORT[1] + 0.016)])
        return grow(grow(c, -0.0014), 0.0014)

    # --- carters des rotors ---
    def bloc(self):
        h = WIDE / 2
        mo = Moule((-0.128, -0.153, -h - 0.004), (0.124, 0.146, h + 0.004), fo.STEP)
        mo.add(prism(self.edge, -h - 0.003, h + 0.003, 0.002), 0)
        rib = [q for q in fo_grow(self.edge, 0.0042)]
        for z in (-0.024, 0.0, 0.024):
            mo.add(prism(rib, z - 0.0026, z + 0.0026, 0.0018), 0.004)
        for a in STUDS:
            x, y = on_wall(a, 0.0168)
            mo.add(rod((x, y, -h - 0.002), (x, y, h + 0.002), 0.0112, edge=0.001), 0.004)
        for y in PLUGS:
            mo.add(rod((0.090, y * 0.8, 0), (0.1185, y, 0), 0.0145, edge=0.002), 0.006)
        mo.add(box((-0.106, PORT[0], 0), (0.032, 0.066, 0.070), 0.006), 0.008)
        mo.add(prism([(-0.098, -0.150), (0.098, -0.150), (0.098, -0.141), (-0.098, -0.141)], -h, h, 0.002), 0.004)
        s = mo.solid("alu", 0.0004)
        cut = [block((-1, -1, h), (1, 1, 1), "usine"), block((-1, -1, -1), (1, 1, -h), "usine"), block((-1, -1, -1), (1, self.sk, 1), "usine"),
               block((-1, -1, -1), (FACE, 1, 1), "usine"), block((0.1172, -1, -1), (1, 1, 1), "usine")]
        cut.append(plate(wall(0.0012), -0.1, 0.1, "chrome"))
        cut.append(pull(self.rings(), -0.1, 0.1, "ombre"))
        cut.append(drill((FACE - 0.02, PORT[0], 0), (-0.070, PORT[0] + 0.004, 0), 0.0185, "suie", seg=30))
        for a in STUDS:
            x, y = on_wall(a, 0.0165)
            cut.append(drill((x, y, -0.1), (x, y, 0.1), 0.0062, "ombre", seg=12))
        for y in PLUGS:
            cut.append(drill((0.13, y * 1.02, 0), (0.082, y * 0.78, 0), 0.0068, "usine", seg=16))
        for w in (-1, 1):
            cut.append(drill((FACE - 0.01, PORT[0], w * 0.0285), (FACE + 0.016, PORT[0], w * 0.0285), 0.0040, "ombre", seg=10))
        self.pieces["carter_rotor"] = Piece("carter_rotor").put(carve(s, cut))

    # --- flasques et lumières ---
    def lumiere(self, style):
        """Trou découvert par le flanc du rotor, vu de l'avant."""
        if style == "origine":
            return section([(-0.0845, 0.030), (-0.0835, 0.052), (-0.0745, 0.0695), (-0.0600, 0.0705), (-0.0565, 0.0530), (-0.0610, 0.0345)])
        big = section([(-0.0868, 0.024), (-0.0862, 0.052), (-0.0770, 0.0765), (-0.0560, 0.0900), (-0.0430, 0.0800), (-0.0500, 0.0560), (-0.0600, 0.0350)])
        if style == "elargies":
            return big
        wide, a, b = (-0.0012, 292, 331) if style == "pont" else (0.0034, 286, 338)      # « sourcil », derrière un pont de fonte
        brow = [on_wall(q, wide) for q in range(a, b, 3)] + [on_wall(q, -0.0068) for q in range(b - 1, a - 1, -3)]
        return grow(big, -0.0022) + section(brow)

    def flasque(self, z0, z1, ports, style, hole):
        """Une flasque entre z0 et z1. ports : [(z du conduit, sens du rotor, rayon)]."""
        mid = (z0 + z1) / 2
        mo = Moule((-0.128, -0.153, z0 - 0.004), (0.122, 0.146, z1 + 0.004), fo.STEP)
        mo.add(prism(fo_grow(self.edge, -0.0030), z0 - 0.003, z1 + 0.003, 0.002), 0)
        for z in (z0 + 0.0065, z1 - 0.0065):              # bords pleins, creux au milieu
            mo.add(prism(self.edge, z - 0.0085, z + 0.0085, 0.002), 0.004)
        for a in STUDS:
            x, y = on_wall(a, 0.0165)
            mo.add(rod((x, y, z0 - 0.002), (x, y, z1 + 0.002), 0.0112, edge=0.001), 0.004)
        for z, way, r in ports:
            mo.add(box((-0.106, PORT[1], z), (0.034, 2 * r + 0.018, 2 * r + 0.0135), 0.005), 0.006)
        for w in (-1, 1):                                 # bossages des supports moteur
            mo.add(box((w * 0.099, -0.118, mid), (0.028, 0.050, min(z1 - z0 - 0.006, 0.042)), 0.005), 0.006)
        s = mo.solid("fonte", 0.0004)
        cut = [block((-1, -1, z1), (1, 1, 2), "poli"), block((-1, -1, -2), (1, 1, z0), "poli"), block((-1, -1, -2), (1, self.sk, 2), "usine"),
               block((-1, -1, -2), (FACE, 1, 2), "usine"), drill((0, 0, z0 - 0.1), (0, 0, z1 + 0.1), hole, "usine", seg=56)]
        first, last = z1 >= self.zf - 1e-6, z0 <= self.zr + 1e-6
        water = self.rings()
        cut.append(pull(water, z0 + 0.012 if last else z0 - 0.1, z1 - 0.012 if first else z1 + 0.1, "ombre"))
        for a in STUDS:
            x, y = on_wall(a, 0.0165)
            cut.append(drill((x, y, z0 - 0.1), (x, y, z1 + 0.1), 0.0062, "ombre", seg=12))
        shape = self.lumiere(style)
        for z, way, r in ports:
            wide = r * (1.0 if style == "origine" else 1.10)
            cut.append(drill((FACE - 0.01, PORT[1], z), (-0.074, PORT[1] - 0.006, z), wide, "alu_fin" if style != "origine" else "suie", seg=24))
            end = z1 + 0.05 if way > 0 else z0 - 0.05
            cut.append(pull(shape, min(z - way * r * 0.5, end), max(z - way * r * 0.5, end), "alu_fin" if style != "origine" else "suie"))
        return carve(s, cut)

    def culasse(self):
        """Les flasques : devant, au milieu, derrière. C'est par leurs lumières que le moteur respire."""
        spans = {"av": (self.zf - NOSE, self.zf), "mi": (self.zc[0] - WIDE / 2 - IRON, self.zc[0] - WIDE / 2), "ar": (self.zr, self.zr + TAIL)}
        for where, (z0, z1) in spans.items():
            mine = [(z, way, r) for z, way, k, r in self.ports if z0 < z < z1]
            for style in ("origine", "elargies", "pont", "pont_j"):
                name = "flasque_%s_%s" % (where, style)
                self.pieces[name] = Piece(name).put(self.flasque(z0, z1, mine, style, 0.0455 if where == "mi" else 0.0400))

    # --- arbre excentrique, pignons fixes, paliers ---
    def arbre(self):
        snout, tail = self.zf + 0.115, self.tail
        s = drill((0, 0, self.zr + 0.006), (0, 0, self.zf + 0.020), 0.0214, "poli", seg=44)
        for k, z in enumerate(self.zc):
            c, q = fo.rot(self.phase[k])
            x, y = q * E, c * E
            s = s + drill((x, y, z - 0.034), (x, y, z + 0.034), 0.0368, "poli", seg=60)
            for w in (-1, 1):
                s = s + drill((x * 0.85, y * 0.85, z + w * 0.034), (x * 0.6, y * 0.6, z + w * 0.040), 0.0325, "forge", r1=0.027, seg=40)
            s = s - drill((x * 3.2, y * 3.2, z), (x, y, z), 0.0030, "ombre", seg=10)
        s = s + drill((0, 0, self.zf + 0.018), (0, 0, snout), 0.0173, "usine", seg=36)
        s = s - block((-0.0025, 0.0150, self.zf + 0.035), (0.0025, 0.03, snout - 0.01), "ombre")
        s = s - drill((0, 0, snout - 0.03), (0, 0, snout + 0.01), 0.0065, "ombre", seg=12)
        s = s + drill((0, 0, self.zr + 0.008), (0, 0, tail), 0.0395, "usine", seg=52)
        for i in range(8):
            a = math.pi * i / 4
            s = s - drill((0.031 * math.cos(a), 0.031 * math.sin(a), tail - 0.01), (0.031 * math.cos(a), 0.031 * math.sin(a), tail + 0.012), 0.0050, "ombre", seg=10)
        s = s - drill((0, 0, tail - 0.01), (0, 0, tail + 0.018), 0.011, "usine", seg=20)
        self.pieces["vilebrequin"] = Piece("vilebrequin").put(s)
        # pignons fixes : ils obligent le rotor à tourner trois fois moins vite que l'arbre
        a, b, out = 0.014, WIDE / 2 + 0.002, WIDE / 2 + 0.024
        s = plate(gear(34, 2 * E, False), a, b, "usine") + drill((0, 0, b - 0.002), (0, 0, out), 0.0385, "forge", seg=48)
        self.pieces["pignon_fixe"] = Piece("pignon_fixe").put(s - drill((0, 0, -0.1), (0, 0, 0.1), 0.0240, "usine", seg=40), refine=0)
        ring = drill((0, 0, a + 0.001), (0, 0, out - 0.001), 0.0241, "bronze", seg=40) - drill((0, 0, -1), (0, 0, 1), 0.0216, "bronze", seg=40)
        ring = ring - drill((0, 0, (a + out) / 2 - 0.0015), (0, 0, (a + out) / 2 + 0.0015), 0.0226, "ombre", seg=40)
        self.pieces["coussinet_rotor"] = Piece("coussinet_rotor").put(ring, refine=0)

    # --- rotor et segments, centre à l'origine, couronne vers l'avant ---
    def rotor(self):
        h = WIDE / 2 - 0.0004
        s = plate(rotor_shape(), -0.06, 0.06, "suie") ^ block((-1, -1, -h), (1, 1, h), "usine")
        for k in range(3):                                # cuvette de combustion au milieu de chaque face
            a = math.radians(60 + 120 * k)
            r = RAY - 2 * E - 0.0006
            tub = mark(Manifold.sphere(1.0, 40).scale((0.047, 0.0075, 0.021)), "suie").rotate((0, 0, -(60 + 120 * k)))
            s = s - tub.translate((r * math.sin(a), r * math.cos(a), 0))
        s = s - drill((0, 0, -0.1), (0, 0, 0.1), 0.0400, "fonte", seg=56)
        s = s - drill((0, 0, 0.0125), (0, 0, 0.1), 0.0530, "fonte", seg=56) - drill((0, 0, -0.1), (0, 0, -h + 0.010), 0.0500, "fonte", seg=56)
        s = s + (drill((0, 0, -0.030), (0, 0, 0.0115), 0.0402, "usine", seg=56) - drill((0, 0, -0.1), (0, 0, 0.1), 0.0386, "usine", seg=56))
        s = s + (drill((0, 0, -0.029), (0, 0, 0.0110), 0.0388, "bronze", seg=56) - drill((0, 0, -0.1), (0, 0, 0.1), 0.0371, "bronze", seg=56))
        s = s + (drill((0, 0, 0.0130), (0, 0, 0.0330), 0.0532, "forge", seg=56) - plate(gear(51, 3 * E, True), -0.1, 0.1, "usine"))
        for w in (-1, 1):
            for r in (0.0560, 0.0595):                    # deux segments racleurs d'huile, dans leurs gorges
                groove = drill((0, 0, w * h), (0, 0, w * (h - 0.0016)), r + 0.0011, "ombre", seg=56) - drill((0, 0, w * (h + 0.01)), (0, 0, w * (h - 0.01)), r - 0.0011, "ombre", seg=56)
                s = s - groove
                s = s + (drill((0, 0, w * (h - 0.0017)), (0, 0, w * h), r + 0.0006, "poli", seg=56) - drill((0, 0, w * (h + 0.01)), (0, 0, w * (h - 0.01)), r - 0.0006, "poli", seg=56))
            for k in range(3):                            # poches d'allègement vers chaque pointe, et de part et d'autre
                a = math.radians(120 * k)
                pocket = section([(-0.0105, 0.0680), (0.0105, 0.0680), (0.0062, 0.0835), (-0.0062, 0.0835)])
                pocket = grow(grow(pocket, -0.0025), 0.0025).rotate(-120 * k)
                s = s - pull(pocket, w * h - 0.022, w * h + 0.022, "fonte")
                for q in (-1, 1):
                    b = a + q * math.radians(31)
                    s = s - drill((0.0665 * math.sin(b), 0.0665 * math.cos(b), w * h), (0.0665 * math.sin(b), 0.0665 * math.cos(b), w * (h - 0.016)), 0.0050, "fonte", seg=18)
        self.pieces["rotor"] = Piece("rotor").put(s)

    def segments(self):
        """Segments d'arête, de coin et de côté : la partie fragile du rotatif."""
        h = WIDE / 2 - 0.0003
        p = Piece("aretes")
        side = section(rotor_shape(0.0036)) - section(rotor_shape(0.0048))
        for k in range(3):
            a = math.radians(120 * k)
            x, y = math.sin(a), math.cos(a)
            tip = [(-0.00125, 0.0958), (0.00125, 0.0958), (0.00125, RAY + 0.0001), (0.0006, RAY + 0.0007), (-0.0006, RAY + 0.0007), (-0.00125, RAY + 0.0001)]
            p.put(pull(section(tip).rotate(-120 * k), -h, h, "poli"), refine=0)
            for w in (-1, 1):
                c = drill((0.0968 * x, 0.0968 * y, w * (h - 0.005)), (0.0968 * x, 0.0968 * y, w * (h + 0.00005)), 0.0052, "laiton", seg=20)
                p.put(c - drill((0.0968 * x, 0.0968 * y, w * (h - 0.01)), (0.0968 * x, 0.0968 * y, w * (h + 0.01)), 0.0022, "ombre", seg=12), refine=0)
            side = side - disc(0.0968 * x, 0.0968 * y, 0.0060)
        for w in (-1, 1):
            p.put(pull(side, min(w * (h - 0.003), w * h), max(w * (h - 0.003), w * h), "poli"), refine=0)
        self.pieces["aretes"] = p

    # --- joints d'eau, tirants ---
    def joint(self):
        p = Piece("joint_eau")
        inner = section(wall(0.0068)) - section(wall(0.0046))
        outer = section(wall(0.0229, 110)) - section(wall(0.0212, 110))
        for w in (-1, 1):
            a, b = w * (WIDE / 2 - 0.0016), w * (WIDE / 2 + 0.0002)
            p.put(pull(inner, min(a, b), max(a, b), "peinture_vive"), refine=0)
            p.put(pull(outer, min(a, b), max(a, b), "durite"), refine=0)
        self.pieces[p.name] = p

    def tirants(self):
        """Un tirant, debout comme les goujons de culasse : tête en bas, filetage en haut."""
        long = self.zf - self.zr
        p = Piece("goujon")
        p.put(drill((0, -long / 2 - 0.004, 0), (0, long / 2 - 0.004, 0), 0.0052, "acier_noir", seg=14), refine=0)
        p.bolt((0, -long / 2 + 0.0005, 0), (0, -1, 0), 0.0092, 0.0095, "usine")
        self.pieces["goujon"] = p
        self.info["goujons"] = [annexes.r5(*on_wall(a, 0.0165), 0.0) + [0] for a in STUDS]

    # --- devant : carter avant et courroie ---
    def avant(self):
        z0, z1 = self.zf + 0.0005, self.zf + 0.047
        shape = [(0, 0, 0.076), (-0.030, 0.128, 0.047), (0.066, 0.060, 0.030), (0.086, -0.139, 0.011), (-0.086, -0.139, 0.011)]
        out = [(x, max(y, self.sk)) for x, y in hull(shape, 40)]
        mo = Moule((-0.115, -0.153, z0 - 0.002), (0.115, 0.182, z1 + 0.012), 0.0024)
        mo.add(prism(out, z0 - 0.004, z1, 0.006), 0)
        mo.add(rod((0, 0, z1 - 0.004), (0, 0, z1 + 0.007), 0.036, edge=0.002), 0.004)
        mo.add(rod((-0.030, 0.128, z1 - 0.004), (-0.030, 0.128, z1 + 0.004), 0.046, edge=0.003), 0.006)
        for x, y in ((0.066, 0.060), (0.080, -0.135), (-0.080, -0.135), (-0.030, 0.128)):
            mo.add(path([(0, 0, z1 - 0.001), (x, y, z1 - 0.001)], 0.0046), 0.006)
        mo.add(rod((0.052, 0.095, (z0 + z1) / 2), (0.066, 0.158, (z0 + z1) / 2), 0.017, edge=0.002), 0.008)      # goulot d'huile
        mo.cut(prism(out, z0 - 0.05, z1 - 0.0045, 0.005, grow=-0.0045), 0.002)
        s = mo.solid("alu", 0.0004)
        s = s - block((-1, -1, z0 - 0.05), (1, 1, z0), "alu_fin") - block((-1, -1, -1), (1, self.sk, 1), "alu_fin")
        s = s - drill((0, 0, z0), (0, 0, z1 + 0.05), 0.0190, "durite", seg=32)
        p = Piece("carter_distribution")
        p.light = 0.0008
        p.put(s)
        turn = Vector((0, 0, 1)).rotation_difference(Vector((0.216, 0.976, 0))).to_matrix()
        p.lathe((0.066, 0.158, (z0 + z1) / 2), [(0.0165, -0.002), (0.0215, 0.0), (0.0215, 0.012), (0.0190, 0.0150), (0.0, 0.0155)], "plastique", seg=24, rot=turn)
        n = 13
        per = [0.0]
        for i in range(len(out)):
            per.append(per[-1] + math.dist(out[i], out[(i + 1) % len(out)]))
        for i in range(n):
            d = per[-1] * (i + 0.5) / n
            k = next(j for j in range(len(out)) if per[j + 1] >= d)
            a, b = np.array(out[k]), np.array(out[(k + 1) % len(out)])
            q = a + (b - a) * (d - per[k]) / max(per[k + 1] - per[k], 1e-9)
            q = q - q / np.linalg.norm(q) * 0.0075
            if q[1] > self.sk + 0.012:
                p.bolt((q[0], q[1], z1 - 0.0005), (0, 0, 1), 0.0044, 0.0045, "zinc")
        self.pieces[p.name] = p

    # --- échappement et admission d'origine ---
    def collecteur(self):
        rl = 0.0245
        axis = (FACE - 0.030 - rl, PORT[0] - 0.006)
        zs = self.zc
        mo = Moule((axis[0] - rl - 0.012, axis[1] - rl - 0.012, min(zs) - 0.060), (FACE + 0.004, PORT[0] + 0.044, max(zs) + 0.060), fo.STEP)
        for z in zs:
            mo.add(box((FACE - 0.005, PORT[0], z), (0.010, 0.056, 0.074), 0.0035), 0.004)
            mo.add(path(*fo.bend([(FACE - 0.004, PORT[0], z), (FACE - 0.022, PORT[0] - 0.001, z * 0.98), (axis[0] + 0.004, axis[1], z * 0.90)], [0.0225, 0.0230, rl * 0.90], 3)), 0.010)
        mo.add(path([(axis[0], axis[1], min(zs) + 0.006), (axis[0], axis[1], max(zs) - 0.006)], rl), 0.012)
        ends = [np.mean(zs)] + ([np.mean(zs) - 0.125, np.mean(zs) + 0.125] if self.count > 2 else [])
        for z in ends:
            mo.add(rod((axis[0], axis[1], z - 0.022), (axis[0], axis[1], z + 0.022), rl + 0.0035, edge=0.004), 0.008)
        s = mo.solid("fonte_chaude", 0.0004)
        cut = [block((FACE, -1, -2), (1, 1, 2), "usine")]
        cut += [drill((FACE - 0.014, PORT[0], z), (FACE + 0.01, PORT[0], z), 0.0186, "suie", seg=28) for z in zs]
        p = Piece("collecteur_0")
        p.light = 0.0008
        p.put(carve(s, cut), heat=0.9)
        for z in zs:
            for w in (-1, 1):
                p.lathe((FACE - 0.010, PORT[0], z + w * 0.0285), [(0.0040, 0.0), (0.0040, 0.016)], "zinc_jaune", seg=8, rot=Vector((0, 0, 1)).rotation_difference(Vector((-1, 0, 0))).to_matrix())
                p.bolt((FACE - 0.010, PORT[0], z + w * 0.0285), (-1, 0, 0), 0.0068, 0.0075, "bronze")
        self.pieces[p.name] = p
        self.info["tube"] = {"axe": [annexes.r5(axis[0], axis[1], np.mean(zs))], "r": rl, "long": round(float(max(zs) - min(zs) + 0.10), 5)}

    def brides(self):
        for name, y, mat, thick, rows in (("bride_echappement_0", PORT[0], "inox", 0.010, [(z, 0.0185) for z in self.zc]),
                                          ("bride_admission_0", PORT[1], "alu_fin", 0.012, [(z, r) for z, way, k, r in self.ports])):
            lo, hi = min(q[0] for q in rows), max(q[0] for q in rows)
            solids = [plate([(lo, y - 0.0085), (hi, y - 0.0085), (hi, y + 0.0085), (lo, y + 0.0085)], FACE - thick, FACE, mat, chamfer=0.0006, axis="x")]
            for z, r in rows:
                solids.append(plate(hull([(z, y, r + 0.0095)], 28), FACE - thick, FACE, mat, chamfer=0.0008, axis="x"))
            p = Piece(name)
            studs = [(z + w * 0.0285, y) for z in self.zc for w in (-1, 1)] if name[6] == "e" else [(z, y + w * (r + 0.0135)) for z, r in rows for w in (-1, 1)]
            for z, v in studs:
                near = min(rows, key=lambda q: abs(q[0] - z))
                solids.append(plate(hull([(z, v, 0.0095), (near[0], y, 0.012)], 12), FACE - thick, FACE, mat, chamfer=0.0006, axis="x"))
            s = join(solids)
            for z, r in rows:
                s = s - drill((FACE - 0.05, y, z), (FACE + 0.05, y, z), r, "suie" if name[6] == "e" else mat, seg=24)
            p.put(s, heat=0.8 if name[6] == "e" else 0.5, refine=0)
            for z, v in studs:
                p.bolt((FACE - thick, v, z), (-1, 0, 0), 0.0064, 0.0075, "bronze" if name[6] == "e" else "zinc")
            self.pieces[name] = p

    def admission(self):
        """Des conduits qui montent sur le côté et passent par-dessus, jusqu'à un répartiteur posé sur le moteur."""
        y0 = PORT[1]
        cx, cy, hx, hy = -0.012, 0.236, 0.062, 0.036
        zs = [q[0] for q in self.ports]
        z_a, z_b = min(zs) - 0.004, max(zs) + 0.012
        mo = Moule((-0.205, y0 - 0.032, z_a - 0.012), (cx + hx + 0.010, cy + hy + 0.008, z_b + 0.034), fo.STEP)
        n = len(zs)
        order = sorted(range(n), key=lambda i: zs[i])
        for rank, i in enumerate(order):
            z, way, k, r = self.ports[i]
            q = z + (0.0 if r > 0.013 else (0.0075 if way < 0 else -0.0075))      # les deux conduits d'une même flasque s'écartent
            t = z_a + 0.026 + (z_b - z_a - 0.052) * rank / (n - 1)
            line = [(FACE - 0.003, y0, z), (FACE - 0.020, y0 + 0.002, z), (-0.166, y0 + 0.030, q), (-0.176, y0 + 0.080, (q + t) / 2), (-0.150, cy - 0.034, t), (-0.100, cy - 0.006, t), (cx - 0.6 * hx, cy, t)]
            mo.add(path(*fo.bend(line, [r + 0.004, r + 0.0045, 0.0185, 0.0195, 0.0195, 0.0195, 0.0205], 4)), 0.007)
            mo.add(box((FACE - 0.006, y0, z), (0.012, 2 * r + 0.026, 2 * r + 0.0125), 0.003), 0.004)
        mo.add(box((cx, cy, (z_a + z_b) / 2), (2 * hx, 2 * hy, z_b - z_a), 0.022), 0.012)
        mo.add(rod((cx, cy, z_b - 0.012), (cx, cy, z_b + 0.022), 0.043, edge=0.002), 0.010)
        for w in (-1, 1):
            mo.add(box((cx + w * 0.0315, cy + 0.0315, z_b + 0.018), (0.016, 0.016, 0.010), 0.004), 0.003)
            mo.add(box((cx + w * 0.0315, cy - 0.0315, z_b + 0.018), (0.016, 0.016, 0.010), 0.004), 0.003)
            mo.add(rod((cx + 0.030 + 0.012 * w, cy - hy + 0.004, (z_a + z_b) / 2 + w * 0.36 * (z_b - z_a)), (0.030 + 0.012 * w, 0.139, (z_a + z_b) / 2 + w * 0.36 * (z_b - z_a)), 0.0095, edge=0.002), 0.008)
        s = mo.solid("alu", 0.0004)
        cut = [block((FACE, -1, -2), (1, y0 + 0.030, 2), "alu_fin"), block((-1, -1, z_b + 0.022), (1, 1, 2), "alu_fin"),
               drill((cx, cy, z_b - 0.03), (cx, cy, z_b + 0.05), 0.0375, "ombre", seg=40)]
        cut += [drill((FACE - 0.012, y0, z), (FACE + 0.01, y0, z), r, "ombre", seg=24) for z, way, k, r in self.ports]
        p = Piece("admission")
        p.light = 0.0008
        p.put(carve(s, cut))
        for z, way, k, r in self.ports:
            for w in (-1, 1):
                p.bolt((FACE - 0.012, y0 + w * (r + 0.0085), z), (-1, 0, 0), 0.0060, 0.0060, "zinc")
        for z in np.linspace(z_a + 0.03, z_b - 0.03, 3 + self.count):
            p.lathe((cx + hx - 0.016, cy + hy - 0.0015, z), [(0.0042, 0.0), (0.0042, 0.004), (0.0, 0.0045)], "zinc", axis="y", seg=10)
        word = "%d ROTORS" % self.count
        p.text(word, (cx, cy + hy - 0.0004, (z_a + z_b) / 2), 0.026, Vector((0, 0, -1)), Vector((-1, 0, 0)), mat="usine", depth=0.0022)
        self.pieces["admission"] = p
        self.info["plenum"] = annexes.r5(cx, cy, z_a, z_b, hx, hy)
        self.info["papillon"] = annexes.r5(cx, cy, z_b + 0.022, 0, 0, 1, 0.0375)

    # --- ce que le jeu doit savoir ---
    def describe(self):
        r5 = annexes.r5
        self.info["cotes"] = {"r": E, "R": RAY, "H": 0.142, "CH": 0.0, "B": RAY, "zf": r5(self.zf)[0], "zr": r5(self.zr)[0], "sk": self.sk, "W": self.W, "wr": WIDE}
        self.info["rotors"] = [r5(z, self.phase[k]) + [1 if self.back[k] else 0] for k, z in enumerate(self.zc)]
        self.info["cylindres"] = [[k + 1, 0.0] + r5(z, self.phase[k]) + [-1] for k, z in enumerate(self.zc)]
        self.info.update({"arbres": [], "soupapes": [], "roues": [0, 0, r5(self.zf + 0.03)[0], 0], "levee": 0.0, "queue": 0.0, "ressort": [0.0, 0.0]})
        self.info.update({"couleurs": self.look.get("paint", {}), "allumage": "bloc", "admission": "rotor", "meme_cote": False})
        ports = [[k, 0] + r5(FACE, PORT[1], z, -1, 0, r, r) for z, way, k, r in self.ports]
        nozzles = [r5(-0.139, PORT[1] + 0.031, z + (0.0 if r > 0.013 else (0.0055 if way < 0 else -0.0055)), 0.30, 0.954) + [0] for z, way, k, r in self.ports]
        hold = (self.zc[0] + self.zc[1]) / 2
        side = [[w * 0.113, -0.118, hold + z, w] for w in (-1, 1) for z in (-0.016, 0.016)]
        self.info["ancres"] = {
            "echappement": [[k + 1, 0] + r5(FACE, PORT[0], z, -1, 0, 0.0185, 0.0185) for k, z in enumerate(self.zc)], "admission": ports, "injecteurs": nozzles,
            "bougies": [r5(0.1172, y, z, 1, 0, 0.0) + [0] for z in self.zc for y in PLUGS], "volant": r5(self.tail)[0], "cloche": r5(self.zr)[0],
            "supports": [r5(*q) for q in side], "eau_haut": r5(0.034, 0.140, self.zf - 0.016, 0.30, 0.90, 0.32),
            "filtre_huile": r5(0.104, -0.062, self.zf - 0.024, 1, -0.20), "haut": 0.150, "cote": 0.125, "distribution": r5(self.zf + 0.047)[0],
            "bobines": [r5(0.086, 0.166, z) for z in ((self.zc[0] + self.zc[1]) / 2 - 0.02, self.zc[-1] - 0.01)[:self.count - 1]]}


def fo_grow(points, r):
    """Contour agrandi (ou rentré) de r."""
    return max((np.array(p) for p in grow(section(points), r).to_polygons()), key=len)


def build(code, spec):
    random.seed(sum(map(ord, code)))
    m = Rotatif(code, spec, int(spec["layout"][1:]))
    for step in (m.bloc, m.culasse, m.arbre, m.rotor, m.segments, m.joint, m.tirants, m.avant, m.collecteur, m.brides, m.admission):
        step()
    annexes.carter(m)
    annexes.accessoires(m)
    m.describe()
    return m


def main():
    data = json.load(open(sys.argv[1]))
    folder = sys.argv[2]
    names = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else ["13b", "20b"]
    if "--quick" in sys.argv:
        fo.STEP = 0.0035
    os.makedirs(folder, exist_ok=True)
    detail.write_palette(os.path.join(folder, "palette.json"))
    for code in names:
        t = time.time()
        m = build(code, data["moteurs"][code])
        v, f = pieces.write(m, folder)
        print("%-8s %6d sommets %6d triangles  %.1f s  %s" % (code, v, f, time.time() - t, {k: q["sommets"] for k, q in m.info["mailles"].items()}))


if __name__ == "__main__":
    main()
