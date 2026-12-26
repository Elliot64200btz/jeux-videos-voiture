"""Pièces communes à tous les moteurs de l'établi : turbos, papillons, pompes, radiateurs, volants, calculateurs…

python3 moteurs_communs.py <dossier brut>   puis tests/_range_moteurs.tscn (code « communs »)

Chaque pièce est posée à l'origine par la face où elle se fixe. y vers le haut, z vers l'avant du moteur. Le jeu les place, les tourne
et les met à l'échelle (projet/scripts/motor/motor_model.gd) ; les tuyaux qui les relient sont dessinés par le jeu (motor_pipes.gd).
"""
import json
import math
import os
import subprocess
import sys

import numpy as np

import detail                             # charge Blender : doit précéder mathutils
import fonderie as fo
import moteurs_pieces as mp
from mathutils import Matrix, Vector
from detail import hull, rounded
from fonderie import Moule, Piece, arc, block, both, box, carve, drill, grown, join, minus, path, plate, prism, rod, turned

TAU = 2 * math.pi
PARTS = {}


def piece(light=0.0006):
    """Enregistre une pièce : la fonction reçoit une Piece vide portant son nom."""
    def keep(f):
        def make():
            p = Piece(f.__name__)
            p.light = light
            f(p)
            return p
        PARTS[f.__name__] = make
        return f
    return keep


def around(n, r, start=0.0):
    return [(r * math.cos(start + TAU * i / n), r * math.sin(start + TAU * i / n)) for i in range(n)]


def turn_to(way):
    """Rotation qui amène z sur la direction donnée."""
    return Vector((0, 0, 1)).rotation_difference(Vector(way).normalized()).to_matrix()


def teeth(n, r0, r1, duty=0.5):
    """Contour denté."""
    out = []
    for i in range(n):
        a = TAU * i / n
        w = TAU / n
        out += [(r0 * math.cos(a), r0 * math.sin(a)), (r0 * math.cos(a + w * (1 - duty) * 0.8), r0 * math.sin(a + w * (1 - duty) * 0.8)),
                (r1 * math.cos(a + w * (1 - duty)), r1 * math.sin(a + w * (1 - duty))), (r1 * math.cos(a + w * 0.92), r1 * math.sin(a + w * 0.92))]
    return out


def ring(n, r):
    return [(r * math.cos(TAU * i / n), r * math.sin(TAU * i / n)) for i in range(n)]


def flange(points, z0, z1, mat, holes, r=0.0042):
    """Bride découpée au laser, percée."""
    return carve(plate(points, z0, z1, mat, 0.0008), [drill((x, y, min(z0, z1) - 0.01), (x, y, max(z0, z1) + 0.01), r, mat, seg=12) for x, y in holes])


def spiral(center, radius, r0, r1, start, sweep, tail, n=22):
    """Ligne d'un escargot : le tube grossit en tournant, puis file tout droit."""
    pts, rad = [], []
    for i in range(n + 1):
        t = i / n
        a = start + sweep * t
        r = r0 + (r1 - r0) * t
        pts.append(np.array([center[0] + (radius + r * 0.55) * math.cos(a), center[1] + (radius + r * 0.55) * math.sin(a), center[2]]))
        rad.append(r)
    d = pts[-1] - pts[-2]
    d /= np.linalg.norm(d)
    if tail > 0:
        pts.append(pts[-1] + d * tail)
        rad.append(r1)
    return pts, rad, d


# --- turbo : l'axe tourne selon z, le compresseur vers l'avant ---------------------------------------------------------------------
# Taille de base : compresseur de 58 mm. Bride d'entrée de la turbine à l'origine, tournée vers le bas ; l'axe est à SHAFT.
SHAFT = (-0.047, 0.088, 0.0)


@piece(0.0008)
def turbo_chaud(p):
    c = SHAFT
    mo = Moule((-0.150, -0.002, -0.066), (0.062, 0.185, 0.040), 0.0021)
    pts, rad, _ = spiral((c[0], c[1], 0.0), 0.030, 0.0265, 0.0105, 0.10, TAU * 0.93, 0.0)
    mo.add(path(pts, rad), 0)
    mo.add(path([(0.0, 0.002, 0.0), (0.0005, 0.045, 0.0), (0.0, 0.090, 0.0)], [0.0275, 0.0268, 0.0262]), 0.006)
    mo.add(rod((c[0], c[1], -0.030), (c[0], c[1], 0.026), 0.040, edge=0.004), 0.006)
    mo.add(rod((c[0], c[1], -0.060), (c[0], c[1], -0.020), 0.034, 0.037, edge=0.002), 0.010)
    mo.add(rod((c[0], c[1], -0.062), (c[0], c[1], -0.054), 0.0425, edge=0.001), 0.002)
    mo.add(box((0.0, 0.006, 0.0), (0.100, 0.0125, 0.084), 0.003), 0.004)
    for a in (0.9, 2.4, 3.9, 5.4):        # nervures de fonderie
        mo.add(box((c[0] + 0.045 * math.cos(a), c[1] + 0.045 * math.sin(a), -0.022), (0.005, 0.005, 0.030), 0.002), 0.006)
    s = mo.solid("fonte_chaude", 0.0004)
    cut = [block((-1, -1, -1), (1, 0.0, 1), "usine"), drill((c[0], c[1], -0.07), (c[0], c[1], -0.020), 0.0290, "suie", 0.0255, seg=36), drill((c[0], c[1], -0.021), (c[0], c[1], 0.030), 0.0250, "suie", seg=36),
           drill((c[0], c[1], 0.0262), (c[0], c[1], 0.1), 0.0475, "usine", seg=44), block((-1, -1, -1), (1, 1, -0.0618), "usine")]
    for x in (-0.041, 0.041):
        for z in (-0.032, 0.032):
            cut.append(drill((x, -0.01, z), (x, 0.02, z), 0.0052, "usine", seg=12))
    cut.append(plate([(-0.020, -0.015), (0.020, -0.015), (0.020, 0.015), (-0.020, 0.015)], -0.01, 0.030, "suie", axis="y"))
    p.put(carve(s, cut), heat=1.0)
    for x in (-0.041, 0.041):
        for z in (-0.032, 0.032):
            p.lathe((x, 0.012, z), [(0.0042, 0.0), (0.0042, 0.013)], "zinc_jaune", axis="y", seg=8)
            p.bolt((x, 0.0125, z), (0, 1, 0), 0.0072, 0.0070, "bronze")
    for x, y in around(6, 0.0350, 0.3):   # vis du corps central
        p.bolt((c[0] + x, c[1] + y, 0.0262), (0, 0, 1), 0.0048, 0.0040, "acier", washer=False)


@piece(0.0006)
def turbo_corps(p):
    c = SHAFT
    mo = Moule((c[0] - 0.052, c[1] - 0.062, 0.020), (c[0] + 0.052, c[1] + 0.056, 0.082), 0.0019)
    mo.add(rod((c[0], c[1], 0.026), (c[0], c[1], 0.078), 0.0265, edge=0.003), 0)
    mo.add(rod((c[0], c[1], 0.026), (c[0], c[1], 0.0325), 0.0395, edge=0.0015), 0.004)
    mo.add(rod((c[0], c[1], 0.071), (c[0], c[1], 0.078), 0.0440, edge=0.0015), 0.004)
    mo.add(box((c[0], c[1] - 0.032, 0.052), (0.040, 0.044, 0.030), 0.004), 0.008)        # retour d'huile
    mo.add(box((c[0], c[1] + 0.030, 0.052), (0.028, 0.030, 0.026), 0.004), 0.007)        # arrivée
    for w in (-1, 1):
        mo.add(rod((c[0], c[1], 0.052), (c[0] + w * 0.040, c[1], 0.052), 0.0125, edge=0.002), 0.006)      # eau
    s = mo.solid("fonte", 0.0003)
    cut = [block((-1, -1, -1), (1, c[1] - 0.0535, 1), "usine"), block((-1, c[1] + 0.0445, -1), (1, 1, 1), "usine"), block((-1, -1, -1), (1, 1, 0.0262), "usine"), block((-1, -1, 0.078), (1, 1, 1), "usine"),
           drill((c[0], c[1], 0.0), (c[0], c[1], 0.1), 0.009, "usine", seg=18), drill((c[0], c[1] - 0.06, 0.052), (c[0], c[1] - 0.02, 0.052), 0.0085, "ombre", seg=14)]
    p.put(carve(s, cut), heat=0.45)
    # tuyau d'huile tressé, raccords
    p.lathe((c[0], c[1] + 0.0445, 0.052), [(0.0088, 0.0), (0.0088, 0.0085), (0.0058, 0.0088), (0.0058, 0.016), (0.0074, 0.0165), (0.0074, 0.024), (0.0050, 0.025)], "anodise", axis="y", seg=6)
    for w in (-1, 1):
        p.lathe((c[0] + w * 0.040, c[1], 0.052), [(0.0090, 0.0), (0.0090, 0.008), (0.0070, 0.0085), (0.0070, 0.016)], "zinc_jaune", seg=6, rot=turn_to((w, 0, 0)))
    for x in (-0.0145, 0.0145):
        p.bolt((c[0] + x, c[1] - 0.0535 + 0.0005, 0.052), (0, -1, 0), 0.0046, 0.0045, "zinc", washer=False)


@piece(0.0006)
def turbo_froid(p):
    """Carter de compresseur, axe à l'origine, sortie vers le haut : le jeu le tourne vers le tuyau suivant."""
    mo = Moule((-0.105, -0.092, 0.070), (0.105, 0.150, 0.176), 0.0020)
    pts, rad, d = spiral((0.0, 0.0, 0.104), 0.046, 0.0085, 0.0235, math.pi + 0.35, -(TAU * 0.97 + 0.35), 0.0)
    mo.add(path(pts, rad), 0)
    mo.add(path([pts[-1], (pts[-1][0] - 0.001, 0.045, 0.104), (pts[-1][0] - 0.001, 0.128, 0.104)], [0.0235, 0.0238, 0.0250]), 0.006)
    mo.add(rod((0, 0, 0.0785), (0, 0, 0.112), 0.058, 0.050, edge=0.003), 0.008)
    mo.add(rod((0, 0, 0.0785), (0, 0, 0.0855), 0.0665, edge=0.0015), 0.003)
    mo.add(rod((0, 0, 0.100), (0, 0, 0.168), 0.0430, 0.0405, edge=0.002), 0.007)
    s = mo.solid("alu", 0.0003)
    x = pts[-1][0] - 0.001
    cut = [block((-1, -1, -1), (1, 1, 0.0785), "alu_fin"), block((-1, -1, 0.1665), (1, 1, 1), "alu_fin"), block((-1, 0.124, -1), (1, 1, 1), "alu_fin"),
           drill((0, 0, 0.120), (0, 0, 0.18), 0.0308, "alu_fin", 0.0392, seg=44), drill((0, 0, 0.07), (0, 0, 0.121), 0.0308, "alu_fin", seg=44), drill((x, 0.070, 0.104), (x, 0.14, 0.104), 0.0210, "alu_fin", seg=32)]
    s = carve(s, cut)
    # nez et sortie usinés
    s = join([s, carve(turned([(0.0425, 0.150), (0.0425, 0.1665)], "alu_fin", seg=44), [drill((0, 0, 0.14), (0, 0, 0.18), 0.0350, "alu_fin", 0.0392, seg=44)])])
    p.put(s)
    p.lathe((x, 0.1185, 0.104), [(0.0250, 0.0), (0.0268, 0.0012), (0.0268, 0.0028), (0.0250, 0.0040)], "alu_fin", axis="y", seg=30, caps=False)
    for a, b in around(8, 0.0622, 0.2):
        p.bolt((a, b, 0.0855), (0, 0, 1), 0.0042, 0.0038, "zinc", washer=False)
    k = Vector((-0.052, 0.012, 0.128))
    p.lathe(k, [(0.0040, -0.006), (0.0040, 0.004), (0.0030, 0.0045), (0.0030, 0.013), (0.0037, 0.0135), (0.0030, 0.016)], "laiton", seg=10, rot=turn_to((-1, 0.2, 0.4)))


def wheel(p, r_in, r_out, z0, z1, hub0, hub1, blades, twist, mat, thick=0.0011, split=True, face=1):
    """Roue de turbo : moyeu bombé, aubes vrillées, une courte entre deux longues."""
    prof = [(hub0 + (hub1 - hub0) * (1 - (1 - t) ** 2.4), z0 + (z1 - z0) * t) for t in np.linspace(0, 1, 7)]
    p.lathe((0, 0, 0), ([(hub0, z0 - face * 0.0025)] if face > 0 else [(hub0, z0 + 0.0025)]) + prof, mat, seg=28)
    n = blades * (2 if split else 1)
    for i in range(n):
        short = split and i % 2
        a0 = TAU * i / n
        rows = []
        for t in np.linspace(0.0, 0.66 if short else 1.0, 6):
            z = z0 + (z1 - z0) * t
            hub = hub0 + (hub1 - hub0) * (1 - (1 - t) ** 2.4) - 0.0006
            tip = r_out + (r_in - r_out) * min(1.0, (t * 1.35)) ** 0.75
            ang = a0 + twist * t ** 1.6
            rows.append([(q * math.cos(ang + 0.10 * (q - hub) / r_out), q * math.sin(ang + 0.10 * (q - hub) / r_out), z) for q in np.linspace(hub, max(tip, hub + 0.0004), 4)])
        other = [[(x * math.cos(thick / max(math.hypot(x, y), 0.004)) - y * math.sin(thick / max(math.hypot(x, y), 0.004)), x * math.sin(thick / max(math.hypot(x, y), 0.004)) + y * math.cos(thick / max(math.hypot(x, y), 0.004)), z) for x, y, z in r_] for r_ in rows]
        p.grid(rows, mat, flip=False)
        p.grid(other, mat, flip=True)
        p.grid([[rows[k][-1], other[k][-1]] for k in range(len(rows))], mat, flip=True)
        p.grid([rows[-1], other[-1]], mat, flip=True)


