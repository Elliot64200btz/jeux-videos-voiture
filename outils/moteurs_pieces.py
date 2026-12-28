"""Vrais moteurs, pièce par pièce, pour l'établi du garage : chaque emplacement de motor_parts.gd a sa pièce, fermée et coupable en deux.

Tout part des cotes de motor_specs.gd (alésage, course, entraxe, bielle, angle) : le vilebrequin a ses vrais manetons,
les pistons leur vraie course, les cames leur vrai calage. L'allure (cache, distribution, admission) vient de LOOK.

Usage : python3 moteurs_pieces.py <fiches.json> <dossier de sortie> [--only a,b] [--quick]
        fiches.json : écrit par projet/tests/_fiches_moteurs.tscn ; la sortie est rangée pour le jeu par _range_moteurs.tscn
"""
import json
import math
import os
import random
import sys
import time

import numpy as np
from manifold3d import CrossSection, Manifold

import detail                             # charge Blender : doit précéder mathutils
import fonderie as fo
from mathutils import Matrix, Vector
from detail import RX, RY, RZ, hull, rounded, smooth
from fonderie import MAT, Moule, Piece, any_of, arc, block, both, box, carve, drill, grown, mark, minus, path, plate, prism, rod, spin, turned

import moteurs_annexes as annexes
import moteurs_haut as haut

# matières propres aux moteurs vus de près (s'ajoutent à la palette de detail.py)
CHAIN, HONE, CARBON = 18, 19, 20
detail.PALETTE.update({
    "alesage": ((0.36, 0.355, 0.35), 0.24, 0.95, HONE, 1.0, 0.6, 0.35, 0.3, 0.5, 0.0),
    "usine": ((0.50, 0.495, 0.485), 0.30, 0.95, detail.UNI, 1.0, 0.25, 0.5, 0.5, 0.6, 0.3),
    "forge": ((0.17, 0.165, 0.16), 0.52, 0.85, detail.CAST, 0.6, 0.5, 0.7, 0.4, 0.9, 0.7),
    "poli": ((0.62, 0.615, 0.60), 0.11, 1.0, detail.UNI, 1.0, 0.0, 0.4, 0.3, 0.7, 0.0),
    "bronze": ((0.47, 0.30, 0.13), 0.28, 0.95, detail.UNI, 1.0, 0.1, 0.0, 0.3, 0.6, 0.2),
    "graphite": ((0.055, 0.055, 0.058), 0.62, 0.25, detail.UNI, 1.0, 0.6, 0.0, 0.4, 0.6, 0.4),
    "cache_lisse": ((0.05, 0.05, 0.052), 0.32, 0.10, detail.PAINT, 1.0, 0.3, 0.2, 0.8, 0.7, 0.8),
    "cache_bis": ((0.30, 0.30, 0.31), 0.36, 0.60, detail.UNI, 1.0, 0.3, 0.1, 0.8, 0.7, 0.6),
    "chaine": ((0.20, 0.19, 0.18), 0.36, 0.95, CHAIN, 1.0, 0.4, 0.8, 0.3, 1.0, 0.2),
    "ressort": ((0.10, 0.12, 0.16), 0.35, 0.80, detail.UNI, 1.0, 0.1, 0.5, 0.3, 0.8, 0.2),
    "suie": ((0.020, 0.018, 0.017), 0.85, 0.1, detail.CAST, 1.0, 0.8, 0.0, 0.2, 0.2, 0.0),
    "peinture_vive": ((0.45, 0.06, 0.02), 0.38, 0.05, detail.PAINT, 1.0, 0.2, 0.2, 0.7, 0.6, 0.4),
    "carbone": ((0.012, 0.012, 0.013), 0.22, 0.0, CARBON, 1.0, 0.3, 0.0, 0.7, 0.3, 0.0),
    "titane": ((0.34, 0.32, 0.30), 0.34, 0.95, detail.UNI, 1.0, 0.2, 0.0, 0.4, 0.4, 0.3),
    "fonte_chaude": ((0.125, 0.082, 0.060), 0.80, 0.30, detail.CAST, 1.0, 1.0, 1.0, 0.4, 0.2, 0.2),
    "coton": ((0.30, 0.012, 0.010), 0.85, 0.0, detail.RUBBER, 1.0, 0.6, 0.0, 1.0, 0.2, 0.0),
    "ailettes_alu": ((0.30, 0.30, 0.30), 0.42, 0.85, detail.FINS, 1.0, 1.0, 0.0, 0.7, 0.3, 0.0),
    "ceramique": ((0.74, 0.73, 0.70), 0.20, 0.0, detail.UNI, 1.0, 0.0, 0.0, 0.5, 0.3, 0.0),
    "courroie_lisse": ((0.013, 0.013, 0.0135), 0.58, 0.0, detail.RUBBER, 1.0, 0.2, 0.0, 0.5, 0.4, 0.0),
    "anodise": ((0.02, 0.09, 0.36), 0.30, 0.80, detail.UNI, 1.0, 0.1, 0.0, 0.5, 0.4, 0.6),
})
detail.NAMES[:] = list(detail.PALETTE)

RED = (0.32, 0.018, 0.012)
BLACK = (0.022, 0.022, 0.024)
GREY = (0.22, 0.22, 0.225)
SILVER = (0.50, 0.50, 0.49)

# train : commande des soupapes. dohc : deux arbres, attaque directe ; hemi : un arbre et culbuteurs, soupapes en V ;
#         droit : un arbre sur des soupapes alignées ; culbute : arbre dans le bloc ; quatre : un arbre, quatre soupapes à culbuteurs
# phi : inclinaison des soupapes (admission, échappement). cover : forme du cache. paint : couleurs. text : inscription en relief.
LOOK = {
    "e7f": dict(train="hemi", phi=(20, 24), cover="simple", paint={"cache_lisse": BLACK}, coil="bloc", intake="pipe"),
    "xu9j2": dict(train="droit", phi=(0, 0), cover="tole", paint={"cache_lisse": (0.20, 0.20, 0.205)}, coil="fils", intake="pipe"),
    "xu9ja": dict(train="droit", phi=(0, 0), cover="tole", paint={"cache_lisse": (0.24, 0.24, 0.245)}, coil="fils", intake="long", text="1.9"),
    "ea827": dict(same=True, train="droit", phi=(0, 0), cover="tole", paint={"cache_lisse": BLACK}, coil="fils", intake="pipe"),
    "c1j": dict(same=True, train="culbute", phi=(10, 10), cover="tole", paint={"cache_lisse": (0.30, 0.30, 0.305), "fonte_peinte": (0.03, 0.045, 0.075)}, coil="fils", intake="carbu"),
    "ca18det": dict(train="dohc", phi=(23, 23), cover="vallee", paint={"cache": GREY, "cache_bis": BLACK}, coil="bobines", intake="long", text="TWIN CAM"),
    "sr20det": dict(train="dohc", phi=(21, 21), cover="vallee", paint={"cache": RED, "cache_bis": BLACK}, coil="bobines", intake="long", text="16 VALVE"),
    "4g63t": dict(train="dohc", phi=(22, 22), cover="vallee", paint={"cache": RED, "cache_bis": BLACK}, coil="fils", intake="long", text="TURBO 16"),
    "b18c": dict(train="dohc", phi=(25, 25), cover="plat", paint={"cache": RED}, coil="fils", intake="long", text="DOHC"),
    "k20a": dict(train="dohc", phi=(25, 25), cover="plat", paint={"cache": RED, "cache_bis": BLACK}, coil="bobines", intake="long", text="DOHC 16"),
    "f20c": dict(train="dohc", phi=(25, 25), cover="plat", paint={"cache": RED, "cache_bis": (0.02, 0.02, 0.02)}, coil="bobines", intake="court", text="DOHC 16"),
    "h5ht": dict(train="dohc", phi=(20, 20), cover="plat", paint={"cache_lisse": BLACK}, coil="bobines", intake="court", text="1.3 T", smooth=True),
    "g16e": dict(train="dohc", phi=(20, 21), cover="plat", paint={"cache": SILVER}, metal=True, coil="bobines", intake="court", text="DOHC 12"),
    "fa24": dict(train="dohc", phi=(22, 22), cover="plat", paint={"cache_lisse": (0.04, 0.04, 0.042)}, coil="bobines", intake="araignee", text="BOXER", smooth=True),
    "bp": dict(train="dohc", phi=(25, 25), cover="plat", paint={"cache": SILVER}, metal=True, coil="fils", intake="long", text="16 VALVE"),
    "4age": dict(train="dohc", phi=(25, 25), cover="jumelle", paint={"cache": BLACK, "cache_bis": SILVER}, coil="fils", intake="court", text="TWIN CAM 16"),
    "831": dict(train="dohc", phi=(32, 32), cover="jumelle", paint={"cache": (0.015, 0.015, 0.016), "cache_bis": RED}, coil="fils", intake="court", text="16V"),
    "ej20": dict(train="dohc", phi=(26, 26), cover="plat", paint={"cache": SILVER}, metal=True, coil="bobines", intake="araignee", text="16 VALVE"),
    "ee20": dict(train="dohc", phi=(4, 4), cover="plat", paint={"cache_lisse": BLACK}, coil="", intake="araignee", smooth=True),
    "13b": dict(rotary=True, paint={"cache_lisse": BLACK}, coil="bobines", intake="rotor"),
    "20b": dict(rotary=True, paint={"cache_lisse": BLACK}, coil="bobines", intake="rotor"),
    "m20b25": dict(train="hemi", phi=(22, 22), cover="simple", paint={"cache": (0.09, 0.09, 0.095)}, coil="fils", intake="long", text="24-6"),
    "2jz": dict(train="dohc", phi=(22, 22), cover="vallee", paint={"cache": (0.075, 0.075, 0.08), "cache_bis": (0.02, 0.02, 0.021)}, coil="bobines", intake="long", text="3000 24 VALVE"),
    "rb26": dict(train="dohc", phi=(23, 23), cover="vallee", paint={"cache": RED, "cache_bis": BLACK}, coil="bobines", intake="papillons", text="TWIN CAM 24 VALVE"),
    "vg30": dict(train="dohc", phi=(23, 23), cover="plat", paint={"cache": (0.08, 0.08, 0.085)}, coil="bobines", intake="double", text="DOHC 24V"),
    "vq35": dict(train="dohc", phi=(14, 14), cover="plat", paint={"cache_lisse": (0.05, 0.05, 0.052)}, coil="bobines", intake="dessus", text="V6 24V", smooth=True),
    "c30a": dict(train="dohc", phi=(25, 25), cover="plat", paint={"cache": (0.12, 0.12, 0.125)}, coil="bobines", intake="dessus", text="V6 DOHC"),
    "1uz": dict(train="dohc", phi=(11, 11), cover="plat", paint={"cache_lisse": (0.10, 0.10, 0.105)}, coil="fils", intake="croise", text="V8 32", smooth=True),
    "1lr": dict(train="dohc", phi=(13, 13), cover="plat", paint={"cache": (0.38, 0.03, 0.02)}, coil="bobines", intake="v10", text="V10"),
    "1gz": dict(train="dohc", phi=(12, 12), cover="plat", paint={"cache_lisse": (0.16, 0.16, 0.165)}, coil="bobines", intake="double", text="V12 48", smooth=True),
    "xud7": dict(same=True, train="droit", phi=(0, 0), cover="tole", paint={"cache_lisse": (0.10, 0.10, 0.105)}, coil="", intake="pipe"),
    "tdi": dict(same=True, train="droit", phi=(0, 0), cover="tole", paint={"cache_lisse": (0.09, 0.09, 0.092)}, coil="", intake="pipe"),
    "dw10": dict(same=True, train="droit", phi=(0, 0), cover="simple", paint={"cache_lisse": BLACK}, coil="", intake="pipe", smooth=True),
    "om606": dict(train="dohc", phi=(4, 4), cover="plat", paint={"cache_lisse": (0.16, 0.16, 0.165)}, coil="", intake="pipe", smooth=True),
    "1hd": dict(head="fonte_peinte", train="quatre", phi=(3, 3), cover="simple", paint={"cache_lisse": (0.12, 0.12, 0.125)}, coil="", intake="pipe", smooth=True),
}


class Rang:
    """Une rangée de cylindres : son angle, ses positions, son côté échappement."""

    def __init__(self, index, angle, ex, cylinders, zs):
        self.index, self.angle, self.ex, self.cylinders, self.zs = index, angle, ex, cylinders, zs

    def at(self, u, v, z):
        c, s = fo.rot(self.angle)
        return Vector((c * u + s * v, -s * u + c * v, z))

    def way(self, u, v, z=0.0):
        return self.at(u, v, z)