@piece(0.0003)
def turbo_roue(p):
    """Les deux roues sur leur arbre : tourne autour de z."""
    wheel(p, 0.0298, 0.0405, 0.089, 0.117, 0.036, 0.0085, 6, -1.15, "alu_fin")
    p.lathe((0, 0, 0.117), [(0.0085, 0.0), (0.0072, 0.002), (0.0055, 0.0022), (0.0055, 0.0075), (0.0035, 0.0085), (0.0035, 0.0105)], "zinc_jaune", seg=6)
    wheel(p, 0.0245, 0.0246, -0.004, -0.030, 0.0235, 0.0090, 11, 0.95, "acier", split=False, face=-1)
    p.lathe((0, 0, -0.034), [(0.0060, 0.0), (0.0060, 0.0045)], "acier", seg=6)
    p.lathe((0, 0, -0.004), [(0.0055, 0.0), (0.0055, 0.095)], "poli", seg=14)


@piece(0.0006)
def coude_turbo(p):
    """Pied en fonte entre le collecteur et le turbo : part du tube (axe z), sort vers x négatif puis vers le haut. Bride à (-0.062, 0.052, 0)."""
    mo = Moule((-0.120, -0.034, -0.060), (0.034, 0.056, 0.060), 0.0021)
    mo.add(rod((0, 0, -0.030), (0, 0, 0.030), 0.0265, edge=0.003), 0)
    mo.add(path(*fo.bend([(0.0, 0.0, 0.0), (-0.030, 0.0, 0.0), (-0.055, 0.012, 0.0), (-0.062, 0.050, 0.0)], [0.0245, 0.0245, 0.0255, 0.0265])), 0.008)
    mo.add(box((-0.062, 0.0465, 0.0), (0.100, 0.0115, 0.084), 0.003), 0.005)
    mo.add(box((-0.035, 0.020, 0.0), (0.050, 0.040, 0.0065), 0.002), 0.008)
    s = carve(mo.solid("fonte_chaude", 0.0004), [block((-1, 0.052, -1), (1, 1, 1), "usine")])
    p.put(s, heat=0.95)
    for x in (-0.041, 0.041):
        for z in (-0.032, 0.032):
            p.bolt((-0.062 + x, 0.0405, z), (0, -1, 0), 0.0072, 0.0065, "bronze")


@piece(0.0006)
def coude(p):
    """Sortie de collecteur sans turbo : même départ, bride ronde vers le bas à (-0.040, -0.075, 0)."""
    mo = Moule((-0.092, -0.080, -0.044), (0.034, 0.034, 0.044), 0.0021)
    mo.add(rod((0, 0, -0.026), (0, 0, 0.026), 0.0255, edge=0.003), 0)
    mo.add(path(*fo.bend([(0.0, 0.0, 0.0), (-0.024, -0.006, 0.0), (-0.038, -0.030, 0.0), (-0.040, -0.074, 0.0)], [0.0235, 0.0235, 0.0245, 0.0255])), 0.008)
    pts = hull([(-0.040, 0.0, 0.033), (-0.040, 0.035, 0.0105), (-0.040, -0.035, 0.0105)])
    mo.add(prism([(a, b) for a, b in pts], -0.0745, -0.064, 0.002, axis="y"), 0.004)
    s = carve(mo.solid("fonte_chaude", 0.0004), [block((-1, -1, -1), (1, -0.0745, 1), "usine"), drill((-0.040, -0.09, 0), (-0.040, -0.05, 0), 0.0215, "suie", seg=26)])
    p.put(s, heat=0.85)
    for z in (-0.035, 0.035):
        p.bolt((-0.040, -0.0640, z), (0, 1, 0), 0.0066, 0.0065, "bronze")


@piece(0.00018)
def soupape(p):
    """Soupape de décharge externe : posée sur son tuyau (origine, vers y), sortie de côté (+x)."""
    p.heat = 0.6
    p.lathe((0, 0, 0), [(0.0215, 0.0), (0.0250, 0.0012), (0.0250, 0.0055), (0.0205, 0.0072), (0.0200, 0.030), (0.0220, 0.034)], "inox", axis="y", seg=30)
    p.lathe((0.016, 0.019, 0), [(0.0165, 0.0), (0.0165, 0.020), (0.0205, 0.0212), (0.0205, 0.0255), (0.0175, 0.0268)], "inox", axis="x", seg=26)
    p.lathe((0, 0.034, 0), [(0.0285, 0.0), (0.0300, 0.001), (0.0300, 0.0060), (0.0260, 0.0066), (0.0260, 0.0090), (0.0300, 0.0096), (0.0300, 0.0130), (0.0260, 0.0136), (0.0260, 0.0160), (0.0300, 0.0166), (0.0300, 0.0200), (0.0265, 0.0230), (0.0265, 0.036), (0.0240, 0.040), (0.0100, 0.0415)], "anodise", axis="y", seg=34)
    for x, z in around(6, 0.0225, 0.2):
        p.bolt((x, 0.0735, z), (0, 1, 0), 0.0030, 0.0020, "acier_noir", washer=False)
    for y in (0.043, 0.066):
        p.lathe((0, y, 0.026), [(0.0042, 0.0), (0.0042, 0.008), (0.0030, 0.0085), (0.0030, 0.016)], "laiton", seg=10)


@piece(0.00018)
def poumon(p):
    """Régulateur de pression d'origine : capsule et tige, axe z ; la patte se visse à l'origine."""
    p.lathe((0, 0.028, 0.0), [(0.008, -0.022), (0.024, -0.018), (0.0275, -0.012), (0.0285, -0.0115), (0.0285, -0.0085), (0.0275, -0.008), (0.0270, 0.006), (0.020, 0.016), (0.006, 0.018)], "zinc_jaune", seg=28)
    p.sweep([(0, 0.028, -0.020), (0, 0.027, -0.060), (0.0, 0.022, -0.100)], 0.0026, "zinc", sides=8, n=2)
    p.lathe((0, 0.028, 0.018), [(0.0034, 0.0), (0.0034, 0.010), (0.0041, 0.0105), (0.0030, 0.013)], "laiton", seg=10)
    p.put(plate([(-0.016, -0.004), (0.016, -0.004), (0.012, 0.024), (-0.012, 0.024)], -0.0235, -0.0210, "zinc_jaune", 0.0004), refine=0)


@piece(0.00018)
def decharge_origine(p):
    """Soupape de recirculation d'origine, en plastique : bride à l'origine, vers y."""
    p.lathe((0, 0, 0), [(0.0190, 0.0), (0.0190, 0.005), (0.0145, 0.007), (0.0145, 0.018), (0.0235, 0.021), (0.0245, 0.0225), (0.0245, 0.0275), (0.0225, 0.029), (0.0215, 0.040), (0.0150, 0.045), (0.0, 0.046)], "plastique", axis="y", seg=30)
    p.lathe((0.010, 0.012, 0), [(0.0105, 0.0), (0.0105, 0.026), (0.0120, 0.0275), (0.0105, 0.030)], "plastique", axis="x", seg=20)
    p.lathe((0, 0.045, 0), [(0.0034, 0.0), (0.0034, 0.010), (0.0042, 0.0108), (0.0028, 0.014)], "plastique", axis="y", seg=10)


@piece(0.00018)
def decharge(p):
    """Soupape à l'air libre : corps usiné, cornet de côté."""
    p.lathe((0, 0, 0), [(0.0230, 0.0), (0.0240, 0.001), (0.0240, 0.0050), (0.0180, 0.0065), (0.0180, 0.013), (0.0265, 0.0150), (0.0275, 0.016), (0.0275, 0.030), (0.0245, 0.0312), (0.0245, 0.0332), (0.0275, 0.0344), (0.0275, 0.0390), (0.0245, 0.0402), (0.0245, 0.0422), (0.0275, 0.0434), (0.0275, 0.0500), (0.0230, 0.0560), (0.0080, 0.0575)], "anodise", axis="y", seg=38)
    p.lathe((0.0215, 0.0225, 0), [(0.0130, 0.0), (0.0130, 0.012), (0.0145, 0.024), (0.0200, 0.034), (0.0212, 0.035), (0.0195, 0.0352), (0.0130, 0.024), (0.0110, 0.006)], "alu_fin", axis="x", seg=30, caps=False)
    p.lathe((0.0275, 0.0225, 0), [(0.0112, 0.0), (0.0112, 0.0005)], "ombre", axis="x", seg=20)
    p.lathe((0, 0.0570, 0), [(0.0052, 0.0), (0.0052, 0.005), (0.0032, 0.0055), (0.0032, 0.013), (0.0040, 0.0136), (0.0028, 0.0165)], "laiton", axis="y", seg=10)


# --- admission -----------------------------------------------------------------------------------------------------------------
@piece(0.0005)
def papillon(p):
    """Boîtier de papillon, alésage de 65 mm selon z : bride à l'origine, entrée d'air vers +z."""
    mo = Moule((-0.062, -0.052, -0.001), (0.066, 0.052, 0.062), 0.0020)
    mo.add(rod((0, 0, 0.0), (0, 0, 0.058), 0.0385, edge=0.002), 0)
    mo.add(prism([(-0.040, -0.040), (0.040, -0.040), (0.040, 0.040), (-0.040, 0.040)], 0.0, 0.0095, 0.004), 0.004)
    mo.add(rod((0, 0, 0.049), (0, 0, 0.058), 0.0415, edge=0.0015), 0.002)
    mo.add(rod((-0.052, 0, 0.028), (0.052, 0, 0.028), 0.0110, edge=0.0015), 0.007)
    mo.add(box((0.0, -0.040, 0.030), (0.030, 0.018, 0.030), 0.004), 0.007)
    s = mo.solid("alu", 0.0003)
    cut = [drill((0, 0, -0.01), (0, 0, 0.07), 0.0325, "alu_fin", seg=48), block((-1, -1, -1), (1, 1, 0), "alu_fin"), block((-1, -1, 0.0575), (1, 1, 1), "alu_fin"), drill((-0.06, 0, 0.028), (0.06, 0, 0.028), 0.0046, "usine", seg=12)]
    p.put(carve(s, cut))
    for x, y in ((-0.033, -0.033), (0.033, -0.033), (0.033, 0.033), (-0.033, 0.033)):
        p.bolt((x, y, 0.0095), (0, 0, 1), 0.0050, 0.0050, "zinc")
    # contacteur d'un côté, came du câble de l'autre
    p.put(join([block((-0.0705, -0.017, 0.013), (-0.0520, 0.017, 0.043), "plastique"), block((-0.0665, -0.031, 0.019), (-0.0540, -0.016, 0.037), "plastique")]), refine=0)
    p.put(carve(plate([(0.0, 0.0)] + [(0.0245 * math.cos(a), 0.0245 * math.sin(a)) for a in np.linspace(-0.6, 2.7, 16)], 0.0560, 0.0620, "zinc_jaune", axis="x"), []).translate((0, 0, 0)).transform(np.array([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0.028]], float)), refine=0)
    p.lathe((0.050, 0, 0.028), [(0.0068, 0.0), (0.0068, 0.016)], "ressort", axis="x", seg=16)
    p.bolt((0.0625, 0, 0.028), (1, 0, 0), 0.0055, 0.0045, "zinc", washer=False)


@piece(0.0003)
def papillon_volet(p):
    """Le volet et son axe, qui tournent avec l'accélérateur : axe x, au centre du boîtier."""
    p.lathe((-0.050, 0, 0), [(0.0040, 0.0), (0.0040, 0.100)], "usine", axis="x", seg=12)
    p.lathe((0, 0, -0.0009), [(0.0320, 0.0), (0.0322, 0.0003), (0.0322, 0.0015), (0.0320, 0.0018)], "laiton", seg=44)
    for x in (-0.014, 0.014):
        p.bolt((x, 0, 0.0035), (0, 0, 1), 0.0026, 0.0010, "zinc", washer=False)


@piece(0.0005)
def papillon_simple(p):
    """Un papillon par cylindre : corps usiné selon z, bride à l'origine, alésage de 46 mm."""
    mo = Moule((-0.036, -0.034, -0.001), (0.036, 0.034, 0.052), 0.0018)
    mo.add(rod((0, 0, 0.0), (0, 0, 0.050), 0.0272, edge=0.0015), 0)
    mo.add(box((0, 0, 0.005), (0.066, 0.056, 0.010), 0.0035), 0.003)
    mo.add(rod((-0.034, 0, 0.026), (0.034, 0, 0.026), 0.0075, edge=0.001), 0.004)
    mo.add(rod((0, 0.024, 0.016), (0, 0.033, 0.013), 0.0095, edge=0.001), 0.004)
    s = carve(mo.solid("alu", 0.0003), [drill((0, 0, -0.01), (0, 0, 0.06), 0.0230, "alu_fin", seg=40), block((-1, -1, -1), (1, 1, 0), "alu_fin"), block((-1, -1, 0.0495), (1, 1, 1), "alu_fin")])
    p.put(s)
    p.lathe((-0.036, 0, 0.026), [(0.0032, 0.0), (0.0032, 0.072)], "usine", axis="x", seg=10)
    p.put(drill((0, -0.0004, 0.0262), (0, 0.0010, 0.0262), 0.0226, "laiton", seg=30).transform(np.eye(4)[:3]), refine=0)
    for x in (-0.026, 0.026):
        p.bolt((x, -0.020 if x < 0 else 0.020, 0.010), (0, 0, 1), 0.0040, 0.0040, "zinc", washer=False)


@piece(0.00018)
def cornet(p):
    """Cornet d'admission : bouche évasée de 46 mm, vers +z."""
    prof = [(0.0250, 0.0), (0.0250, 0.010), (0.0246, 0.030), (0.0250, 0.050), (0.0275, 0.064), (0.0330, 0.073), (0.0385, 0.0750), (0.0405, 0.0735), (0.0412, 0.0745), (0.0400, 0.0765), (0.0375, 0.0772), (0.0320, 0.0752), (0.0258, 0.0650), (0.0232, 0.050), (0.0230, 0.0)]
    p.lathe((0, 0, 0), prof, "poli", seg=40, caps=False)


@piece(0.0005)
def carburateur(p):
    """Carburateur double corps inversé : embase à l'origine, vers le haut."""
    mo = Moule((-0.062, -0.001, -0.066), (0.062, 0.104, 0.066), 0.0021)
    mo.add(box((0, 0.004, 0), (0.078, 0.009, 0.104), 0.002), 0)
    for z in (-0.022, 0.022):
        mo.add(rod((0, 0.0, z), (0, 0.090, z), 0.0235, edge=0.002), 0.005)
    mo.add(box((0.0, 0.045, 0.0), (0.050, 0.060, 0.086), 0.005), 0.005)
    mo.add(box((-0.036, 0.056, 0.0), (0.040, 0.046, 0.074), 0.006), 0.006)     # cuve
    mo.add(box((0.0, 0.082, 0.0), (0.082, 0.010, 0.106), 0.004), 0.004)
    mo.add(rod((0.024, 0.036, 0.0), (0.052, 0.036, 0.0), 0.017, edge=0.002), 0.005)
    s = mo.solid("alu", 0.0003)
    cut = [block((-1, -1, -1), (1, 0, 1), "alu_fin"), block((-1, 0.0905, -1), (1, 1, 1), "alu_fin")]
    for z, r in ((-0.022, 0.0160), (0.022, 0.0180)):
        cut += [drill((0, -0.01, z), (0, 0.055, z), r, "ombre", seg=26), drill((0, 0.054, z), (0, 0.11, z), r - 0.002, "alu_fin", r + 0.0035, seg=26)]
    p.put(carve(s, cut))
    for z in (-0.022, 0.022):              # centreur
        p.lathe((0, 0.066, z), [(0.0068, 0.0), (0.0078, 0.002), (0.0078, 0.012), (0.0060, 0.013), (0.0050, 0.004)], "laiton", axis="y", seg=16, caps=False)
        p.put(block((0.0070, 0.068, z - 0.002), (0.0165, 0.076, z + 0.002), "laiton"), refine=0)
    p.lathe((0.052, 0.036, 0.0), [(0.0195, 0.0), (0.0195, 0.004), (0.0130, 0.010), (0.0050, 0.011)], "zinc", axis="x", seg=24)
    for x in (-0.030, 0.030):
        for z in (-0.044, 0.044):
            p.bolt((x, 0.0875, z), (0, 1, 0), 0.0034, 0.0030, "zinc", washer=False)
            p.bolt((x, 0.0085, z), (0, 1, 0), 0.0058, 0.0060, "zinc_jaune")
    p.lathe((-0.056, 0.074, 0.018), [(0.0072, 0.0), (0.0072, 0.007), (0.0042, 0.0075), (0.0042, 0.022)], "laiton", seg=12, rot=turn_to((-1, 0, 0)))
    p.put(carve(plate([(0, 0)] + [(0.021 * math.cos(a), 0.021 * math.sin(a)) for a in np.linspace(-0.5, 2.6, 14)], 0.058, 0.063, "zinc_jaune"), []).translate((0.010, 0.022, 0.0)), refine=0)
    p.lathe((0.010, 0.022, 0.050), [(0.0040, 0.0), (0.0040, 0.016)], "zinc", seg=10)


@piece(0.0008)
def boite_air(p):
    """Boîte à air d'origine : sortie ronde à l'origine, vers -z ; la boîte est derrière (+z)."""
    mo = Moule((-0.105, -0.145, -0.002), (0.105, 0.060, 0.262), 0.0034)
    mo.add(path([(0, 0, 0.0), (0, 0, 0.034), (0, -0.030, 0.070)], [0.034, 0.034, 0.040]), 0)
    mo.add(box((0, -0.028, 0.152), (0.186, 0.074, 0.190), 0.014), 0.012)
    mo.add(box((0, -0.098, 0.152), (0.180, 0.066, 0.184), 0.014), 0.002)
    mo.add(box((0, -0.0645, 0.152), (0.200, 0.010, 0.204), 0.004), 0.002)
    for z in np.linspace(0.085, 0.220, 5):
        mo.add(box((0, 0.0085, z), (0.150, 0.0065, 0.006), 0.002), 0.004)
    s = mo.solid("plastique", 0.0004)
    p.put(carve(s, [drill((0, 0, -0.01), (0, 0, 0.028), 0.0300, "ombre", seg=30), block((-1, -1, -1), (1, 1, 0.0), "plastique")]))
    p.lathe((0, 0, 0.002), [(0.0340, 0.0), (0.0358, 0.002), (0.0340, 0.004)], "plastique", seg=30, caps=False)
    for x, z in ((-0.100, 0.10), (-0.100, 0.20), (0.100, 0.10), (0.100, 0.20)):
        w = 1 if x > 0 else -1
        p.put(join([block((x - 0.0015, -0.084, z - 0.010), (x + 0.0015, -0.046, z + 0.010), "zinc"), block((x - 0.005 * w - 0.002, -0.050, z - 0.008), (x + 0.002, -0.046, z + 0.008), "zinc")]), refine=0)
    p.lathe((0.050, -0.100, 0.240), [(0.030, 0.0), (0.030, 0.022)], "plastique", seg=26)


@piece(0.00018)
def cone(p):
    """Filtre à air conique en coton : manchon à l'origine, vers +z."""
    p.lathe((0, 0, 0), [(0.0375, 0.0), (0.0385, 0.001), (0.0385, 0.026), (0.0560, 0.032), (0.0725, 0.034), (0.0735, 0.036), (0.0735, 0.044), (0.0700, 0.046)], "durite", seg=40)
    p.lathe((0, 0, 0.0005), [(0.0345, 0.0), (0.0345, 0.0005)], "ombre", seg=24)
    n = 44
    rows = []
    for t, r in ((0.0, 0.0680), (0.5, 0.0600), (1.0, 0.0520)):
        z = 0.045 + 0.118 * t
        rows.append([((r + (0.0 if k % 2 else -0.0065)) * math.cos(TAU * k / (2 * n)), (r + (0.0 if k % 2 else -0.0065)) * math.sin(TAU * k / (2 * n)), z) for k in range(2 * n + 1)])
    p.grid(rows, "coton", flip=True)
    p.lathe((0, 0, 0.160), [(0.0510, 0.0), (0.0550, 0.001), (0.0550, 0.008), (0.0520, 0.012), (0.0440, 0.0135)], "poli", seg=40)
    p.lathe((0, 0, 0.1735), [(0.0440, 0.0), (0.0300, -0.006), (0.0, -0.008)], "poli", seg=40)
    p.clamp((0, 0, 0.013), (0, 0, 1), 0.0388, "zinc")


# --- carburant, allumage -------------------------------------------------------------------------------------------------------------
@piece(0.00018)
def injecteur(p):
    """Injecteur d'essence : pointe à l'origine, monte selon y, prise vers +x."""
    p.lathe((0, 0, 0), [(0.0040, -0.012), (0.0055, -0.010), (0.0060, -0.004), (0.0074, -0.0035), (0.0074, 0.0)], "usine", axis="y", seg=16)
    p.lathe((0, 0, 0), [(0.0066, 0.0), (0.0092, 0.001), (0.0098, 0.004), (0.0098, 0.024), (0.0080, 0.027), (0.0062, 0.028), (0.0062, 0.040)], "peinture_vive", axis="y", seg=20)
    for y in (-0.0035, 0.041):
        p.lathe((0, y, 0), [(0.0060, 0.0), (0.0078, 0.001), (0.0078, 0.003), (0.0060, 0.004)], "durite", axis="y", seg=16, caps=False)
    p.lathe((0, 0.040, 0), [(0.0058, 0.0), (0.0058, 0.010)], "usine", axis="y", seg=16)
    p.put(block((0.006, 0.012, -0.0065), (0.024, 0.023, 0.0065), "plastique"), refine=0)


@piece(0.00018)
def injecteur_diesel(p):
    """Porte-injecteur : pointe à l'origine, monte selon y."""
    p.lathe((0, 0, 0), [(0.0045, -0.020), (0.0058, -0.018), (0.0085, 0.0), (0.0110, 0.001), (0.0110, 0.024), (0.0085, 0.026), (0.0085, 0.052), (0.0100, 0.0525), (0.0100, 0.063), (0.0060, 0.064), (0.0060, 0.072)], "zinc_jaune", axis="y", seg=18)
    p.lathe((0, 0.004, 0), [(0.0128, 0.0), (0.0128, 0.012)], "acier", axis="y", seg=6)
    p.lathe((0, 0.040, 0), [(0.0034, 0.0), (0.0034, 0.017), (0.0040, 0.0175), (0.0028, 0.020)], "laiton", axis="x", seg=10)
    p.lathe((0, 0.040, 0), [(0.0034, 0.0), (0.0034, 0.017), (0.0040, 0.0175), (0.0028, 0.020)], "laiton", seg=10, rot=turn_to((-1, 0, 0)))


@piece(0.00018)
def injecteur_rampe(p):
    """Injecteur à commande électrique : même posage, tête noire et arrivée de côté."""
    p.lathe((0, 0, 0), [(0.0042, -0.022), (0.0068, -0.018), (0.0085, 0.0), (0.0098, 0.002), (0.0098, 0.040), (0.0120, 0.042), (0.0120, 0.062)], "usine", axis="y", seg=20)
    p.lathe((0, 0.062, 0), [(0.0128, 0.0), (0.0135, 0.002), (0.0135, 0.020), (0.0100, 0.026), (0.0, 0.027)], "plastique", axis="y", seg=22)
    p.put(block((0.006, 0.066, -0.009), (0.030, 0.080, 0.009), "plastique_gris"), refine=0)
    p.lathe((0, 0.050, 0), [(0.0072, 0.0), (0.0072, 0.024), (0.0095, 0.0245), (0.0095, 0.036), (0.0060, 0.037)], "zinc_jaune", seg=12, rot=turn_to((-1, 0.35, 0)))
    p.put(plate([(-0.030, -0.008), (0.012, -0.012), (0.016, 0.0), (0.012, 0.012), (-0.030, 0.008)], 0.030, 0.0385, "acier", 0.001, axis="y"), refine=0)
    p.bolt((-0.022, 0.0385, 0), (0, 1, 0), 0.0065, 0.0060, "zinc")


@piece(0.00018)
def bobine(p):
    """Bobine-crayon posée dans le puits de bougie : le dessus du cache est à l'origine."""
    p.lathe((0, -0.050, 0), [(0.0095, 0.0), (0.0105, 0.002), (0.0105, 0.050), (0.0135, 0.052), (0.0135, 0.054)], "durite", axis="y", seg=18)
    p.slab(rounded(0.027, 0.052, 0.005), 0.003, 0.024, "plastique", lambda a, b, h: (b + 0.004, h, a), bevel=0.0025)
    p.slab(rounded(0.016, 0.030, 0.003), 0.024, 0.028, "plastique_gris", lambda a, b, h: (b, h, a), bevel=0.001)
    p.put(block((-0.038, 0.007, -0.008), (-0.020, 0.020, 0.008), "plastique_gris"), refine=0)
    p.bolt((0.026, 0.024, 0), (0, 1, 0), 0.0046, 0.0044, "zinc")


@piece(0.00018)
def bougie(p):
    """Bougie : siège à l'origine, monte selon y, culot vers le bas."""
    p.lathe((0, 0, 0), [(0.0045, -0.019), (0.0062, -0.0185), (0.0066, 0.0), (0.0098, 0.0005), (0.0098, 0.0035), (0.0080, 0.004)], "zinc", axis="y", seg=16)
    p.lathe((0, 0.004, 0), [(0.0118, 0.0), (0.0118, 0.011)], "zinc", axis="y", seg=6)
    p.lathe((0, 0.015, 0), [(0.0082, 0.0), (0.0075, 0.003), (0.0055, 0.004)] + [(0.0055 + (0.0007 if k % 2 else 0.0), 0.006 + 0.0032 * k) for k in range(7)] + [(0.0045, 0.029)], "ceramique", axis="y", seg=16)
    p.lathe((0, 0.044, 0), [(0.0032, 0.0), (0.0036, 0.003), (0.0028, 0.006), (0.0034, 0.009), (0.0, 0.010)], "laiton", axis="y", seg=10)
    p.sweep([(0.0052, -0.019, 0), (0.0050, -0.0225, 0), (0.0010, -0.0232, 0)], 0.0011, "acier", sides=6, n=3)


@piece(0.00018)
def embout(p):
    """Capuchon de fil de bougie : ferme le puits ; le fil part selon +x."""
    p.lathe((0, -0.030, 0), [(0.0100, 0.0), (0.0108, 0.002), (0.0108, 0.026), (0.0170, 0.030), (0.0178, 0.0315), (0.0178, 0.0345), (0.0120, 0.036), (0.0110, 0.046), (0.0100, 0.052), (0.0, 0.053)], "durite", axis="y", seg=20)
    p.sweep([(0.0, 0.012, 0.0), (0.012, 0.014, 0.0), (0.026, 0.014, 0.0)], [0.0088, 0.0078, 0.0062], "durite", sides=14, n=3)