class Moteur:
    """Cotes d'un moteur à pistons, toutes tirées de sa fiche."""

    def __init__(self, code, spec, order):
        self.code, self.spec, self.look = code, spec, LOOK[code]
        k = 0.001
        self.kind = spec["layout"][0]
        self.n = int(spec["layout"][1:])
        self.B, self.S, self.R, self.P = spec["bore"] * k, spec["stroke"] * k, spec["rod"] * k, spec["pitch"] * k
        B, S, R, P = self.B, self.S, self.R, self.P
        self.diesel = spec.get("fuel") == "diesel"
        self.iron = spec["block"] == "fonte"
        self.CH = (0.56 if self.diesel else 0.375) * B
        self.H = S / 2 + R + self.CH                       # plan de joint de culasse
        self.wr = 0.26 * B if self.kind != "H" else 0.215 * B
        self.rm, self.rp = 0.345 * B, 0.29 * B
        self.rb = self.rp + 0.10 * B                        # tête de bielle
        self.rc = S / 2 + self.rp + 0.155 * B + 0.006       # place du vilebrequin
        self.W = self.rc + 0.009                            # demi-largeur du bas du bloc
        self.sk = -0.62 * B if self.kind != "H" else -(self.rc + 0.009)
        self.rpin = 0.128 * B if not self.diesel else 0.16 * B
        # course d'un tour : à quel angle du vilebrequin chaque cylindre explose
        self.phase = {c: order.index(c) * 720.0 / self.n for c in order}
        self.banks = []
        if self.kind == "L":
            zs = [((self.n - 1) / 2 - i) * P for i in range(self.n)]
            self.banks.append(Rang(0, 0.0, -1, list(range(1, self.n + 1)), zs))
            self.throws = [(z, [i + 1]) for i, z in enumerate(zs)]
            wm = 0.27 * B
            self.pitch = P
            wp = self.wr + 0.0022
        elif self.kind == "V":
            rows = self.n // 2
            first = -1 if self.n in (6, 10) else 1           # côté de la rangée du cylindre 1 (voir l'ordre d'allumage)
            dz = self.wr / 2 + 0.0006
            zr = [((rows - 1) / 2 - i) * P for i in range(rows)]
            for b in range(2):
                sign = first if b == 0 else -first
                cyl = [i + 1 + b * rows for i in range(rows)] if self.n == 10 else [2 * i + 1 + b for i in range(rows)]
                self.banks.append(Rang(b, sign * spec["angle"] / 2, sign, cyl, [z + (dz if b == 0 else -dz) for z in zr]))
            self.throws = [(z, [self.banks[0].cylinders[i], self.banks[1].cylinders[i]]) for i, z in enumerate(zr)]
            wm = 0.25 * B
            self.pitch = P
            wp = 2 * self.wr + 0.0034
        else:
            half = P / 2
            zs = [((self.n - 1) / 2 - i) * half for i in range(self.n)]
            self.banks.append(Rang(0, -90.0, -1, [1, 3], [zs[0], zs[2]]))
            self.banks.append(Rang(1, 90.0, 1, [2, 4], [zs[1], zs[3]]))
            self.throws = [(z, [i + 1]) for i, z in enumerate(zs)]
            wm = 0.31 * half
            self.pitch = half
            wp = self.wr + 0.0016
        self.wm, self.wp = wm, wp
        self.tw = (self.pitch - wm - wp) / 2
        self.cyl = {}
        for b in self.banks:
            for c, z in zip(b.cylinders, b.zs):
                self.cyl[c] = (b, z)
        ends = [z for z, _ in self.throws]
        top, low = max(ends) + self.pitch / 2, min(ends) - self.pitch / 2
        bore_top = max(max(b.zs) for b in self.banks) + B / 2 + 0.021
        bore_low = min(min(b.zs) for b in self.banks) - B / 2 - 0.021
        self.zf = max(top + wm / 2 + 0.003, bore_top)        # face avant
        self.zr = min(low - wm / 2 - 0.003, bore_low)        # face arrière
        self.mains = [top] + [z - self.pitch / 2 for z, _ in self.throws]
        self.rcw = max(min(self.rc - 0.008, R - S / 2 - 0.24 * B - 0.003), S / 2 + self.rp * 0.72)
        self.zt = self.zf + 0.033                            # plan de la courroie ou de la chaîne de distribution
        self.valve_plan()
        self.low_cam = (0.715 * B, 0.64 * B)                   # arbre à cames dans le bloc (moteurs culbutés)
        self.pieces, self.info = {}, {}

    # --- culasse : où sont les soupapes et les arbres à cames ---------------------------------------------------------
    def valve_plan(self):
        B, look = self.B, self.look
        train = look["train"]
        self.train = train
        ai, ae = [math.radians(a) for a in look["phi"]]
        self.lift = 0.105 * B if not self.diesel else 0.095 * B
        self.rbase = 0.185 * B
        self.lv = (1.15 if train != "culbute" else 1.02) * B
        if self.diesel:
            self.lv = 1.12 * B
        self.valves = []                  # (décalage z dans le cylindre, côté, siège (u, v), direction (u, v), rayon, genre)
        four = self.spec["valves"] == 4
        h0 = 0.0 if self.diesel else 0.45 * B * math.tan((ai + ae) / 2)
        self.roof = max(h0, 0.0)
        for kind, phi, side, r4, r2 in (("a", ai, 1, 0.192, 0.245), ("e", ae, -1, 0.166, 0.205)):
            d = (math.sin(phi), math.cos(phi))
            if four:
                us = 0.205 * B if phi > 0.12 else 0.225 * B
                for dz in (-0.232, 0.232):
                    self.valves.append((dz * B, side, (us, max(h0 - us * math.tan(phi), 0.0015)), d, r4 * B, kind))
            elif train == "hemi":
                us = 0.215 * B
                self.valves.append((0.09 * B * side, side, (us, max(h0 - us * math.tan(phi), 0.0015)), d, r2 * B * 0.94, kind))
            else:
                shift = 0.0 if train == "droit" else 0.02 * B
                self.valves.append(((0.245 if kind == "a" else -0.245) * B, 1, (shift, 0.0015 + (0.0 if self.diesel else 0.05 * B)), (math.sin(phi) * 0.5, math.cos(phi * 0.5)), r2 * B, kind))
        # arbres à cames : (u, v) dans le repère de la rangée, admission du côté opposé à l'échappement
        self.cams = []
        if train == "dohc":
            for kind in ("a", "e"):
                v = next(q for q in self.valves if q[5] == kind)
                reach = self.lv + 0.003 + self.rbase
                self.cams.append((kind, v[1] * (v[2][0] + v[3][0] * reach), v[2][1] + v[3][1] * reach))
        elif train == "droit":
            v = self.valves[0]
            self.cams.append(("d", v[2][0], v[2][1] + self.lv + 0.004 + self.rbase))
        elif train == "hemi":
            v = self.valves[0]
            self.cams.append(("d", 0.0, v[2][1] + v[3][1] * self.lv - 0.006))
        elif train == "quatre":                               # arbre sur le côté : l'injecteur occupe le milieu
            self.cams.append(("d", 0.66 * B, self.lv - 0.03 * B))
        self.vcam = max([c[2] for c in self.cams] + [0.80 * B])
        self.ucam = max([abs(c[1]) for c in self.cams] + [0.30 * B])
        self.half = max(self.ucam + 0.245 * B, 0.80 * B) if train != "droit" else 0.77 * B      # demi-largeur du haut de culasse
        self.vtop = self.vcam if train != "culbute" else 0.60 * B      # plan du cache-culbuteurs
        self.rk = 0.165 * B                                    # rayon des poussoirs
        self.rj = 0.155 * B                                    # portées des arbres à cames
        self.seat_t = self.lv - 0.47 * B                       # appui du ressort, le long de la queue
        self.same = look.get("same", False)                    # admission et échappement du même côté
        self.va, self.ve = 0.63 * B, 0.52 * B                  # hauteur des conduits au bord de la culasse
        self.ua, self.ue = 0.94 * B, 0.90 * B                  # plans d'appui des collecteurs

    def bolts(self, bank):
        """Vis de culasse : entre les cylindres et aux deux bouts, de part et d'autre."""
        B = self.B
        zs = sorted(bank.zs)
        gap = zs[1] - zs[0]
        ends = [zs[0] - gap / 2 if gap < 1.2 * B else zs[0] - 0.60 * B] + [(a + b) / 2 for a, b in zip(zs, zs[1:])] + [zs[-1] + gap / 2 if gap < 1.2 * B else zs[-1] + 0.60 * B]
        return [(s * 0.515 * B, z) for z in ends for s in (-1, 1)]

    def span(self, bank):
        """Longueur de la culasse d'une rangée : (arrière, avant)."""
        if self.kind == "L":
            return self.zr, self.zf
        e = self.B / 2 + 0.024
        return min(bank.zs) - e, max(bank.zs) + e

    # --- bloc ---------------------------------------------------------------------------------------------------------------
    def bloc(self):
        B, S, H, W, sk, zf, zr = self.B, self.S, self.H, self.W, self.sk, self.zf, self.zr
        cast = "fonte_peinte" if "fonte_peinte" in self.look["paint"] else ("fonte" if self.iron else "alu")
        face = "usine" if self.iron else "alu_fin"
        side = B / 2 + 0.0155
        reach = H + 0.004
        if self.kind == "L":
            lo, hi = (-max(W, 0.172) - 0.03, sk - 0.004, zr - 0.005), (max(W, 0.172) + 0.03, reach, zf + 0.005)
        else:
            x = max(abs(b.at(q, H, 0).x) for b in self.banks for q in (-side - 0.02, side + 0.02)) + 0.012
            y = max(max(b.at(q, H, 0).y for b in self.banks for q in (-side - 0.02, side + 0.02)), 0.12) + 0.012
            lo, hi = (-max(x, 0.172), sk - 0.004 if self.kind == "V" else -0.150, zr - 0.005), (max(x, 0.172), y, zf + 0.005)
        m = Moule(lo, hi, fo.STEP)
        L = zf - zr
        mid = (zf + zr) / 2
        # corps : bas du bloc, puis chaque rangée de cylindres
        if self.kind == "H":
            r = self.rc + 0.010
            m.add(prism([(-0.052, -r), (0.052, -r), (r * 0.98, -0.050), (r * 0.98, 0.050), (0.052, r), (-0.052, r), (-r * 0.98, 0.050), (-r * 0.98, -0.050)], zr - 0.003, zf + 0.003, 0.003), 0)
        elif self.kind == "V":
            r = W
            m.add(prism([(-r, sk - 0.003), (r, sk - 0.003), (r, 0.30 * B), (r * 0.80, 0.95 * B), (-r * 0.80, 0.95 * B), (-r, 0.30 * B)], zr - 0.003, zf + 0.003, 0.003), 0)
        for b in self.banks:
            m.bank(b.angle)
            z0, z1 = (zr, zf) if self.kind == "L" else self.span(b)
            if self.kind == "L":
                m.add(prism([(-W, sk - 0.003), (W, sk - 0.003), (W, 0.22 * B), (side, S / 2 + 0.62 * B), (side, H + 0.003), (-side, H + 0.003), (-side, S / 2 + 0.62 * B), (-W, 0.22 * B)], z0 - 0.003, z1 + 0.003, 0.003), 0)
            else:
                m.add(prism([(-side, 0.35 * B), (side, 0.35 * B), (side, H + 0.003), (-side, H + 0.003)], z0, z1, 0.004), 0.014)
            for z in b.zs:
                m.add(rod((0, S / 2 + 0.45 * B, z), (0, H - 0.004, z), B / 2 + 0.0212, edge=0.004), 0.010)
            m.add(box((0, H - 0.005, (z0 + z1) / 2), (2 * side + 0.022, 0.018, z1 - z0 + (0.006 if self.kind == "L" else 0)), 0.003), 0.007)
            # nervures sur les flancs
            zs = sorted(b.zs)
            for s in (-1, 1):
                if self.kind != "V" or s == b.ex:
                    m.add(box((s * (side + 0.0035), H * 0.62 if self.kind == "L" else H * 0.70, (z0 + z1) / 2), (0.012, 0.007, z1 - z0 - 0.02), 0.002), 0.006)
                for z in [(p + q) / 2 for p, q in zip(zs, zs[1:])] + [z0 + 0.012, z1 - 0.012]:
                    m.add(box((s * (side + 0.002), H * 0.80, z), (0.012, H * 0.36, 0.011), 0.003), 0.007)
        m.bank()
        # semelle du carter, brides avant et arrière
        if self.kind != "H":
            m.add(box((0, sk + 0.0040, mid), (2 * W + 0.022, 0.014, L + 0.006), 0.003), 0.006)
            for z in self.mains[1:-1]:
                for s in (-1, 1):
                    m.add(prism([(s * (W - 0.004), sk + 0.006), (s * (W + 0.0095), sk + 0.006), (s * (W + 0.006), 0.10 * B), (s * (W - 0.012), 0.36 * B)], z - 0.0045, z + 0.0045, 0.002), 0.006)
            for y in (sk * 0.35, 0.16 * B):
                for s in (-1, 1):
                    m.add(box((s * (W + 0.002), y, mid), (0.010, 0.006, L - 0.02), 0.002), 0.005)
        ring = [p for p in arc(0, 0.018, 0.166, 0, 360, 45)[:-1]]
        floor = sk if self.kind != "H" else -0.146
        bell = both(prism(ring, zr - 0.004, zr + 0.013, 0.003), box((0, floor + 0.25, zr + 0.0065), (0.5, 0.5, 0.05), 0.001))
        m.add(bell, 0.010)
        self.bell = []
        for a in (-150, -112, -74, -36, 0, 36, 74, 112, 150):
            x, y = 0.156 * math.sin(math.radians(a)), 0.018 + 0.156 * math.cos(math.radians(a))
            if y > floor + 0.012:
                m.add(rod((x, y, zr - 0.004), (x, y, zr + 0.020), 0.0125, edge=0.002), 0.006)
                self.bell.append((x, y))
        # galerie d'huile et bossages de support
        out = -self.banks[0].ex if self.kind == "L" else 1
        if self.kind == "L":
            m.add(path([(-out * (W - 0.012), 0.42 * B, zr + 0.01), (-out * (W - 0.012), 0.42 * B, zf - 0.01)], 0.0125), 0.010)
        if self.train == "culbute":      # l'arbre à cames loge dans le flanc
            x, y = self.low_cam
            m.add(rod((x, y, zr - 0.003), (x, y, zf + 0.003), 0.30 * B, edge=0.003), 0.012)
            m.add(prism([(0.4 * B, 0.5 * B), (x + 0.25 * B, 0.70 * B), (0.60 * B + 0.0175, H - 0.012), (0.60 * B + 0.0175, H + 0.003), (0.4 * B, H + 0.003)], zr - 0.003, zf + 0.003, 0.003), 0.010)
        self.mounts = []
        zm = mid + 0.10 * L
        for s in (-1, 1):
            x0 = s * (W - 0.02)
            yb = 0.62 * B if self.kind != "H" else -0.055
            for dy in (-0.030, 0.030):
                for dz in (-0.034, 0.034):
                    y = yb + dy if self.kind != "H" else yb
                    x1 = s * (W + 0.013)
                    m.add(rod((x0 * 0.7, y, zm + dz), (x1, y, zm + dz), 0.0125, edge=0.002), 0.010)
                    self.mounts.append((x1, y, zm + dz, s))
        # --- creux : carter, chambres d'eau, descente de bielle
        webs = self.wm + 0.004
        for z, _ in self.throws:
            g = (self.pitch - webs) / 2
            m.cut(rod((0, 0, z - g), (0, 0, z + g), self.rc, edge=0.006), 0.004)
            if self.kind != "H":
                m.cut(box((0, sk - 0.02, z), (2 * self.rc, 2 * abs(sk - 0.02), 2 * g), 0.006), 0.004)
        water = Moule(lo, hi, 0.0042)
        for b in self.banks:
            water.bank(b.angle)
            holes = [rod((u, H - 0.075, z), (u, H + 0.02, z), 0.0105, edge=0.001) for u, z in self.bolts(b)]
            liners = [rod((0, 0, z), (0, H + 0.02, z), B / 2 + 0.0068, edge=0.001) for z in b.zs]
            outer = any_of([rod((0, H - 0.70 * S - 0.012, z), (0, H - 0.0095, z), B / 2 + 0.0155, edge=0.004) for z in b.zs])
            water.add(minus(minus(outer, any_of(liners)), any_of(holes)), 0)
        s = m.solid(cast) - water.solid(cast, 0.0010)
        # --- usinage
        big = 0.6
        for b in self.banks:
            cutter = [block((-big, H, -big), (big, H + 0.05, big), face)]
            for z in b.zs:
                cutter.append(drill((0, 0.42 * self.rc, z), (0, H + 0.01, z), B / 2, "alesage", seg=60))
                cutter.append(drill((0, H - 0.0010, z), (0, H + 0.0002, z), B / 2, face, B / 2 + 0.0012, seg=60))
                for a in (40, 140, 220, 320):
                    q = (B / 2 + 0.0112)
                    cutter.append(drill((q * math.sin(math.radians(a)), H - 0.02, z + q * math.cos(math.radians(a))), (q * math.sin(math.radians(a)), H + 0.01, z + q * math.cos(math.radians(a))), 0.0034, face, seg=8))
            for u, z in self.bolts(b):
                cutter.append(drill((u, H - 0.055, z), (u, H + 0.01, z), 0.0056, face, seg=12))
            s = carve(s, [spin(q, b.angle) for q in cutter])
        ends = [block((-big, -big, zf), (big, big, zf + 0.05), face), block((-big, -big, zr - 0.05), (big, big, zr), face),
                drill((0, 0, zr - 0.02), (0, 0, zf + 0.02), self.rm + 0.0021, face, seg=48)]
        if self.kind != "H":
            ends.append(block((-big, sk - 0.05, -big), (big, sk, big), face))
            # chapeaux de palier : à part, ils se posent avec le vilebrequin
            for z in self.mains:
                w = webs / 2 + 0.0005
                lo_z, hi_z = max(z - w, zr - 0.01), min(z + w, zf + 0.01)
                ends.append(block((-0.60 * B, sk - 0.03, lo_z), (0.60 * B, 0.0, hi_z), face))
                if zr < z - w and z + w < zf:
                    ends.append(block((-self.rc, sk - 0.03, lo_z), (self.rc, -0.004, hi_z), cast))
        if self.train == "culbute":
            x, y = self.low_cam
            ends.append(drill((x, y, zr + 0.006), (x, y, zf + 0.02), 0.255 * B, face, seg=30))
        for x, y in self.bell:
            ends.append(drill((x, y, zr - 0.01), (x, y, zr + 0.03), 0.0055, face, seg=12))
        for x, y, z, w in self.mounts:
            ends.append(drill((x - w * 0.020, y, z), (x + w * 0.01, y, z), 0.0050, face, seg=12))
        s = carve(s, ends)
        p = Piece("bloc")
        # pastilles de dessablage : le trou, puis la coupelle ; sonde de cliquetis, inscription de fonderie
        cups = []
        for b in self.banks:
            for s_ in (-1, 1):
                if self.kind == "V" and s_ != b.ex:
                    continue
                for z in b.zs[::2] if len(b.zs) > 2 else b.zs:
                    v = H - 0.40 * S
                    out = B / 2 + 0.0225
                    s = s - drill(b.at(s_ * (B / 2 + 0.0165), v, z), b.at(s_ * (out + 0.02), v, z), 0.0172, face, seg=26)
                    cups.append((b.at(s_ * (B / 2 + 0.0166), v, z), b.way(s_, 0)))
        p.put(s)
        for a, n in cups:
            rot = Vector((0, 0, 1)).rotation_difference(n).to_matrix()
            p.lathe(a, [(0.0171, 0.0), (0.0171, 0.0046), (0.0160, 0.0050), (0.0150, 0.0040), (0.0140, 0.0010), (0.0, 0.0006)], "laiton" if self.iron else "zinc", seg=22, rot=rot)
            z = (b.zs[0] + b.zs[1]) / 2
            a = b.at(-b.ex * (B / 2 + 0.016), H - 0.22 * S, z)
            if self.kind == "L":
                n = b.way(-b.ex, 0)
                rot = Vector((0, 0, 1)).rotation_difference(n).to_matrix()
                p.lathe(a, [(0.013, 0.0), (0.013, 0.014), (0.0115, 0.016), (0.005, 0.016), (0.005, 0.020)], "plastique", seg=16, rot=rot)
        if self.kind == "L":
            s_ = -self.banks[0].ex
            p.text(self.spec["code"].split("-")[0].replace(" 8V (EV)", "").replace(" D5", ""), (s_ * (side + 0.0075), H * 0.545, zr + 0.080), 0.026, (0, 0, -s_), (0, 1, 0), mat=cast, depth=0.0016)
        self.pieces["bloc"] = p
        return p

    # --- attelage mobile -----------------------------------------------------------------------------------------------------
    def pin_angle(self, c):
        """Direction du maneton d'un cylindre quand l'arbre est à zéro (degrés, du haut vers la droite)."""
        return self.cyl[c][0].angle - self.phase[c]

    def vilebrequin(self):
        B, S, rm, rp, tw = self.B, self.S, self.rm, self.rp, self.tw
        snout, tail = self.zf + 0.115, self.zr - 0.016
        R_ = max(self.rcw, S / 2 + rp * 1.38) + 0.004
        m = Moule((-R_, -R_, self.zr - 0.02), (R_, R_, self.zf + 0.01), fo.STEP)
        lobes = []
        for z, cs in self.throws:
            for i, c in enumerate(cs):
                same = len(cs) == 1 or abs((self.pin_angle(cs[0]) - self.pin_angle(cs[1]) + 180) % 360 - 180) < 1
                a = self.pin_angle(c)
                sides = (1, -1) if len(cs) == 1 else ((1,) if i == 0 else (-1,))
                for s in sides:
                    zc = z + s * (self.wp + tw) / 2
                    m.bank(a)
                    r1 = rp * 1.36
                    prof = [(q[0], q[1] + S / 2) for q in arc(0, 0, r1, -96, 96, 15)]
                    prof += [(q[0], q[1]) for q in arc(0, 0, self.rcw, 118, 242, 19)]
                    prof = prof[:15] + [(rm * 1.16, 0.10 * B)] + prof[15:] + [(-rm * 1.16, 0.10 * B)]
                    m.add(prism(prof, zc - tw / 2, zc + tw / 2, min(0.0032, tw * 0.35)), 0)
                lobes.append((a, z if len(cs) == 1 else z + (1 if i == 0 else -1) * self.wp / 4, self.wp if len(cs) == 1 else self.wp / 2, same))
            if len(cs) == 2 and not same:
                m.bank((self.pin_angle(cs[0]) + self.pin_angle(cs[1])) / 2 if abs(self.pin_angle(cs[0]) - self.pin_angle(cs[1])) < 180 else self.pin_angle(cs[0]))
                m.add(rod((0, S / 2 * 0.97, z - 0.0022), (0, S / 2 * 0.97, z + 0.0022), rp * 1.42, edge=0.001), 0)
        m.bank()
        s = m.solid("forge")
        for z in self.mains:
            s = s + drill((0, 0, z - self.wm / 2 - 0.004), (0, 0, z + self.wm / 2 + 0.004), rm, "poli", seg=44)
        for a, z, w, same in lobes:
            c_, s_ = fo.rot(a)
            x, y = s_ * S / 2, c_ * S / 2
            s = s + drill((x, y, z - w / 2 - 0.004), (x, y, z + w / 2 + 0.004), rp, "poli", seg=40)
            s = s - drill((x * 1.6, y * 1.6, z), (x, y, z), 0.0028, "ombre", seg=8)
        s = s + drill((0, 0, self.zf - 0.005), (0, 0, self.zf + 0.018), 0.200 * B, "poli", seg=36)
        s = s + drill((0, 0, self.zf + 0.01), (0, 0, snout), 0.165 * B, "usine", seg=32)
        s = s - block((-0.0025, 0.150 * B, self.zf + 0.035), (0.0025, 0.2 * B, snout - 0.01), "ombre")
        s = s - drill((0, 0, snout - 0.03), (0, 0, snout + 0.01), 0.0065, "ombre", seg=12)
        s = s + drill((0, 0, self.zr + 0.01), (0, 0, tail), 0.46 * B, "usine", seg=48)
        for i in range(8):
            a = math.pi * 2 * i / 8
            s = s - drill((0.36 * B * math.cos(a), 0.36 * B * math.sin(a), tail - 0.01), (0.36 * B * math.cos(a), 0.36 * B * math.sin(a), tail + 0.012), 0.0052, "ombre", seg=10)
        s = s - drill((0, 0, tail - 0.01), (0, 0, tail + 0.018), 0.012, "usine", seg=20)
        p = Piece("vilebrequin")
        p.put(s)
        self.pieces["vilebrequin"] = p
        self.snout, self.tail = snout, tail
        # chapeaux de palier et leurs vis
        q = Piece("paliers")
        if self.kind != "H":
            w = self.wm / 2 + 0.001
            for i, z in enumerate(self.mains):
                lo, hi = max(z - w, self.zr + 0.0005), min(z + w, self.zf - 0.0005)
                h = min(-self.sk - 0.012, rm + 0.018)
                out = [(-0.575 * B, -0.0004), (-0.575 * B, -0.30 * h), (-0.40 * B, -h), (0.40 * B, -h), (0.575 * B, -0.30 * h), (0.575 * B, -0.0004)]
                cap = plate(out, lo, hi, "fonte", chamfer=0.0015) - drill((0, 0, lo - 0.01), (0, 0, hi + 0.01), rm + 0.0021, "usine", seg=40)
                q.put(cap)
                for s_ in (-1, 1):
                    q.bolt((s_ * 0.47 * B, -0.30 * h - 0.10 * h, (lo + hi) / 2), (0, -1, 0), 0.0075, 0.011, "acier_noir")
        self.pieces["paliers"] = q       # moteur à plat : vide, les paliers sont dans les deux demi-blocs

    def coussinets(self):
        p = Piece("coussinets")
        rm, w = self.rm, self.wm / 2 - 0.001
        for z in self.mains:
            ring = drill((0, 0, z - w), (0, 0, z + w), rm + 0.0020, "bronze", seg=40) - drill((0, 0, z - w - 0.01), (0, 0, z + w + 0.01), rm + 0.0002, "bronze", seg=40)
            groove = drill((0, 0, z - 0.0016), (0, 0, z + 0.0016), rm + 0.0012, "ombre", seg=40)
            ring = ring - groove - block((-0.1, -0.0002, z - 0.1), (0.1, 0.0002, z + 0.1), "ombre")
            p.put(ring, refine=0)
        self.pieces["coussinets"] = p

    def bielle(self, name, forged):
        """Pied en haut (axe de piston), tête à l'origine (maneton) ; l'axe du maneton est z."""
        B, R, w = self.B, self.R, self.wr
        rp, rb, rs = self.rp + 0.0017, self.rb, self.rpin + 0.0056
        m = Moule((-rb - 0.02, -rb - 0.012, -w / 2 - 0.002), (rb + 0.02, R + rs + 0.004, w / 2 + 0.002), 0.0012)
        m.add(rod((0, 0, -w / 2), (0, 0, w / 2), rb, edge=0.0012), 0)
        shoulder = rp + 0.150 * B
        m.add(box((0, 0.002, 0), (2 * shoulder - 0.004, 0.40 * B, w * 0.92), 0.004), 0.003)
        th = w * (0.96 if forged else 0.80)
        m.add(rod((0, R, -th / 2), (0, R, th / 2), rs, edge=0.0010), 0)
        a, b = 0.165 * B if not forged else 0.150 * B, 0.108 * B
        y0, y1 = rb * 0.80, R - rs * 0.75
        m.add(prism([(-a, y0), (a, y0), (b, y1), (-b, y1)], -th / 2, th / 2, 0.0014), 0.007)
        if forged:                       # profil en H : creusé par les flancs
            for s in (-1, 1):
                m.cut(prism([(s * a * 1.7, y0 + 0.012), (s * a * 0.42, y0 + 0.020), (s * b * 0.42, y1 - 0.010), (s * b * 1.7, y1 - 0.004)], -th * 0.30, th * 0.30, 0.002), 0.002)
        else:                            # profil en I : creusé sur les deux faces
            for s in (-1, 1):
                m.cut(prism([(-a * 0.60, y0 + 0.014), (a * 0.60, y0 + 0.014), (b * 0.52, y1 - 0.010), (-b * 0.52, y1 - 0.010)], s * th * 0.17, s * th * 0.8, 0.002), 0.002)
        s = m.solid("usine" if forged else "forge", 0.0002)
        s = s - drill((0, 0, -w), (0, 0, w), rp, "bronze", seg=40) - drill((0, R, -w), (0, R, w), self.rpin + 0.0002, "bronze", seg=28)
        for q in (-1, 1):
            s = s - block((q * rp * 0.9, -0.00035, -w), (q * rp * 0.9 + q * 0.05, 0.00035, w), "ombre") if q > 0 else s - block((-rp * 0.9 - 0.05, -0.00035, -w), (-rp * 0.9, 0.00035, w), "ombre")
        p = Piece(name)
        p.put(s, refine=0)
        for q in (-1, 1):
            x = q * (rp + 0.075 * B)
            p.bolt((x, -0.20 * B + 0.004, 0), (0, -1, 0), 0.0052, 0.0085, "acier_noir" if forged else "zinc", washer=False)
            p.lathe((x, 0.20 * B, 0), [(0.0046, 0.0), (0.0046, 0.0045), (0.0036, 0.006)], "acier_noir" if forged else "zinc", axis="y", seg=10)
        self.pieces[name] = p

    def piston(self, name, crown, forged):
        """Axe à l'origine, calotte vers le haut ; crown : creux (négatif) ou bombé, en fraction d'alésage."""
        B, CH = self.B, self.CH
        r = B / 2 - 0.00035
        low = -0.21 * B if not self.diesel else -0.30 * B
        land = CH - (0.205 if not self.diesel else 0.30) * B            # sous le dernier segment
        m = Moule((-r, low - 0.003, -r), (r, CH - 0.0045, r), 0.0014)
        m.add(rod((0, low, 0), (0, CH + 0.02, 0), r - 0.0004, edge=0.0012), 0)
        inner = r - 0.0058
        m.cut(both(rod((0, low - 0.03, 0), (0, land + 0.35 * (CH - land), 0), inner, edge=0.008), any_of([box((0, 0, 0), (2.2 * r, 1.0, 0.62 * r), 0.006)])), 0.004)
        for s in (-1, 1):                # les flancs sont évidés autour de l'axe
            m.cut(box((0, land - 0.0035 - 0.25, s * (0.68 * r + 0.10)), (3 * r, 0.5, 0.20), 0.004), 0.003)
            m.add(rod((0, 0, s * 0.33 * r), (0, 0, s * 0.70 * r), self.rpin + 0.0055, edge=0.0015), 0.004)
        s = m.solid("alu" if not forged else "alu_fin", 0.0003)
        head = drill((0, CH - 0.0055, 0), (0, CH, 0), r, "alu_fin", seg=60)
        s = s + head
        groove = [0.0012, 0.0012, 0.0024] if not self.diesel else [0.0022, 0.0020, 0.0030]
        y = CH - (0.062 if not self.diesel else 0.105) * B
        self.rings = []
        for h in groove:
            s = s - (drill((0, y - h, 0), (0, y, 0), r + 0.01, "ombre", seg=60) - drill((0, y - h - 0.001, 0), (0, y + 0.001, 0), r - 0.0034, "ombre", seg=48))
            self.rings.append((y - h / 2, h))
            y -= h + (0.034 if not self.diesel else 0.05) * B
        if self.diesel:                  # chambre creusée dans le piston
            bowl = turned([(0.0, CH - 0.055 * B), (0.10 * B, CH - 0.085 * B), (0.185 * B, CH - 0.16 * B), (0.25 * B, CH - 0.165 * B), (0.285 * B, CH - 0.12 * B), (0.265 * B, CH - 0.03 * B), (0.27 * B, CH + 0.01)], "suie", (0, 0, 0), (0, 1, 0), 40)
            s = s - bowl
        else:
            if crown < 0:
                s = s - turned([(0, CH + crown * B), (0.30 * B, CH + crown * B), (0.36 * B, CH + 0.001)], "alu_fin", (0, 0, 0), (0, 1, 0), 48)
            elif crown > 0:
                dome = Moule((-r, CH - 0.004, -r), (r, CH + crown * B + 0.004, r), 0.0014)
                dome.add(both(prism([(-0.44 * B, CH - 0.003), (0.44 * B, CH - 0.003), (0.10 * B, CH + crown * B), (-0.10 * B, CH + crown * B)], -0.40 * B, 0.40 * B, 0.004), rod((0, CH - 0.01, 0), (0, CH + 0.05, 0), 0.43 * B, edge=0.002)), 0)
                s = s + dome.solid("alu_fin", 0.0003)
            for dz, side, seat, d, rv, kind in self.valves:
                u = side * seat[0]
                at = np.array([-self.banks[0].ex * u, CH - 0.0014 + 0.0, dz])
                way = np.array([-self.banks[0].ex * side * d[0], d[1], 0.0])
                s = s - drill(at - way * 0.0004 + np.array([0, 0.0, 0]), at + way * 0.03, rv + 0.0014, "alu_fin", seg=28)
        s = s - drill((0, 0, -B), (0, 0, B), self.rpin, "usine", seg=28)
        p = Piece(name)
        p.put(s, refine=0.03)
        w = 0.40 * B
        pin = drill((0, 0, -w), (0, 0, w), self.rpin - 0.0001, "poli", seg=28) - drill((0, 0, -w - 0.01), (0, 0, w + 0.01), self.rpin * 0.55, "usine", seg=18)
        p.put(pin, refine=0)
        self.pieces[name] = p

    def segments(self):
        p = Piece("segments")
        r = self.B / 2 - 0.0001
        for i, (y, h) in enumerate(self.rings):
            ring = drill((0, y - h / 2 + 0.0001, 0), (0, y + h / 2 - 0.0001, 0), r, "poli" if i == 0 else "graphite" if i == 1 else "usine", seg=60) - drill((0, y - h, 0), (0, y + h, 0), r - 0.0031, "usine", seg=44)
            a = 2.1 * i + 0.4
            gap = block((-0.0004, y - h, 0.2 * r), (0.0004, y + h, r * 1.2), "ombre").transform(np.array([[math.cos(a), 0, math.sin(a), 0], [0, 1, 0, 0], [-math.sin(a), 0, math.cos(a), 0]], float))
            p.put(ring - gap, refine=0)
        self.pieces["segments"] = p