def _allumeur(p, n):
    """Allumeur : corps dans l'axe de l'arbre à cames (origine), tête vers -z, une sortie par cylindre."""
    p.lathe((0, 0, 0), [(0.0300, 0.0), (0.0330, -0.002), (0.0330, -0.010), (0.0270, -0.014), (0.0270, -0.030), (0.0390, -0.034), (0.0390, -0.040)], "alu", seg=32)
    p.lathe((0, 0, -0.040), [(0.0385, 0.0), (0.0390, -0.002), (0.0375, -0.024), (0.0330, -0.030), (0.0, -0.031)], "plastique_lisse", seg=32)
    p.lathe((0, 0, -0.068), [(0.0085, 0.0), (0.0080, -0.016), (0.0062, -0.0165)], "plastique_lisse", seg=14)
    for x, y in around(n, 0.0245, 0.4):
        p.lathe((x, y, -0.066), [(0.0085, 0.0), (0.0080, -0.017), (0.0062, -0.0175)], "plastique_lisse", seg=14)
    for w in (-1, 1):
        p.put(block((w * 0.0395 - 0.0012, -0.007, -0.052), (w * 0.0395 + 0.0012, 0.007, -0.030), "zinc"), refine=0)
    p.put(block((-0.016, 0.026, -0.028), (0.016, 0.044, -0.012), "plastique_gris"), refine=0)


@piece(0.00018)
def allumeur_4(p):
    _allumeur(p, 4)


@piece(0.00018)
def allumeur_6(p):
    _allumeur(p, 6)


@piece(0.0004)
def bloc_bobines(p):
    """Bloc de bobines jumostatiques : semelle à l'origine, quatre sorties vers le haut."""
    p.slab(rounded(0.110, 0.076, 0.008), 0.0, 0.034, "plastique", lambda a, b, h: (b, h, a), bevel=0.003)
    for x in (-0.018, 0.018):
        for z in (-0.032, 0.032):
            p.lathe((x, 0.034, z), [(0.0120, 0.0), (0.0108, 0.004), (0.0098, 0.022), (0.0072, 0.0225)], "plastique", axis="y", seg=16)
    for x in (-0.034, 0.034):
        for z in (-0.050, 0.050):
            p.bolt((x, 0.026, z), (0, 1, 0), 0.0045, 0.0045, "zinc")
    p.put(block((-0.012, 0.006, 0.054), (0.012, 0.024, 0.072), "plastique_gris"), refine=0)


@piece(0.00018)
def bougie_chaude(p):
    """Bougie de préchauffage : siège à l'origine, monte selon y."""
    p.lathe((0, 0, 0), [(0.0030, -0.024), (0.0034, -0.012), (0.0056, -0.010), (0.0058, 0.0), (0.0070, 0.0005), (0.0070, 0.007)], "zinc", axis="y", seg=6)
    p.lathe((0, 0.007, 0), [(0.0044, 0.0), (0.0044, 0.022), (0.0024, 0.023), (0.0024, 0.034)], "usine", axis="y", seg=12)
    p.lathe((0, 0.024, 0), [(0.0052, 0.0), (0.0052, 0.004)], "laiton", axis="y", seg=6)


@piece(0.0006)
def pompe_injection(p):
    """Pompe rotative : poulie vers l'avant à l'origine, corps vers -z, sorties derrière."""
    mo = Moule((-0.070, -0.066, -0.195), (0.066, 0.086, 0.002), 0.0023)
    mo.add(rod((0, 0, -0.160), (0, 0, -0.022), 0.050, edge=0.004), 0)
    mo.add(prism(hull([(0, 0, 0.046), (0.048, 0.040, 0.012), (-0.048, 0.040, 0.012), (0.0, -0.056, 0.012)]), -0.032, -0.018, 0.003), 0.004)
    mo.add(box((0.0, 0.040, -0.095), (0.074, 0.062, 0.110), 0.008), 0.008)
    mo.add(box((-0.045, -0.010, -0.100), (0.034, 0.060, 0.070), 0.008), 0.008)
    mo.add(rod((0, 0, -0.188), (0, 0, -0.150), 0.036, edge=0.003), 0.004)
    s = mo.solid("alu", 0.0004)
    p.put(carve(s, [block((-1, 0.071, -1), (1, 1, 1), "alu_fin"), block((-1, -1, -1), (1, 1, -0.186), "usine"), block((-1, -1, -0.018), (1, 1, 1), "alu_fin")]))
    p.lathe((0, 0, -0.018), [(0.018, 0.0), (0.018, 0.018)], "usine", seg=20)
    for x, y in around(6, 0.022, 0.2):
        p.lathe((x, y, -0.186), [(0.0068, 0.0), (0.0068, -0.012), (0.0055, -0.0125), (0.0055, -0.022)], "zinc_jaune", seg=6)
    p.lathe((0, 0, -0.186), [(0.0100, 0.0), (0.0100, -0.010)], "zinc", seg=6)
    p.lathe((0.022, 0.071, -0.110), [(0.0080, 0.0), (0.0080, 0.010), (0.0050, 0.0105), (0.0050, 0.026)], "zinc_jaune", axis="y", seg=6)
    p.lathe((-0.018, 0.071, -0.070), [(0.0060, 0.0), (0.0060, 0.012)], "usine", axis="y", seg=14)
    p.put(plate(hull([(0, 0, 0.011), (0.050, 0.012, 0.007)]), 0.082, 0.086, "zinc_jaune", axis="y").translate((-0.018, 0, -0.070)), refine=0)
    for x in (-0.028, 0.028):
        for z in (-0.140, -0.052):
            p.bolt((x, 0.071, z), (0, 1, 0), 0.0042, 0.0040, "zinc", washer=False)


@piece(0.0006)
def pompe_haute(p):
    """Pompe haute pression à trois pistons : même posage que la rotative."""
    mo = Moule((-0.074, -0.066, -0.115), (0.074, 0.082, 0.002), 0.0022)
    mo.add(rod((0, 0, -0.105), (0, 0, -0.020), 0.040, edge=0.004), 0)
    for i in range(3):
        a = math.pi / 2 + TAU * i / 3
        mo.add(rod((0, 0, -0.066), (0.070 * math.cos(a), 0.070 * math.sin(a), -0.066), 0.0225, edge=0.003), 0.006)
    mo.add(prism(hull([(0, 0, 0.040), (0.046, 0.036, 0.011), (-0.046, 0.036, 0.011), (0.0, -0.050, 0.011)]), -0.030, -0.018, 0.003), 0.004)
    p.put(carve(mo.solid("alu", 0.0004), [block((-1, -1, -0.018), (1, 1, 1), "alu_fin"), block((-1, 0.069, -1), (1, 1, 1), "alu_fin")]))
    p.lathe((0, 0, -0.018), [(0.016, 0.0), (0.016, 0.018)], "usine", seg=20)
    p.lathe((0, 0.069, -0.066), [(0.0100, 0.0), (0.0100, 0.010), (0.0062, 0.0105), (0.0062, 0.022)], "zinc_jaune", axis="y", seg=6)
    p.put(block((-0.014, -0.016, -0.140), (0.018, 0.016, -0.100), "plastique"), refine=0)
    p.lathe((0.026, -0.020, -0.100), [(0.0060, 0.0), (0.0060, -0.024)], "zinc", seg=12)


@piece(0.0006)
def pompe_ligne(p):
    """Pompe en ligne à six éléments : même posage, sorties sur le dessus tous les 30 mm."""
    mo = Moule((-0.056, -0.076, -0.330), (0.056, 0.080, 0.002), 0.0026)
    mo.add(box((0, -0.004, -0.165), (0.078, 0.104, 0.250), 0.008), 0)
    mo.add(box((0, -0.036, -0.165), (0.092, 0.052, 0.250), 0.012), 0.006)
    mo.add(box((0, -0.010, -0.300), (0.094, 0.110, 0.050), 0.014), 0.006)
    mo.add(rod((0, -0.030, -0.050), (0, -0.030, -0.018), 0.043, edge=0.003), 0.006)
    p.put(carve(mo.solid("alu", 0.0005), [block((-1, 0.0475, -1), (1, 1, 1), "alu_fin"), block((-1, -1, -0.018), (1, 1, 1), "alu_fin")]))
    p.lathe((0, -0.030, -0.018), [(0.018, 0.0), (0.018, 0.018)], "usine", seg=20)
    for i in range(6):
        z = -0.075 - 0.032 * i
        p.lathe((0, 0.0475, z), [(0.0125, 0.0), (0.0125, 0.010), (0.0095, 0.0105), (0.0095, 0.022), (0.0072, 0.023), (0.0072, 0.031)], "zinc_jaune", axis="y", seg=12)
    p.lathe((0.052, 0.018, -0.300), [(0.0090, -0.010), (0.0090, 0.006), (0.0050, 0.0065), (0.0050, 0.020)], "zinc", axis="x", seg=12)


@piece(0.0004)
def pompe_essence(p):
    """Pompe à essence en ligne : couchée selon z, posée à l'origine dans son collier."""
    p.lathe((0, 0.030, 0), [(0.0100, -0.092), (0.0215, -0.088), (0.0225, -0.084), (0.0225, 0.080), (0.0215, 0.084), (0.0120, 0.088), (0.0120, 0.092)], "zinc", seg=30)
    p.lathe((0, 0.030, 0), [(0.0090, 0.092), (0.0090, 0.100), (0.0060, 0.1005), (0.0060, 0.116)], "laiton", seg=6)
    p.lathe((0, 0.030, 0), [(0.0085, -0.092), (0.0085, -0.112)], "zinc_jaune", seg=14)
    for z in (-0.045, 0.045):
        p.lathe((0, 0.030, z - 0.011), [(0.0232, 0.0), (0.0262, 0.0008), (0.0262, 0.0212), (0.0232, 0.022)], "durite", seg=30, caps=False)
        p.put(block((-0.030, 0.0, z - 0.010), (0.030, 0.0035, z + 0.010), "acier_noir"), refine=0)
        for x in (-0.024, 0.024):
            p.bolt((x, 0.0035, z), (0, 1, 0), 0.0050, 0.0050, "zinc")
    for x in (-0.010, 0.010):
        p.bolt((x, 0.036, -0.090), (0, 0, -1), 0.0035, 0.0080, "laiton", washer=False)


@piece(0.0004)
def filtre_essence(p):
    p.lathe((0, 0.034, 0), [(0.0060, -0.080), (0.0060, -0.062), (0.0280, -0.058), (0.0300, -0.054), (0.0300, 0.054), (0.0280, 0.058), (0.0060, 0.062), (0.0060, 0.080)], "anodise", seg=30)
    p.put(block((-0.034, 0.0, -0.012), (0.034, 0.004, 0.012), "acier_noir"), refine=0)
    p.lathe((0, 0.034, -0.010), [(0.0305, 0.0), (0.0318, 0.0005), (0.0318, 0.0195), (0.0305, 0.020)], "acier_noir", seg=30, caps=False)


@piece(0.00018)
def regulateur(p):
    """Régulateur de pression d'essence, au bout de la rampe : axe z."""
    p.lathe((0, 0, 0), [(0.0120, 0.0), (0.0120, 0.012), (0.0235, 0.014), (0.0245, 0.0155), (0.0245, 0.0205), (0.0225, 0.022), (0.0215, 0.040), (0.0100, 0.0445), (0.0, 0.045)], "anodise", seg=28)
    p.lathe((0, 0, 0.0445), [(0.0030, 0.0), (0.0030, 0.012), (0.0038, 0.0126), (0.0028, 0.015)], "laiton", seg=10)


# --- huile ---------------------------------------------------------------------------------------------------------------------------
@piece(0.0005)
def pompe_huile(p):
    """Pompe à huile au nez du vilebrequin : axe z, plan de pose à l'origine, 17 mm d'épaisseur."""
    out = hull([(0, 0, 0.050), (0.034, -0.052, 0.018), (-0.040, 0.030, 0.014), (0.042, 0.030, 0.012), (-0.030, -0.050, 0.012)])
    mo = Moule((-0.070, -0.082, -0.001), (0.070, 0.062, 0.026), 0.0019)
    mo.add(prism(out, 0.0, 0.0115, 0.002), 0)
    mo.add(rod((0, 0, 0.0), (0, 0, 0.0205), 0.040, edge=0.002), 0.004)
    mo.add(path([(0.030, -0.020, 0.013), (0.034, -0.052, 0.013)], 0.012), 0.005)
    for a in (0.5, 1.6, 2.7, 3.8):
        mo.add(box((0.047 * math.cos(a), 0.047 * math.sin(a), 0.012), (0.012, 0.012, 0.010), 0.002), 0.004)
    s = carve(mo.solid("alu", 0.0003), [drill((0, 0, -0.01), (0, 0, 0.03), 0.0235, "alu_fin", seg=36), block((-1, -1, -1), (1, 1, 0), "alu_fin"), drill((0, 0, -0.01), (0, 0, 0.012), 0.0345, "alu_fin", seg=40)])
    p.put(s)
    # les deux rotors, vus par l'arrière
    outer = plate([((0.0338) * math.cos(TAU * i / 40), (0.0338) * math.sin(TAU * i / 40)) for i in range(40)], 0.0008, 0.0115, "usine") - plate([((0.0268 + 0.0026 * math.cos(9 * TAU * i / 72)) * math.cos(TAU * i / 72), (0.0268 + 0.0026 * math.cos(9 * TAU * i / 72)) * math.sin(TAU * i / 72)) for i in range(72)], 0.0, 0.02, "usine")
    p.put(outer, refine=0)
    for x, y in ((-0.040, 0.030), (0.042, 0.030), (-0.030, -0.050), (0.050, -0.052)):
        p.bolt((x, y, 0.0115), (0, 0, 1), 0.0050, 0.0055, "zinc_jaune", washer=False)
    p.lathe((0, 0, 0.0205), [(0.0330, 0.0), (0.0330, 0.0022), (0.0245, 0.0026)], "durite", seg=36, caps=False)


@piece(0.0004)
def crepine(p):
    """Crépine : bride sous le bloc à l'origine ; tuyau vers le bas (1 = profondeur du carter) et l'arrière."""
    p.put(carve(plate(hull([(-0.020, 0, 0.008), (0.020, 0, 0.008), (0, 0, 0.015)]), -0.006, 0.0, "zinc", 0.0008, axis="y"), []), refine=0)
    p.sweep([(0, -0.004, 0), (0, -0.030, 0), (0, -0.052, -0.030), (0, -0.066, -0.085), (0, -0.082, -0.120)], 0.0090, "zinc_jaune", sides=14, n=6)
    p.lathe((0, -0.0945, -0.124), [(0.0270, 0.0), (0.0285, 0.0010), (0.0285, 0.0060), (0.0180, 0.0140), (0.0090, 0.0165)], "zinc_jaune", axis="y", seg=26)
    p.lathe((0, -0.0948, -0.124), [(0.0, 0.0), (0.0262, 0.0002)], "tresse", axis="y", seg=26)


@piece(0.0003)
def filtre_huile(p):
    """Filtre à huile : portée à l'origine, le long de z."""
    p.lathe((0, 0, 0), [(0.0330, 0.0), (0.0350, 0.0010), (0.0350, 0.0050), (0.0375, 0.0060), (0.0380, 0.0080), (0.0380, 0.0680), (0.0360, 0.0740)], "peinture_vive", seg=36)
    n = 14
    p.put(plate(teeth(n, 0.0330, 0.0352, 0.5), 0.0730, 0.0880, "peinture_vive", 0.0), refine=0)
    p.lathe((0, 0, 0.0880), [(0.0325, 0.0), (0.0290, 0.0020), (0.0, 0.0022)], "peinture_vive", seg=28)
    p.lathe((0, 0, -0.0030), [(0.0335, 0.0), (0.0345, 0.0010), (0.0335, 0.0030), (0.0290, 0.0030)], "durite", seg=36, caps=False)


@piece(0.0006)
def pompe_seche(p):
    """Pompe de carter sec à trois étages : arbre selon z, poulie vers l'avant à l'origine."""
    for i, (z0, z1) in enumerate(((-0.028, -0.050), (-0.052, -0.092), (-0.094, -0.134), (-0.136, -0.176))):
        pts = hull([(0, 0.022, 0.033), (0, -0.022, 0.033)])
        p.put(plate(pts, z0, z1, "alu_fin" if i % 2 else "anodise", 0.0010))
    for x, y in ((-0.024, 0.040), (0.024, 0.040), (-0.024, -0.040), (0.024, -0.040)):
        p.bolt((x, y, -0.028), (0, 0, 1), 0.0045, 0.0050, "zinc", washer=False)
    p.lathe((0, 0.0, -0.028), [(0.0110, 0.0), (0.0110, 0.028)], "usine", seg=18)
    for z in (-0.072, -0.114, -0.156):
        for w in (-1, 1):
            p.lathe((w * 0.031, 0.0, z), [(0.0140, 0.0), (0.0140, 0.007), (0.0110, 0.0075), (0.0110, 0.014)], "anodise", seg=6, rot=turn_to((w, 0, 0)))
    p.put(plate(teeth(30, 0.0300, 0.0322), -0.018, 0.004, "anodise", 0.0), refine=0)
    for z in (-0.0185, 0.0035):
        p.put(plate(ring(32, 0.0350), z, z + 0.0015, "alu_fin"), refine=0)


@piece(0.0005)
def bache_huile(p):
    """Bâche à huile du carter sec : cylindre debout, posé à l'origine."""
    p.lathe((0, 0, 0), [(0.0740, 0.0), (0.0760, 0.0020), (0.0760, 0.0120), (0.0725, 0.0140), (0.0725, 0.1800), (0.0760, 0.1820), (0.0760, 0.1920), (0.0725, 0.1940), (0.0725, 0.3500), (0.0600, 0.3720), (0.0340, 0.3780), (0.0340, 0.3900)], "alu_fin", axis="y", seg=44)
    p.lathe((0, 0.390, 0), [(0.0380, 0.0), (0.0400, 0.0010), (0.0400, 0.0130), (0.0360, 0.0160), (0.0, 0.0165)], "anodise", axis="y", seg=36)
    for y, a in ((0.030, 0.0), (0.100, 0.0), (0.330, 2.0)):
        d = Vector((math.cos(a), 0, math.sin(a)))
        p.lathe(Vector((0, y, 0)) + d * 0.071, [(0.0150, 0.0), (0.0150, 0.009), (0.0115, 0.0095), (0.0115, 0.020)], "anodise", seg=6, rot=turn_to(d))
    p.sweep([(-0.0755, 0.060, 0.0), (-0.0840, 0.075, 0.0), (-0.0840, 0.305, 0.0), (-0.0725, 0.325, 0.0)], 0.0060, "tresse", sides=10, n=5)
    for y in (0.07, 0.30):
        p.lathe((0, y, 0), [(0.0728, 0.0), (0.0745, 0.0005), (0.0745, 0.0195), (0.0728, 0.020)], "acier_noir", axis="y", seg=44, caps=False)


# --- refroidissement ----------------------------------------------------------------------------------------------------------------------
def fan(p, x, y, z, r, blades=9, mat="plastique"):
    """Ventilateur électrique : buse, moteur et bras, tourné vers -z (vers le moteur). Les pales sont une pièce à part."""
    p.lathe((x, y, z), [(r + 0.012, 0.0), (r + 0.014, -0.002), (r + 0.010, -0.034), (r + 0.006, -0.036), (r + 0.003, -0.034), (r + 0.004, -0.002)], mat, seg=48, caps=False)
    for k in range(4):
        a = 0.6 + TAU * k / 4
        p.sweep([(x + 0.034 * math.cos(a), y + 0.034 * math.sin(a), z - 0.036), (x + (r + 0.006) * math.cos(a), y + (r + 0.006) * math.sin(a), z - 0.031)], 0.0055, mat, sides=6, n=1, flat=0.6)
    p.lathe((x, y, z), [(0.0400, -0.030), (0.0400, -0.034), (0.0360, -0.060), (0.0330, -0.064), (0.0, -0.066)], "acier_noir", seg=28)


def core(p, w, h, d, mat="ailettes_alu"):
    p.grid([[(x, y, d / 2) for x in np.linspace(-w / 2, w / 2, 7)] for y in np.linspace(-h / 2, h / 2, 5)], mat, flip=False)
    p.grid([[(x, y, -d / 2) for x in np.linspace(-w / 2, w / 2, 7)] for y in np.linspace(-h / 2, h / 2, 5)], mat, flip=True)
    for y in (-h / 2, h / 2):
        p.put(block((-w / 2, y - 0.003, -d / 2 - 0.0015), (w / 2, y + 0.003, d / 2 + 0.0015), "alu_fin"), refine=0.05)


RAD = (0.560, 0.380)                      # faisceau ; raccords : haut (+x, +0.150, -z), bas (-x, -0.150, -z)


@piece(0.0008)
def radiateur(p):
    """Radiateur d'origine : boîtes à eau en plastique, un ventilateur. Centre à l'origine, face à l'avant."""
    w, h = RAD
    core(p, w, h, 0.032, "ailettes")
    for s in (-1, 1):
        x = s * (w / 2 + 0.022)
        mo = Moule((x - 0.030, -h / 2 - 0.012, -0.034), (x + 0.030, h / 2 + 0.014, 0.030), 0.0028)
        mo.add(box((x, 0, 0), (0.044, h + 0.012, 0.048), 0.012), 0)
        for y in np.linspace(-h / 2 + 0.02, h / 2 - 0.02, 10):
            mo.add(box((x + s * 0.002, y, 0), (0.046, 0.0045, 0.0525), 0.002), 0.004)
        p.put(mo.solid("plastique", 0.0004))
        p.put(block((s * w / 2 - 0.004, -h / 2 - 0.004, -0.027), (s * w / 2 + 0.004, h / 2 + 0.004, 0.027), "alu_fin"), refine=0.06)
        y = 0.150 * s
        p.lathe((x, y, -0.020), [(0.0200, 0.0), (0.0190, -0.010), (0.0180, -0.034), (0.0195, -0.037), (0.0180, -0.042)], "plastique", seg=24)
    p.lathe((w / 2 + 0.022, h / 2 + 0.004, 0), [(0.0170, 0.0), (0.0170, 0.010), (0.0255, 0.011), (0.0265, 0.013), (0.0265, 0.018), (0.0235, 0.021), (0.0100, 0.0225)], "zinc", axis="y", seg=28)
    shroud = carve(plate(rounded(0.40, 0.36, 0.02), -0.026, -0.018, "plastique"), [drill((0, 0, -0.04), (0, 0, 0.0), 0.152, "plastique", seg=48)])
    p.put(shroud, refine=0.08)
    fan(p, 0, 0, -0.022, 0.146)


@piece(0.0008)
def radiateur_alu(p):
    """Radiateur en aluminium soudé, plus épais, ventilateur plat."""
    w, h = RAD
    core(p, w, h, 0.052)
    for s in (-1, 1):
        x = s * (w / 2 + 0.024)
        p.put(plate(rounded(0.048, 0.062, 0.006), -h / 2 - 0.006, h / 2 + 0.006, "alu_fin", 0.0015, axis="y").translate((x, 0, 0)), refine=0.05)
        for y in (-h / 2 - 0.006, h / 2 + 0.006):      # cordons de soudure
            p.sweep([(x - 0.022, y, -0.029), (x + 0.022, y, -0.029), (x + 0.022, y, 0.029), (x - 0.022, y, 0.029), (x - 0.022, y, -0.029)], 0.0022, "usine", sides=6, n=1)
        y = 0.150 * s
        p.lathe((x, y, -0.028), [(0.0195, 0.0), (0.0195, -0.036), (0.0208, -0.0375), (0.0195, -0.0400)], "alu_fin", seg=26)
    p.lathe((w / 2 + 0.024, h / 2 + 0.006, 0), [(0.0180, 0.0), (0.0180, 0.010), (0.0265, 0.011), (0.0275, 0.013), (0.0275, 0.0185), (0.0245, 0.0215), (0.0100, 0.0230)], "anodise", axis="y", seg=30)
    shroud = carve(plate(rounded(0.52, 0.372, 0.012), -0.034, -0.028, "alu_fin"), [drill((x, 0, -0.05), (x, 0, 0.0), 0.121, "alu_fin", seg=44) for x in (-0.128, 0.128)])
    p.put(shroud, refine=0.08)
    for x in (-0.128, 0.128):
        fan(p, x, 0, -0.032, 0.116)


@piece(0.0008)
def radiateur_course(p):
    """Radiateur de course : trois passes, très épais, refroidisseur d'huile devant."""
    w, h = RAD
    core(p, w, h, 0.078)
    for s in (-1, 1):
        x = s * (w / 2 + 0.030)
        p.put(plate(rounded(0.060, 0.090, 0.010), -h / 2 - 0.008, h / 2 + 0.008, "anodise", 0.0015, axis="y").translate((x, 0, 0)), refine=0.05)
        y = 0.150 * s
        p.lathe((x, y, -0.042), [(0.0215, 0.0), (0.0215, -0.032), (0.0230, -0.0335), (0.0215, -0.0360)], "alu_fin", seg=26)
    p.lathe((w / 2 + 0.030, h / 2 + 0.008, 0), [(0.0200, 0.0), (0.0200, 0.010), (0.0280, 0.011), (0.0290, 0.013), (0.0290, 0.0185), (0.0260, 0.0215), (0.0100, 0.0230)], "peinture_vive", axis="y", seg=30)
    shroud = carve(plate(rounded(0.54, 0.376, 0.012), -0.048, -0.040, "carbone"), [drill((x, 0, -0.06), (x, 0, 0.0), 0.128, "carbone", seg=44) for x in (-0.135, 0.135)])
    p.put(shroud, refine=0.08)
    for x in (-0.135, 0.135):
        fan(p, x, 0, -0.045, 0.122)
    # refroidisseur d'huile, 19 rangs, devant en bas
    p.grid([[(x, y, 0.105) for x in np.linspace(-0.150, 0.150, 5)] for y in np.linspace(-0.165, -0.045, 3)], "ailettes", flip=False)
    p.grid([[(x, y, 0.060) for x in np.linspace(-0.150, 0.150, 5)] for y in np.linspace(-0.165, -0.045, 3)], "ailettes", flip=True)
    p.put(join([block((-0.176, -0.172, 0.056), (-0.148, -0.038, 0.109), "acier_noir"), block((0.148, -0.172, 0.056), (0.176, -0.038, 0.109), "acier_noir"), block((-0.150, -0.047, 0.058), (0.150, -0.041, 0.107), "acier_noir"), block((-0.150, -0.169, 0.058), (0.150, -0.163, 0.107), "acier_noir")]), refine=0.06)
    for x in (-0.162, 0.162):
        p.lathe((x, -0.038, 0.0825), [(0.0130, 0.0), (0.0130, 0.010), (0.0098, 0.0105), (0.0098, 0.020)], "anodise", axis="y", seg=6)


@piece(0.0004)
def helice(p):
    """Pales du ventilateur, rayon de 0,1 m (le jeu les met à l'échelle) : tournent autour de z."""
    p.lathe((0, 0, -0.026), [(0.026, 0.0), (0.028, 0.001), (0.028, 0.018), (0.024, 0.021), (0.0, 0.022)], "plastique", seg=26)
    for i in range(9):
        a0 = TAU * i / 9
        rows, back = [], []
        for t in np.linspace(0, 1, 5):
            r = 0.027 + 0.072 * t
            c = 0.026 + 0.012 * t
            tilt = 0.62 - 0.26 * t
            line = []
            for q in (-0.5, 0.0, 0.5):
                a = a0 + 0.35 * t * t + q * c * math.cos(tilt) / r
                line.append((r * math.cos(a), r * math.sin(a), -0.016 + q * c * math.sin(tilt)))
            rows.append(line)
            back.append([(x, y, z - 0.0016) for x, y, z in line])
        p.grid(rows, "plastique", flip=True)
        p.grid(back, "plastique", flip=False)