def describe(m):
    """Ce que le jeu doit savoir pour animer le moteur."""
    r = lambda v: round(float(v), 5)
    m.info["cotes"] = {"r": r(m.S / 2), "R": r(m.R), "H": r(m.H), "CH": r(m.CH), "B": r(m.B), "zf": r(m.zf), "zr": r(m.zr), "sk": r(m.sk), "W": r(m.W),
                       "wr": r(m.wr)}
    m.info["cylindres"] = [[c, r(m.cyl[c][0].angle), r(m.cyl[c][1]), r(m.phase[c]), m.cyl[c][0].ex] for c in sorted(m.cyl)]
    m.info["couleurs"] = m.look.get("paint", {})
    m.info["allumage"] = m.look.get("coil", "")
    m.info["admission"] = m.look.get("intake", "")
    m.info["meme_cote"] = bool(m.look.get("same", False))


def build(code, spec, order):
    """Fabrique toutes les pièces d'un moteur : renvoie (moteur, pièces)."""
    random.seed(sum(map(ord, code)))
    m = Moteur(code, spec, order)
    m.bloc()
    m.vilebrequin()
    m.coussinets()
    m.bielle("bielle", False)
    m.bielle("bielle_forgee", True)
    m.piston("piston", -0.012 if spec["cr"] > 9 or m.diesel else -0.03, False)
    m.segments()
    haut.build(m)
    annexes.build(m)
    describe(m)
    return m