@piece(0.0005)
def pompe_eau(p):
    """Pompe à eau : corps contre le bloc, poulie à l'origine (axe z)."""
    mo = Moule((-0.064, -0.070, -0.066), (0.064, 0.056, -0.012), 0.0021)
    mo.add(rod((0, 0, -0.062), (0, 0, -0.034), 0.046, edge=0.004), 0)
    mo.add(rod((0, 0, -0.040), (0, 0, -0.014), 0.0215, edge=0.002), 0.008)
    mo.add(path([(-0.010, -0.018, -0.046), (-0.030, -0.040, -0.046), (-0.052, -0.052, -0.040)], [0.017, 0.018, 0.0185]), 0.008)
    for a in np.arange(5) * TAU / 5 + 0.3:
        mo.add(rod((0.047 * math.cos(a), 0.047 * math.sin(a), -0.062), (0.047 * math.cos(a), 0.047 * math.sin(a), -0.044), 0.0085, edge=0.0015), 0.005)
    p.put(carve(mo.solid("alu", 0.0004), [block((-1, -1, -1), (1, 1, -0.0615), "alu_fin")]))
    for a in np.arange(5) * TAU / 5 + 0.3:
        p.bolt((0.047 * math.cos(a), 0.047 * math.sin(a), -0.044), (0, 0, 1), 0.0050, 0.0055, "zinc_jaune")
    p.lathe((0, 0, -0.016), [(0.0080, 0.0), (0.0080, 0.018)], "usine", seg=16)


@piece(0.0005)
def thermostat(p):
    """Boîtier de thermostat : bride à l'origine, sortie vers +z."""
    mo = Moule((-0.044, -0.030, -0.001), (0.044, 0.044, 0.074), 0.0020)
    mo.add(prism(hull([(-0.031, 0, 0.0095), (0.031, 0, 0.0095), (0, 0, 0.027)]), 0.0, 0.0095, 0.002), 0)
    mo.add(path(*fo.bend([(0, 0, 0.004), (0, 0.002, 0.026), (0, 0.010, 0.046), (0, 0.012, 0.072)], [0.0240, 0.0215, 0.0185, 0.0180])), 0.006)
    p.put(carve(mo.solid("alu", 0.0003), [block((-1, -1, -1), (1, 1, 0), "alu_fin"), block((-1, -1, 0.070), (1, 1, 1), "alu_fin"), drill((0, 0.0118, 0.040), (0, 0.0122, 0.08), 0.0150, "ombre", seg=22)]))
    for x in (-0.031, 0.031):
        p.bolt((x, 0, 0.0095), (0, 0, 1), 0.0055, 0.0055, "zinc_jaune")
    p.lathe((0.012, 0.012, 0.030), [(0.0075, 0.0), (0.0075, 0.012), (0.0055, 0.0125), (0.0055, 0.024)], "laiton", seg=6, rot=turn_to((1, 0.6, 0)))


# --- échangeurs ---------------------------------------------------------------------------------------------------------------------------
def cooler(p, w, h, d, tank, out, mat="alu", neck=0.030):
    core(p, w, h, d)
    for y in np.linspace(-h / 2, h / 2, max(3, int(h / 0.024) + 1)):
        p.put(block((-w / 2, y - 0.0022, -d / 2 - 0.001), (w / 2, y + 0.0022, d / 2 + 0.001), "alu_fin"), refine=0)
    for s in (-1, 1):
        x = s * (w / 2 + tank / 2)
        mo = Moule((min(x - s * tank * 0.6, x + s * tank * 1.0) - 0.02, -h / 2 - 0.012, -d / 2 - 0.022), (max(x - s * tank * 0.6, x + s * tank * 1.0) + 0.02, h / 2 + 0.012, d / 2 + 0.040), 0.0028)
        mo.add(both(box((x, 0, 0), (tank, h + 0.008, d + 0.008), 0.010), prism([(s * (w / 2 - 0.002), -h / 2 - 0.01), (s * (w / 2 - 0.002), h / 2 + 0.01), (s * (w / 2 + 0.4 * tank), h / 2 + 0.01), (s * (w / 2 + tank), 0.15 * h), (s * (w / 2 + tank), -h / 2 - 0.01)], -1, 1, 0.008)), 0)
        mo.add(path([(x, out[1], 0), (x + s * tank * out[0], out[1] + out[2] * 0.02, out[3] * 0.02)], neck + 0.002), 0.012)
        p.put(mo.solid(mat, 0.0005))


@piece(0.0008)
def echangeur(p):
    """Petit échangeur d'origine : centre à l'origine ; entrées aux deux bouts (±0.165, 0.040, 0)."""
    cooler(p, 0.230, 0.150, 0.056, 0.046, (0.62, 0.030, 0, 0), neck=0.0250)


@piece(0.0008)
def echangeur_frontal(p):
    """Grand échangeur frontal : entrées à (±0.345, 0.060, 0)."""
    cooler(p, 0.540, 0.200, 0.070, 0.066, (0.62, 0.050, 0, 0), neck=0.0300)


@piece(0.0008)
def echangeur_eau(p):
    """Échangeur à eau : boîte compacte, entrées à (±0.150, 0, 0), eau sur le dessus."""
    mo = Moule((-0.170, -0.075, -0.075), (0.170, 0.076, 0.075), 0.0030)
    mo.add(box((0, 0, 0), (0.210, 0.130, 0.128), 0.010), 0)
    for s in (-1, 1):
        mo.add(rod((s * 0.09, 0, 0), (s * 0.165, 0, 0), 0.058, 0.031, edge=0.002), 0.012)
    for x in (-0.07, -0.023, 0.023, 0.07):
        mo.add(box((x, 0, 0), (0.0075, 0.138, 0.136), 0.003), 0.003)
    p.put(mo.solid("alu", 0.0005))
    for x in (-0.055, 0.055):
        p.lathe((x, 0.062, 0), [(0.0160, 0.0), (0.0160, 0.010), (0.0125, 0.0105), (0.0125, 0.026)], "anodise", axis="y", seg=6)


# --- électronique ------------------------------------------------------------------------------------------------------------------------------
def _ecu(p, mat, w, h, d, cooled):
    p.slab(rounded(d, w, 0.004), 0.0, h, mat, lambda a, b, q: (b, q, a), bevel=0.0015)
    if cooled:
        for x in np.linspace(-w / 2 + 0.014, w / 2 - 0.014, 9):
            p.put(block((x - 0.0018, h - 0.001, -d / 2 + 0.012), (x + 0.0018, h + 0.0065, d / 2 - 0.012), mat), refine=0)
    p.put(block((-w * 0.36, 0.006, d / 2 - 0.002), (w * 0.36, h - 0.006, d / 2 + 0.014), "plastique"), refine=0)
    p.put(block((-w * 0.33, 0.009, d / 2 + 0.012), (w * 0.05, h - 0.009, d / 2 + 0.032), "plastique_gris"), refine=0)
    p.put(block((w * 0.08, 0.009, d / 2 + 0.012), (w * 0.33, h - 0.009, d / 2 + 0.032), "plastique_gris"), refine=0)
    for x in (-w / 2 + 0.008, w / 2 - 0.008):
        for z in (-d / 2 + 0.008, d / 2 - 0.008):
            p.bolt((x, h, z), (0, 1, 0), 0.0032, 0.0022, "zinc", washer=False)


@piece(0.0004)
def calculateur(p):
    """Calculateur d'origine : boîtier en tôle ; faisceau vers +z."""
    _ecu(p, "zinc", 0.170, 0.036, 0.130, False)


@piece(0.0004)
def calculateur_puce(p):
    """Le même, capot percé sur une puce reprogrammée."""
    _ecu(p, "zinc", 0.170, 0.036, 0.130, False)
    p.put(block((-0.045, 0.0355, -0.030), (0.030, 0.0375, 0.022), "plastique_vert"), refine=0)
    p.put(join([block((-0.034, 0.0372, -0.020), (-0.002, 0.0425, -0.004), "plastique"), block((0.006, 0.0372, -0.018), (0.022, 0.0405, 0.010), "plastique")]), refine=0)
    for i in range(7):
        x = -0.0315 + i * 0.0045
        p.put(join([block((x - 0.0008, 0.0372, -0.0225), (x + 0.0008, 0.0400, -0.0195), "lettres"), block((x - 0.0008, 0.0372, -0.0045), (x + 0.0008, 0.0400, -0.0015), "lettres")]), refine=0)


@piece(0.0004)
def calculateur_libre(p):
    """Calculateur programmable : aluminium anodisé, ailettes."""
    _ecu(p, "anodise", 0.150, 0.034, 0.120, True)


# --- volants, embrayage, démarreur ------------------------------------------------------------------------------------------------------------------
def _volant(p, r, thick, mat, holes, relief):
    """Volant moteur : face d'appui à l'origine, vers l'arrière (-z) ; couronne dentée."""
    k = r / 0.140
    if relief:                             # allégé : matière retirée derrière et sur le bord
        prof = [(0.050 * k, 0.0), (0.054 * k, -0.0075), (0.112 * k, -0.0075), (0.118 * k, -0.001), (r - 0.0045, -0.001), (r - 0.0045, -0.0125), (0.124 * k, -0.0135), (0.122 * k, -thick), (0.072 * k, -thick), (0.069 * k, -thick + 0.003), (0.046, -thick + 0.003), (0.044, -thick), (0.0, -thick)]
    else:
        prof = [(r - 0.0060, 0.0), (r - 0.0045, -0.001), (r - 0.0045, -0.0125), (r - 0.0065, -0.0135), (r - 0.0065, -thick + 0.001), (r - 0.0075, -thick), (0.074 * k, -thick), (0.071 * k, -thick + 0.004), (0.046, -thick + 0.004), (0.044, -thick), (0.0, -thick)]
    s = turned(prof[::-1], mat, seg=96)
    crown = turned([(0.0, -0.012), (r, -0.012), (r, -0.001), (0.0, -0.001)], "usine", seg=96) ^ plate(teeth(118, r - 0.0042, r, 0.5), -0.0119, -0.0011, "usine")
    crown = crown - drill((0, 0, -0.1), (0, 0, 0.1), r - 0.0062, "usine", seg=96)
    face = drill((0, 0, -thick - 0.01), (0, 0, -thick + 0.0007), 0.121 * k, "poli", seg=96) - drill((0, 0, -0.2), (0, 0, 0.2), 0.0745 * k, "poli", seg=96)
    cut = [face, drill((0, 0, -0.1), (0, 0, 0.1), 0.0145, "usine", seg=30)] + [drill((x, y, -0.1), (x, y, 0.1), 0.0060, "usine", seg=10) for x, y in around(8, 0.033, 0.2)]
    for x, y in holes:
        cut.append(drill((x, y, -0.1), (x, y, 0.1), 0.0105 if relief else 0.0075, mat, seg=18))
    p.put(join([carve(s, cut), crown]), refine=0.022)
    for x, y in around(8, 0.033, 0.2):
        p.bolt((x, y, -thick), (0, 0, -1), 0.0088, 0.0065, "zinc_jaune", washer=False)


@piece(0.0005)
def volant(p):
    _volant(p, 0.1400, 0.026, "fonte", around(3, 0.108, 0.5), False)


@piece(0.0005)
def volant_allege(p):
    _volant(p, 0.1400, 0.019, "acier", around(12, 0.094, 0.1), True)


@piece(0.0005)
def volant_course(p):
    _volant(p, 0.1280, 0.013, "anodise", around(12, 0.080, 0.1), True)


@piece(0.0005)
def embrayage(p):
    """Mécanisme d'embrayage à diaphragme : contre le volant, à l'origine, vers -z."""
    p.lathe((0, 0, 0), [(0.1220, 0.0), (0.1240, -0.0010), (0.1240, -0.0045), (0.1050, -0.0060), (0.0985, -0.0300), (0.0930, -0.0345), (0.0760, -0.0355), (0.0750, -0.0330)], "fonte_peinte", seg=60, caps=False)
    n = 18
    for i in range(n):
        a0, a1 = TAU * (i + 0.06) / n, TAU * (i + 0.94) / n
        rows = [[(r * math.cos(a), r * math.sin(a), z) for a in (a0 + (a1 - a0) * k, (a0 + a1) / 2, a1 - (a1 - a0) * k)] for r, z, k in ((0.084, -0.0315, 0.0), (0.060, -0.0350, 0.04), (0.034, -0.0420, 0.10), (0.0235, -0.0450, 0.12))]
        p.grid(rows, "acier", flip=True)
    p.lathe((0, 0, -0.020), [(0.0900, 0.0), (0.0240, -0.0010)], "ombre", seg=30)
    p.lathe((0, 0, -0.022), [(0.0215, 0.0), (0.0215, -0.0080), (0.0130, -0.0082), (0.0130, 0.0)], "usine", seg=26)
    for x, y in around(9, 0.1140, 0.1):
        p.bolt((x, y, -0.0045), (0, 0, -1), 0.0055, 0.0060, "zinc_jaune", washer=False)


@piece(0.0006)
def demarreur(p):
    """Démarreur : bride à l'origine, moteur vers +z, solénoïde au-dessus (y)."""
    p.lathe((0, 0, 0), [(0.0340, 0.0), (0.0360, 0.002), (0.0360, 0.030), (0.0330, 0.040), (0.0370, 0.042), (0.0370, 0.150), (0.0340, 0.156), (0.0200, 0.160)], "acier_noir", seg=36)
    p.lathe((0, 0.058, 0.026), [(0.0180, 0.0), (0.0240, 0.002), (0.0240, 0.062), (0.0200, 0.068), (0.0, 0.069)], "zinc", seg=28)
    mo = Moule((-0.052, -0.052, -0.004), (0.052, 0.092, 0.036), 0.0022)
    mo.add(prism(hull([(0, 0, 0.038), (0, 0.058, 0.026), (0.040, -0.030, 0.010), (-0.040, 0.030, 0.010)]), 0.0, 0.0110, 0.002), 0)
    mo.add(prism(hull([(0, 0, 0.037), (0, 0.058, 0.0245)]), 0.0, 0.032, 0.004), 0.004)
    p.put(mo.solid("alu", 0.0004))
    p.lathe((0, 0, -0.024), [(0.0105, 0.0), (0.0105, 0.024)], "usine", seg=16)
    p.put(plate(teeth(9, 0.0100, 0.0145), -0.022, -0.008, "usine"), refine=0)
    for x in (-0.010, 0.010):
        p.lathe((x, 0.058, 0.094), [(0.0050, 0.0), (0.0050, 0.012)], "cuivre", seg=6)


# --- poulies, alternateur -------------------------------------------------------------------------------------------------------------------------------
def grooves(r, z0, z1, n=6, depth=0.0024):
    """Profil d'une gorge à n rainures."""
    out = [(r + 0.0028, z0), (r + 0.0028, z0 + 0.0014)]
    w = (z1 - z0 - 0.0028) / n
    for i in range(n):
        a = z0 + 0.0014 + i * w
        out += [(r, a + 0.0002), (r - depth, a + w * 0.5), (r, a + w - 0.0002)]
    return out + [(r + 0.0028, z1 - 0.0014), (r + 0.0028, z1)]


@piece(0.00018)
def damper(p):
    """Poulie de vilebrequin d'origine, rayon utile de 0,070 m : axe z, au milieu de la gorge ; bague de caoutchouc."""
    r = 0.070
    p.lathe((0, 0, 0), grooves(r, -0.0135, 0.0135), "poulie", seg=56, caps=False)
    p.lathe((0, 0, 0), [(r + 0.0028, 0.0135), (0.0560, 0.0135), (0.0555, 0.0105)], "poulie", seg=56, caps=False)
    p.lathe((0, 0, 0), [(0.0555, 0.0110), (0.0520, 0.0115), (0.0515, 0.0105)], "durite", seg=56, caps=False)
    p.lathe((0, 0, 0), [(0.0515, 0.0112), (0.0460, 0.0112), (0.0420, 0.0040), (0.0270, 0.0040), (0.0250, 0.0120), (0.0170, 0.0125), (0.0165, 0.0)], "poulie", seg=56, caps=False)
    p.lathe((0, 0, 0), [(r + 0.0028, -0.0135), (0.0300, -0.0135), (0.0165, -0.0150)], "poulie", seg=56, caps=False)
    for x, y in around(4, 0.0345, 0.4):
        p.bolt((x, y, 0.0040), (0, 0, 1), 0.0052, 0.0050, "zinc")
    p.bolt((0, 0, 0.0060), (0, 0, 1), 0.0125, 0.0120, "zinc_jaune")
    p.put(block((-0.0008, r - 0.004, 0.0125), (0.0008, r + 0.0030, 0.0140), "lettres"), refine=0)


@piece(0.00018)
def damper_leger(p):
    """La même en aluminium anodisé, évidée."""
    r = 0.070
    p.lathe((0, 0, 0), grooves(r, -0.0135, 0.0135), "alu_fin", seg=56, caps=False)
    web = carve(plate(ring(72, r - 0.0020), -0.0030, 0.0050, "anodise", 0.0008), [drill((x, y, -0.02), (x, y, 0.02), 0.0095, "anodise", seg=22) for x, y in around(6, 0.0450, 0.3)] + [drill((0, 0, -0.02), (0, 0, 0.02), 0.0140, "anodise", seg=24)])
    p.put(web, refine=0)
    p.lathe((0, 0, 0), [(r + 0.0028, 0.0135), (r - 0.0035, 0.0135), (r - 0.0035, 0.0040)], "anodise", seg=56, caps=False)
    p.lathe((0, 0, 0), [(0.0280, 0.0050), (0.0280, 0.0125), (0.0140, 0.0125)], "anodise", seg=36, caps=False)
    p.lathe((0, 0, 0), [(r + 0.0028, -0.0135), (0.0300, -0.0135), (0.0140, -0.0150)], "alu_fin", seg=56, caps=False)
    p.bolt((0, 0, 0.0100), (0, 0, 1), 0.0125, 0.0120, "zinc")
    for i in range(12):                   # repères gravés
        a = TAU * i / 12
        p.put(block((r - 0.0030, -0.0005, 0.0130), (r + 0.0026, 0.0005, 0.0140), "lettres").rotate((0, 0, math.degrees(a))), refine=0)


@piece(0.00018)
def poulie(p):
    """Poulie d'accessoire, rayon utile de 0,050 m : axe z, au milieu de la gorge."""
    r = 0.050
    p.lathe((0, 0, 0), grooves(r, -0.0135, 0.0135), "poulie", seg=48, caps=False)
    p.lathe((0, 0, 0), [(r + 0.0028, 0.0135), (r - 0.0050, 0.0130), (r - 0.0080, 0.0020), (0.0200, 0.0020), (0.0190, 0.0060), (0.0, 0.0060)], "poulie", seg=48, caps=False)
    p.lathe((0, 0, 0), [(r + 0.0028, -0.0135), (r - 0.0060, -0.0130), (r - 0.0080, 0.0), (0.0, 0.0)], "poulie", seg=48, caps=False)
    for x, y in around(4, 0.0120, 0.4):
        p.bolt((x, y, 0.0060), (0, 0, 1), 0.0040, 0.0045, "zinc_jaune", washer=False)


@piece(0.0006)
def alternateur(p):
    """Alternateur : poulie à l'origine (rayon 0,029 m, axe z), corps vers -z."""
    p.lathe((0, 0, 0), grooves(0.029, -0.0135, 0.0135), "poulie", seg=36, caps=False)
    p.lathe((0, 0, 0), [(0.0318, 0.0135), (0.0200, 0.0135), (0.0195, 0.0060), (0.0, 0.0060)], "poulie", seg=36, caps=False)
    p.lathe((0, 0, 0), [(0.0318, -0.0135), (0.0120, -0.0140)], "poulie", seg=36, caps=False)
    p.bolt((0, 0, 0.0060), (0, 0, 1), 0.0110, 0.0110, "zinc")
    mo = Moule((-0.100, -0.105, -0.150), (0.100, 0.100, -0.012), 0.0024)
    mo.add(rod((0, 0, -0.140), (0, 0, -0.026), 0.0640, edge=0.010), 0)
    mo.add(rod((0, -0.082, -0.120), (0, -0.082, -0.040), 0.0130, edge=0.002), 0.012)
    mo.add(rod((0.030, 0.076, -0.052), (0.030, 0.076, -0.034), 0.0105, edge=0.002), 0.012)
    s = mo.solid("alu", 0.0004)
    cut = []
    for i in range(16):                   # ouïes de ventilation
        a = TAU * (i + 0.5) / 16
        c, d = math.cos(a), math.sin(a)
        for z0, z1 in ((-0.060, -0.040), (-0.126, -0.108)):
            cut.append(block((0.050, -0.0060, z0), (0.080, 0.0060, z1), "ombre").rotate((0, 0, math.degrees(a))))
        cut.append(block((0.024, -0.0045, -0.040), (0.056, 0.0045, -0.020), "ombre").rotate((0, 0, math.degrees(a))))
    cut.append(drill((0, -0.082, -0.2), (0, -0.082, 0.0), 0.0055, "alu_fin", seg=14))
    p.put(carve(s, cut))
    p.lathe((0, 0, -0.105), [(0.0655, 0.0), (0.0655, 0.0400)], "acier_noir", seg=48)
    for i in range(24):
        a = TAU * i / 24
        p.put(block((0.0500, -0.0030, -0.058), (0.0570, 0.0030, -0.042), "cuivre").rotate((0, 0, math.degrees(a))), refine=0)
    for a in (0.6, 2.7, 4.8):
        p.lathe((0.0690 * math.cos(a), 0.0690 * math.sin(a), -0.130), [(0.0048, 0.0), (0.0048, 0.095)], "zinc_jaune", seg=8)
    p.lathe((0.026, 0.030, -0.140), [(0.0070, 0.0), (0.0070, -0.010), (0.0045, -0.0105), (0.0045, -0.020)], "cuivre", seg=6)
    p.put(block((-0.040, 0.014, -0.156), (-0.014, 0.034, -0.138), "plastique"), refine=0)


# --- échappement --------------------------------------------------------------------------------------------------------------------------------------------
@piece(0.0006)
def silencieux(p):
    """Silencieux d'origine en tôle : ovale couché selon z, centre à l'origine, entrée à l'avant (0, 0, 0.230), sortie à l'arrière."""
    p.heat = 0.25
    n = 44
    rows = []
    for z, k in ((-0.205, 0.955), (-0.200, 1.0), (-0.196, 1.012), (-0.190, 1.0), (-0.06, 1.0), (0.06, 1.0), (0.190, 1.0), (0.196, 1.012), (0.200, 1.0), (0.205, 0.955)):
        rows.append([(0.120 * k * math.copysign(abs(math.cos(TAU * i / n)) ** 0.8, math.cos(TAU * i / n)), 0.070 * k * math.copysign(abs(math.sin(TAU * i / n)) ** 0.8, math.sin(TAU * i / n)), z) for i in range(n + 1)])
    p.grid(rows, "echappement", flip=True)
    for z, w in ((-0.205, -1), (0.205, 1)):
        rim = [(0.1145 * math.copysign(abs(math.cos(TAU * i / n)) ** 0.8, math.cos(TAU * i / n)), 0.0668 * math.copysign(abs(math.sin(TAU * i / n)) ** 0.8, math.sin(TAU * i / n)), z) for i in range(n + 1)]
        dish = [(x * 0.90, y * 0.88, z - w * 0.008) for x, y, z in rim]
        p.grid([rim, dish, [(0.0, 0.0, z - w * 0.008)] * (n + 1)], "echappement", flip=w > 0)
    p.sweep([(0.0, 0.0, 0.190), (0.0, 0.0, 0.232)], 0.0290, "echappement", sides=22, n=1)
    p.sweep([(0.040, 0.0, -0.190), (0.040, 0.0, -0.250), (0.040, -0.012, -0.300)], 0.0265, "echappement", sides=22, n=4)
    for s in (-1, 1):
        p.sweep([(s * 0.06, 0.066, 0.05), (s * 0.06, 0.092, 0.05), (s * 0.10, 0.092, 0.05)], 0.0050, "acier_noir", sides=8, n=2)


@piece(0.0005)
def silencieux_sport(p):
    """Silencieux droit en inox : mêmes raccords."""
    p.heat = 0.35
    p.lathe((0, 0, 0), [(0.0420, -0.196), (0.0720, -0.180), (0.0745, -0.178), (0.0745, -0.166), (0.0725, -0.164), (0.0725, 0.164), (0.0745, 0.166), (0.0745, 0.178), (0.0720, 0.180), (0.0420, 0.196)], "poli", seg=52)
    p.sweep([(0, 0, 0.185), (0, 0, 0.232)], 0.0385, "inox", sides=30, n=1)
    p.lathe((0, 0, 0), [(0.0385, -0.190), (0.0385, -0.262), (0.0500, -0.300), (0.0520, -0.302), (0.0500, -0.300), (0.0440, -0.262), (0.0360, -0.200)], "inox", seg=40, caps=False)
    p.lathe((0, 0, 0), [(0.0360, -0.215), (0.0, -0.216)], "ombre", seg=30)
    p.put(carve(plate(rounded(0.060, 0.030, 0.004), -0.0010, 0.0010, "anodise"), []).rotate((90, 0, 0)).rotate((0, 0, 90)).translate((0.0735, 0, 0)), refine=0)


@piece(0.0004)
def embout_libre(p):
    """Bout de ligne sans silencieux : tube coupé en biais ; entrée à l'avant (0, 0, 0.230)."""
    p.heat = 0.45
    p.lathe((0, 0, 0), [(0.0385, 0.232), (0.0385, 0.060), (0.0372, 0.0590), (0.0360, 0.0600), (0.0360, 0.150)], "inox", seg=36, caps=False)
    p.lathe((0, 0, 0), [(0.0362, 0.120), (0.0, 0.121)], "ombre", seg=24)


# --- le banc -------------------------------------------------------------------------------------------------------------------------------------------------------
FLOOR = -0.720                            # sol, compté depuis l'axe du vilebrequin


@piece(0.0008)
def banc(p):
    """Châssis du banc d'essai : longerons, montants réglables, roulettes. L'axe du vilebrequin est à l'origine."""
    y0, y1 = FLOOR + 0.105, -0.335
    def tube(a, b, w, h, mat="peinture_vive"):
        a, b = np.array(a, float), np.array(b, float)
        lo, hi = np.minimum(a, b) - np.array([w, h, w]) / 2, np.maximum(a, b) + np.array([w, h, w]) / 2
        i = int(np.argmax(np.abs(b - a)))
        lo[i], hi[i] = min(a[i], b[i]), max(a[i], b[i])
        size = hi - lo
        c = (lo + hi) / 2
        k = [j for j in range(3) if j != i]
        pts = rounded(size[k[0]], size[k[1]], 0.006)
        ax = "xyz"[i]
        if ax == "z":
            s = plate(pts, lo[2], hi[2], mat, 0.0).translate((c[0], c[1], 0))
        elif ax == "x":                   # (z, y) étiré selon x
            s = plate([(b_, a_) for a_, b_ in pts], lo[0], hi[0], mat, 0.0, axis="x").translate((0, c[1], c[2]))
        else:                             # (x, z) étiré selon y
            s = plate(pts, lo[1], hi[1], mat, 0.0, axis="y").translate((c[0], 0, c[2]))
        p.put(s, refine=0.10)
    for s in (-1, 1):
        tube((s * 0.300, y0, -0.95), (s * 0.300, y0, 0.70), 0.060, 0.060)
        tube((s * 0.300, y1, -0.42), (s * 0.300, y1, 0.42), 0.050, 0.050)
        for z in (-0.40, 0.40):
            tube((s * 0.300, y0, z), (s * 0.300, y1, z), 0.050, 0.050)
        tube((s * 0.300, y0, 0.66), (s * 0.300, 0.02, 0.66), 0.040, 0.040)       # porte-radiateur
    for z in (-0.92, -0.40, 0.40, 0.67):
        tube((-0.300, y0, z), (0.300, y0, z), 0.060, 0.060)
    tube((-0.300, -0.050, 0.66), (0.300, -0.050, 0.66), 0.036, 0.036)
    # goussets
    for s in (-1, 1):
        for z, w in ((-0.40, 1), (0.40, -1)):
            p.put(plate([(z + w * 0.024, y0 + 0.029), (z + w * 0.110, y0 + 0.029), (z + w * 0.024, y0 + 0.115)], s * 0.300 - 0.003, s * 0.300 + 0.003, "peinture_vive", axis="x"), refine=0)
    # roulettes à frein
    for x in (-0.300, 0.300):
        for z in (-0.90, 0.64):
            p.put(block((x - 0.045, y0 - 0.036, z - 0.045), (x + 0.045, y0 - 0.030, z + 0.045), "zinc"), refine=0)
            p.lathe((x - 0.016, FLOOR + 0.037, z - 0.012), [(0.0140, 0.0), (0.0370, 0.001), (0.0370, 0.031), (0.0140, 0.032)], "durite", axis="x", seg=28)
            for w in (-1, 1):
                p.put(plate([(z - 0.020, y0 - 0.034), (z + 0.026, y0 - 0.034), (z + 0.002, FLOOR + 0.022), (z - 0.026, FLOOR + 0.022)], x + w * 0.0225 - 0.0015, x + w * 0.0225 + 0.0015, "zinc", axis="x"), refine=0)
    # bac à huile sous le moteur
    p.put(carve(block((-0.255, y0 + 0.034, -0.34), (0.255, y0 + 0.062, 0.34), "acier_noir"), [block((-0.249, y0 + 0.037, -0.334), (0.249, y0 + 0.1, 0.334), "acier_noir")]), refine=0.08)