# sur un V, la seconde rangée est la première vue dans un miroir : le jeu la retourne lui-même (motor_model.gd)
MIRROR = ("culasse", "joint", "joint_acier", "chapeaux_cames", "collecteur", "bride_echappement", "bride_admission")


def write(m, folder):
    """Tableaux bruts, l'un derrière l'autre ; le jeu les range dans ses propres fichiers (projet/tests/_range_moteurs.gd)."""
    meshes, blob = {}, []
    at = 0
    for name, piece in m.pieces.items():
        if not piece.sheets and not piece.verts:
            continue                      # rien à cet endroit sur ce moteur
        if name.endswith("_1") and name[:-2] in MIRROR:
            m.info.setdefault("miroir", []).append(name[:-2])
            continue
        g = fo.finish(piece)
        g, ao = fo.lighten(g, fo.occlusion(g), getattr(piece, "light", 0.0005))
        mat, uv, code = g["a"][:, 0], g["a"][:, 1:3], g["a"][:, 3]
        tube = np.isin(mat.astype(int), PIPED)
        color = np.stack([np.where(tube, 0.5, np.clip(uv[:, 0], 0, 1)), ao, np.clip(code, 0, 1), mat / 255.0], 1)
        where = {}
        for key, table in (("pos", g["v"]), ("nor", g["n"]), ("col", color), ("uv", uv), ("tri", g["f"][:, ::-1])):
            raw = np.ascontiguousarray(table, np.uint32 if key == "tri" else np.float32).tobytes()
            where[key] = [at, len(raw)]
            blob.append(raw)
            at += len(raw)
        meshes[name] = {"ou": where, "sommets": len(g["v"]), "triangles": len(g["f"]), "tuyaux": bool(tube.any())}
    m.info["mailles"] = meshes
    os.makedirs(folder, exist_ok=True)
    open(os.path.join(folder, m.code + ".bin"), "wb").write(b"".join(blob))
    json.dump(m.info, open(os.path.join(folder, m.code + ".json"), "w"), ensure_ascii=False)
    return sum(q["sommets"] for q in meshes.values()), sum(q["triangles"] for q in meshes.values())


# matières dont le dépliage sert (longueur d'un tuyau, étiquette, courroie) : les autres y rangent leur chaleur
PIPED = [i for i, name in enumerate(detail.NAMES) if int(detail.PALETTE[name][3]) in (detail.LOOM, detail.LABEL, detail.BELT, detail.BRAID, CHAIN)]


def main():
    data = json.load(open(sys.argv[1]))
    folder = sys.argv[2]
    names = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(LOOK)
    if "--quick" in sys.argv:
        fo.STEP = 0.0035
    os.makedirs(folder, exist_ok=True)
    detail.write_palette(os.path.join(folder, "palette.json"))
    for code in names:
        t = time.time()
        spec = data["moteurs"][code]
        m = build(code, spec, [int(c) for c in data["ordre"][spec["layout"]]])
        v, f = write(m, folder)
        print("%-8s %6d sommets %6d triangles  %.1f s  %s" % (code, v, f, time.time() - t, {k: q["sommets"] for k, q in m.info["mailles"].items()}))


if __name__ == "__main__":
    main()