@piece(0.0006)
def montant(p):
    """Montant réglable, du longeron (origine) vers le haut (y), 0,1 m à l'échelle 1 ; le silentbloc est à part."""
    p.lathe((0, 0, 0), [(0.0240, 0.0), (0.0240, 0.1000)], "peinture_vive", axis="y", seg=26)
    p.lathe((0, 0.046, 0), [(0.0300, 0.0), (0.0300, 0.012), (0.0240, 0.0125)], "zinc_jaune", axis="y", seg=6)


@piece(0.0006)
def silentbloc(p):
    """Silentbloc entre montant et patte du bloc : origine au milieu ; la patte part vers +x."""
    p.lathe((0, -0.030, 0), [(0.0340, 0.0), (0.0340, 0.005), (0.0290, 0.007), (0.0310, 0.018), (0.0290, 0.029), (0.0340, 0.031), (0.0340, 0.036)], "durite", axis="y", seg=30)
    for y in (-0.031, 0.0035):
        p.lathe((0, y, 0), [(0.0345, 0.0), (0.0350, 0.0005), (0.0350, 0.0040), (0.0345, 0.0045)], "zinc", axis="y", seg=30)
    p.bolt((0, 0.008, 0), (0, 1, 0), 0.0100, 0.0100, "zinc_jaune")


@piece(0.0006)
def patte(p):
    """Patte de support : du silentbloc (origine) au bloc-moteur, 0,1 m vers +x à l'échelle 1."""
    mo = Moule((-0.036, -0.030, -0.048), (0.106, 0.050, 0.048), 0.0024)
    mo.add(box((0.0, 0.011, 0.0), (0.060, 0.007, 0.060), 0.003), 0)
    mo.add(box((0.050, 0.011, 0.0), (0.100, 0.008, 0.050), 0.003), 0.003)
    for z in (-0.024, 0.024):
        mo.add(prism([(-0.004, 0.010), (0.100, -0.020), (0.100, 0.040), (0.070, 0.036), (0.0, 0.014)], z - 0.0035, z + 0.0035, 0.002), 0.006)
    mo.add(box((0.0985, 0.012, 0.0), (0.0075, 0.066, 0.082), 0.003), 0.005)
    p.put(mo.solid("fonte_peinte", 0.0004))
    for y in (-0.012, 0.036):
        for z in (-0.034, 0.034):
            p.bolt((0.0945, y, z), (-1, 0, 0), 0.0075, 0.0070, "zinc_jaune")


@piece(0.0008)
def plaque(p):
    """Plaque du banc, boulonnée à la cloche du moteur : face à l'origine, vers -z ; arbre de liaison jusqu'au frein."""
    out = hull([(0, 0.02, 0.205), (-0.24, -0.300, 0.030), (0.24, -0.300, 0.030)])
    p.put(carve(plate(out, -0.016, 0.0, "acier_noir", 0.0015), [drill((0, 0, -0.1), (0, 0, 0.1), 0.150, "acier_noir", seg=56)]), refine=0.06)
    for a in np.linspace(-0.5, math.pi + 0.5, 9):
        p.bolt((0.185 * math.cos(a), 0.02 + 0.185 * math.sin(a), -0.016), (0, 0, -1), 0.0095, 0.0085, "zinc_jaune")
    for s in (-1, 1):
        p.put(plate([(-0.016, -0.290), (-0.150, -0.330), (-0.016, -0.160)], s * 0.235 - 0.004, s * 0.235 + 0.004, "acier_noir", axis="x"), refine=0)
        p.put(block((s * 0.300 - 0.045, -0.345, -0.150), (s * 0.300 + 0.045, -0.330, 0.0), "acier_noir"), refine=0)
        p.put(block((min(s * 0.235, s * 0.300) - 0.004, -0.334, -0.150), (max(s * 0.235, s * 0.300) + 0.004, -0.326, 0.0), "acier_noir"), refine=0)


@piece(0.0008)
def frein(p):
    """Frein hydraulique du banc : l'arbre arrive à l'origine (axe z), le corps est derrière ; bras et capteur de force à droite."""
    mo = Moule((-0.250, -0.300, -0.330), (0.250, 0.260, -0.070), 0.0042)
    mo.add(rod((0, 0, -0.300), (0, 0, -0.100), 0.195, edge=0.014), 0)
    mo.add(rod((0, 0, -0.320), (0, 0, -0.078), 0.090, edge=0.008), 0.012)
    for z in (-0.255, -0.200, -0.145):
        mo.add(both(rod((0, 0, z - 0.006), (0, 0, z + 0.006), 0.212, edge=0.003), box((0, 0, z), (1, 1, 0.012), 0.003)), 0.008)
    mo.add(rod((0, 0.17, -0.200), (0, 0.250, -0.200), 0.030, edge=0.003), 0.012)
    mo.add(rod((0.07, -0.17, -0.200), (0.07, -0.285, -0.200), 0.034, edge=0.003), 0.012)
    p.put(mo.solid("peinture_vive", 0.0006))
    for x, y in around(10, 0.165, 0.1):
        p.bolt((x, y, -0.100), (0, 0, 1), 0.0090, 0.0085, "zinc_jaune")
    # bras de force et son capteur
    p.put(plate([(0.180, -0.020), (0.390, -0.012), (0.390, 0.012), (0.180, 0.030)], -0.212, -0.188, "acier_noir", 0.001), refine=0.05)
    p.put(block((0.358, -0.110, -0.222), (0.398, -0.020, -0.178), "alu_fin"), refine=0)
    p.put(drill((0.378, -0.065, -0.3), (0.378, -0.065, -0.1), 0.0115, "alu_fin", seg=20) ^ block((0.35, -0.2, -0.2225), (0.40, 0, -0.1775), "ombre"), refine=0)
    p.lathe((0.378, -0.360, -0.200), [(0.0110, 0.0), (0.0110, 0.250)], "zinc", axis="y", seg=16)
    # paliers et pieds
    for z in (-0.316, -0.084):
        p.put(carve(plate(hull([(0, 0, 0.110), (-0.17, -0.42, 0.030), (0.17, -0.42, 0.030)]), z - 0.009, z + 0.009, "acier_noir", 0.001), [drill((0, 0, -1), (0, 0, 1), 0.0600, "acier_noir", seg=36), plate(hull([(0, -0.24, 0.045), (-0.075, -0.355, 0.026), (0.075, -0.355, 0.026)]), -1, 1, "acier_noir")]), refine=0.06)
    p.put(block((-0.330, -0.470, -0.350), (0.330, -0.440, -0.050), "acier_noir"), refine=0.08)
    # arrivée et retour d'eau
    p.lathe((0, 0.250, -0.200), [(0.0370, 0.0), (0.0370, 0.014), (0.0300, 0.0145), (0.0300, 0.050)], "zinc", axis="y", seg=26)
    p.lathe((0, 0, -0.0790), [(0.0560, 0.0), (0.0560, 0.012), (0.0300, 0.0125), (0.0300, 0.030)], "usine", seg=36)


@piece(0.0004)
def arbre_frein(p):
    """Arbre de transmission du volant au frein : tourne ; 0,1 m vers -z à l'échelle 1, avec ses deux croisillons."""
    p.lathe((0, 0, 0), [(0.0300, 0.0), (0.0300, -0.1000)], "fonte_peinte", seg=26)


@piece(0.0004)
def bride_arbre(p):
    """Bride et croisillon aux bouts de l'arbre : face à l'origine, vers -z."""
    p.put(carve(plate(ring(48, 0.0560), -0.0110, 0.0, "usine", 0.0010), []), refine=0)
    for x, y in around(6, 0.0440, 0.2):
        p.bolt((x, y, -0.0110), (0, 0, -1), 0.0070, 0.0070, "zinc_jaune")
    for s in (-1, 1):
        p.put(block((-0.0160, s * 0.0300 - 0.0060, -0.0480), (0.0160, s * 0.0300 + 0.0060, -0.0100), "fonte_peinte"), refine=0)
        p.put(block((s * 0.0300 - 0.0060, -0.0160, -0.0700), (s * 0.0300 + 0.0060, 0.0160, -0.0320), "fonte_peinte"), refine=0)
    p.lathe((0, -0.0380, -0.0400), [(0.0100, 0.0), (0.0100, 0.0760)], "usine", axis="y", seg=16)
    p.lathe((-0.0380, 0, -0.0400), [(0.0100, 0.0), (0.0100, 0.0760)], "usine", axis="x", seg=16)


@piece(0.0006)
def pupitre(p):
    """Tablette sous le radiateur : porte le calculateur et les pompes. Origine au milieu du plateau, à gauche du banc."""
    p.put(block((-0.120, -0.006, -0.300), (0.120, 0.0, 0.300), "acier_noir"), refine=0.08)
    for z in (-0.290, 0.290):
        p.put(block((-0.120, 0.0, z - 0.002), (0.120, 0.014, z + 0.002), "acier_noir"), refine=0)
    for x in (-0.119, 0.119):
        p.put(block((x - 0.001, 0.0, -0.290), (x + 0.001, 0.014, 0.290), "acier_noir"), refine=0)


@piece(0.0006)
def bidon(p):
    """Réservoir d'essence du banc : aluminium, posé à l'origine."""
    p.put(plate(rounded(0.200, 0.300, 0.020), 0.0, 0.220, "alu_fin", 0.004, axis="y"), refine=0.06)
    for y in (0.055, 0.165):
        p.put(plate(rounded(0.204, 0.304, 0.022), y - 0.004, y + 0.004, "alu_fin", 0.0015, axis="y"), refine=0.06)
    p.lathe((0.040, 0.220, 0.080), [(0.0340, 0.0), (0.0340, 0.010), (0.0420, 0.0110), (0.0430, 0.0130), (0.0430, 0.0260), (0.0400, 0.0290), (0.0, 0.0295)], "anodise", axis="y", seg=34)
    for x in (-0.050, -0.010):
        p.lathe((x, 0.220, -0.090), [(0.0110, 0.0), (0.0110, 0.009), (0.0080, 0.0095), (0.0080, 0.020)], "anodise", axis="y", seg=6)


class Lot:
    """Ce qu'attend moteurs_pieces.write()."""
    code = "communs"

    def __init__(self):
        self.pieces, self.info = {}, {}


def merge(folder, lots, code):
    """Réunit plusieurs lots en un seul fichier brut."""
    meshes, blob, at = {}, [], 0
    for lot in lots:
        raw = open(os.path.join(folder, lot + ".bin"), "rb").read()
        for name, m in json.load(open(os.path.join(folder, lot + ".json")))["mailles"].items():
            for where in m["ou"].values():
                where[0] += at
            meshes[name] = m
        blob.append(raw)
        at += len(raw)
        for end in (".bin", ".json"):
            os.remove(os.path.join(folder, lot + end))
    open(os.path.join(folder, code + ".bin"), "wb").write(b"".join(blob))
    json.dump({"mailles": {k: meshes[k] for k in PARTS if k in meshes}}, open(os.path.join(folder, code + ".json"), "w"), ensure_ascii=False)
    print("%s : %d pièces, %d sommets" % (code, len(meshes), sum(m["sommets"] for m in meshes.values())))


def main():
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    if "--only" not in sys.argv:          # tout : quatre lots à la fois, puis on les réunit
        names = list(PARTS)
        runs = [subprocess.Popen([sys.executable, os.path.abspath(__file__), folder, "--only", ",".join(names[k::4]), "--code", "lot%d" % k], stdout=subprocess.DEVNULL) for k in range(4)]
        if any([r.wait() for r in runs]):
            sys.exit("un lot a échoué")
        merge(folder, ["lot%d" % k for k in range(4)], "communs")
        return
    lot = Lot()
    if "--code" in sys.argv:
        lot.code = sys.argv[sys.argv.index("--code") + 1]
    for name in sys.argv[sys.argv.index("--only") + 1].split(","):
        lot.pieces[name] = PARTS[name]()
    if lot.code in ("communs", "lot0"):
        detail.write_palette(os.path.join(folder, "palette.json"))
    v, f = mp.write(lot, folder)
    print("%s : %d sommets, %d triangles, %s" % (lot.code, v, f, {k: q["sommets"] for k, q in lot.info["mailles"].items()}))


if __name__ == "__main__":
    main()
