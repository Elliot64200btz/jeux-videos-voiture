"""Suite des objets des petits boulots : déménagement, chantier, bois, marché, poubelles, jardin, vitrines, pizzas, dépannage.
Usage : python3 objets_boulots2.py <sortie.glb>      (mêmes conventions que objets_boulots.py, dont il reprend l'outillage)
"""
import math
import random
import sys

import bpy
from mathutils import Matrix, Vector, noise

import objets_boulots as base
from objets_boulots import MATS, TAU, Thing, arc, ball, rot

MATS.update({
    "tissu": ((0.16, 0.24, 0.27), 0.95, 0.0), "tissu_clair": ((0.42, 0.40, 0.34), 0.95, 0.0), "sac_noir": ((0.013, 0.014, 0.016), 0.28, 0.0),
    "beton": ((0.36, 0.355, 0.34), 0.95, 0.0), "ciment": ((0.40, 0.36, 0.28), 0.9, 0.0), "ecorce": ((0.12, 0.075, 0.045), 0.98, 0.0),
    "terre": ((0.07, 0.042, 0.024), 1.0, 0.0), "feuille": ((0.035, 0.13, 0.025), 0.75, 0.0), "zinc": ((0.42, 0.44, 0.45), 0.42, 0.9),
    "tomate": ((0.55, 0.030, 0.012), 0.30, 0.0), "salade": ((0.16, 0.36, 0.045), 0.7, 0.0), "orange": ((0.80, 0.24, 0.015), 0.5, 0.0),
    "toile": ((0.55, 0.53, 0.47), 0.9, 0.0), "petale": ((0.62, 0.035, 0.09), 0.7, 0.0), "petale_clair": ((0.80, 0.42, 0.52), 0.7, 0.0),
})
Z = Matrix.Translation
wheel_turn = Matrix.Rotation(math.radians(90), 4, "Y")


def wheel(t, at, r, w, hub="gris"):
    place = Z(at) @ wheel_turn
    t.lathe("caoutchouc", [(r * 0.62, w / 2), (r * 0.93, w / 2), (r, w * 0.3), (r, -w * 0.3), (r * 0.93, -w / 2), (r * 0.62, -w / 2)], 20, place, closed=True)
    t.lathe(hub, [(0, w * 0.42), (r * 0.62, w * 0.34), (r * 0.62, -w * 0.34), (0, -w * 0.42)], 16, place)


def tondeuse():
    """Tondeuse à moteur : le guidon est derrière (-Y), la coupe devant."""
    t = Thing("tondeuse")
    t.box("rouge", (0, 0, 0.17), (0.50, 0.58, 0.13), 0.045, seg=3)
    t.box("rouge", (0, 0, 0.245), (0.36, 0.40, 0.05), 0.02, seg=2)
    t.lathe("noir", [(0, 0.17), (0.10, 0.165), (0.125, 0.14), (0.13, 0.0), (0, 0.0)], 20, Z((0, 0.02, 0.265)))
    t.lathe("gris", [(0.05, 0.02), (0.07, 0.018), (0.07, 0), (0.05, 0)], 16, Z((0, 0.02, 0.43)), closed=True)
    t.box("fonte", (0, 0.16, 0.32), (0.13, 0.10, 0.10), 0.008)
    for k in range(5):
        t.box("alu_brut", (0, 0.16, 0.285 + k * 0.018), (0.155, 0.125, 0.005))
    t.box("gris", (0.14, 0.05, 0.32), (0.07, 0.12, 0.08), 0.02, seg=2)
    for x in (-0.27, 0.27):
        wheel(t, (x, 0.22, 0.09), 0.09, 0.045)
        wheel(t, (x, -0.24, 0.105), 0.105, 0.05)
        t.tube("acier", [(x * 0.80, -0.22, 0.22), (x * 0.78, -0.55, 0.62), (x * 0.76, -0.80, 0.93)], 0.011, 8)
    t.tube("acier", [(-0.205, -0.80, 0.93), (-0.19, -0.83, 0.97), (0.19, -0.83, 0.97), (0.205, -0.80, 0.93)], 0.012, 8)
    t.rod("noir", (-0.17, -0.83, 0.97), (0.17, -0.83, 0.97), 0.017, 10)
    t.box("toile", (0, -0.45, 0.30), (0.38, 0.42, 0.26), 0.06, rot("X", 12), 3)
    t.box("noir", (0, -0.26, 0.42), (0.40, 0.05, 0.03), 0.01)
    t.done()


def canape():
    t = Thing("canape")
    t.box("tissu", (0, 0.02, 0.22), (1.50, 0.72, 0.20), 0.05, seg=3)
    t.box("tissu", (0, -0.30, 0.52), (1.50, 0.20, 0.56), 0.08, rot("X", -8), 4)
    for x in (-0.68, 0.68):
        t.box("tissu", (x, 0.02, 0.40), (0.18, 0.74, 0.40), 0.07, seg=4)
    for x in (-0.295, 0.295):
        t.box("tissu_clair", (x, 0.09, 0.385), (0.575, 0.56, 0.15), 0.055, seg=4)
    for x in (-0.66, 0.66):
        for y in (-0.28, 0.30):
            t.rod("bois", (x, y, 0.13), (x, y, 0.0), 0.028, 10, 0.018)
    t.shake(0.006, 0.17)
    t.done(60)


def fauteuil():
    t = Thing("chaise")
    for x in (-0.19, 0.19):
        t.rod("bois_clair", (x, 0.19, 0), (x, 0.18, 0.44), 0.016, 8, 0.02)
        t.tube("bois_clair", [(x, -0.22, 0), (x, -0.19, 0.44), (x * 0.95, -0.27, 0.92)], 0.018, 8)
        t.rod("bois_clair", (x, 0.18, 0.20), (x, -0.20, 0.20), 0.010, 6)
    t.box("osier", (0, 0, 0.455), (0.44, 0.42, 0.03), 0.012, seg=2)
    for z in (0.62, 0.74, 0.86):
        t.box("bois_clair", (0, -0.21 - (z - 0.44) * 0.16, z), (0.36, 0.014, 0.06), 0.005)
    t.done()


def televiseur():
    t = Thing("televiseur")
    t.box("noir", (0, 0, 0.24), (0.62, 0.36, 0.46), 0.03, seg=2)
    t.box("bois", (0, 0.165, 0.24), (0.64, 0.05, 0.48), 0.012)
    t.box("ecran", (-0.055, 0.186, 0.25), (0.45, 0.022, 0.36), 0.05, seg=3)
    for z in (0.36, 0.27):
        t.lathe("chrome", [(0, 0.022), (0.026, 0.02), (0.028, 0)], 14, Z((0.245, 0.190, z)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    for k in range(6):
        t.box("noir", (0.245, 0.191, 0.19 - k * 0.018), (0.07, 0.004, 0.006))
    for s in (-1, 1):
        t.tube("chrome", [(s * 0.02, -0.02, 0.47), (s * 0.20, -0.04, 0.80)], 0.0032, 5)
    t.done()


def plante():
    t = Thing("plante")
    t.lathe("cuivre", [(0, 0.0), (0.105, 0.0), (0.142, 0.22), (0.150, 0.225), (0.150, 0.25), (0.132, 0.25), (0.126, 0.21), (0, 0.21)], 24)
    t.lathe("terre", [(0, 0.225), (0.128, 0.215)], 20)
    r = random.Random(8)
    for i in range(22):
        a, tall, out = TAU * i / 22 * 2.4, r.uniform(0.35, 0.72), r.uniform(0.14, 0.30)
        c, s = math.cos(a), math.sin(a)

        def leaf(u, v, c=c, s=s, tall=tall, out=out):
            w = 0.060 * math.sin(math.pi * min(1.0, 0.12 + u * 0.88)) * (v - 0.5) * 2
            d = out * u * u + 0.02
            h = 0.22 + tall * (u - 0.32 * u * u * u) - abs(v - 0.5) * 0.03
            return (c * d - s * w, s * d + c * w, h)
        t.sheet("feuille", 1, 1, 7, 2, leaf, 0.0015)
    t.done(70)


def buches():
    t = Thing("buches")
    r = random.Random(5)
    for i, (x, z) in enumerate([(-0.15, 0.075), (0.0, 0.07), (0.15, 0.08), (-0.075, 0.20), (0.085, 0.205)]):
        q = r.uniform(0.062, 0.078)
        y = r.uniform(-0.015, 0.015)
        turn = Matrix.Rotation(math.radians(90), 4, "X") @ Matrix.Rotation(r.uniform(0, 6), 4, "Z")
        t.lathe("ecorce", [(q, -0.225), (q * 1.03, 0.0), (q, 0.225)], 11, Z((x, y, z)) @ turn)
        for e in (-0.225, 0.225):
            t.lathe("bois_clair", [(0, e), (q, e)], 11, Z((x, y, z)) @ turn)
    t.shake(0.008, 0.06)
    t.done(50)


def parpaing():
    t = Thing("parpaing")
    for x in (-0.235, 0.0, 0.235):
        t.box("beton", (x, 0, 0.10), (0.030, 0.20, 0.20), 0.003)
    for y in (-0.084, 0.084):
        t.box("beton", (0, y, 0.10), (0.50, 0.032, 0.20), 0.004)
    t.box("beton", (0, 0, 0.012), (0.49, 0.19, 0.02))
    t.shake(0.0016, 0.02)
    t.done()


def sac(name, m, w, d, h, band=None):
    t = Thing(name)
    t.box(m, (0, 0, h / 2), (w, d, h), h * 0.40, seg=4)
    if band:
        t.box(band, (0, 0, h * 0.5), (w * 0.42, d * 1.004, h * 1.012), h * 0.40, seg=4)
    t.shake(0.012, 0.11, 3.0)
    t.done(60)


def sac_poubelle():
    t = Thing("sac_poubelle")
    prof = [(0, 0.0), (0.13, 0.005), (0.205, 0.06), (0.225, 0.17), (0.195, 0.30), (0.11, 0.41), (0.035, 0.455), (0.030, 0.475), (0.075, 0.535), (0.055, 0.56), (0, 0.50)]
    t.lathe("sac_noir", prof, 26)
    t.shake(0.026, 0.055, 1.0)
    t.lathe("jaune", [(0.036, 0.455), (0.044, 0.465), (0.036, 0.475)], 12)
    t.done(75)


def poubelle():
    """Bac roulant de 120 litres : la poignée et les roues sont derrière (-Y)."""
    t = Thing("poubelle")
    t.sheet("vert", 1, 1, 1, 1, lambda u, v: (0.17 * (u * 2 - 1), 0.19 * (v * 2 - 1), 0.07))
    for a, b in (((-1, 1), (1, 1)), ((1, 1), (1, -1)), ((1, -1), (-1, -1)), ((-1, -1), (-1, 1))):
        def side(u, v, a=a, b=b):
            x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
            return (x * (0.17 + 0.065 * v), y * (0.19 + 0.065 * v), 0.07 + 0.80 * v)
        t.sheet("vert", 1, 1, 1, 3, side)
    t.box("vert", (0, 0, 0.862), (0.50, 0.54, 0.030), 0.010)
    t.box("vert", (0, 0.015, 0.905), (0.50, 0.55, 0.055), 0.025, rot("X", -2), 3)
    t.tube("vert", [(-0.20, -0.26, 0.875), (-0.20, -0.32, 0.900), (0.20, -0.32, 0.900), (0.20, -0.26, 0.875)], 0.014, 8)
    for x in (-0.215, 0.215):
        wheel(t, (x, -0.21, 0.10), 0.10, 0.045, "noir")
    t.rod("acier", (-0.21, -0.21, 0.10), (0.21, -0.21, 0.10), 0.010, 8)
    t.box("jaune", (0, 0.258, 0.62), (0.20, 0.004, 0.14), 0.002)
    t.done()


def arrosoir():
    t = Thing("arrosoir")
    t.lathe("zinc", [(0, 0.0), (0.105, 0.0), (0.108, 0.012), (0.104, 0.24), (0.108, 0.25), (0.100, 0.25), (0.098, 0.02), (0, 0.02)], 26)
    t.lathe("eau", [(0, 0.20), (0.099, 0.20)], 22)
    t.tube("zinc", [(0, 0.09, 0.06), (0, 0.20, 0.17), (0, 0.33, 0.30)], 0.02, 10, radii=[0.026, 0.017, 0.014])
    t.lathe("laiton", [(0.014, 0.0), (0.045, 0.05), (0.043, 0.056), (0, 0.062)], 18, Z((0, 0.325, 0.295)) @ Matrix.Rotation(math.radians(-48), 4, "X"))
    t.tube("zinc", [(0, 0.075, 0.245), (0, 0.05, 0.35), (0, -0.03, 0.385), (0, -0.14, 0.30), (0, -0.155, 0.17), (0, -0.103, 0.08)], 0.009, 8)
    t.done()


def fleurs():
    """Jardinière posée au sol : les fleurs redressent la tête une fois arrosées (fleurs_seches, puis fleurs)."""
    for name, fresh in (("fleurs", True), ("fleurs_seches", False)):
        t = Thing(name)
        t.box("bois", (0, 0, 0.11), (0.80, 0.28, 0.22), 0.012)
        t.box("terre", (0, 0, 0.212), (0.74, 0.22, 0.02))
        r = random.Random(12)
        for i in range(17):
            x, y = r.uniform(-0.33, 0.33), r.uniform(-0.08, 0.08)
            tall = r.uniform(0.15, 0.25) * (1.0 if fresh else 0.62)
            bend = r.uniform(-0.02, 0.02) if fresh else r.choice((-1, 1)) * r.uniform(0.07, 0.11)
            top = (x + bend, y + r.uniform(-0.02, 0.02), 0.22 + tall)
            t.tube("feuille" if fresh else "osier", [(x, y, 0.21), (x + bend * 0.25, y, 0.22 + tall * 0.8), top], 0.0035, 5)
            ball(t, ("petale" if i % 2 else "petale_clair") if fresh else "ecorce", top, r.uniform(0.026, 0.036) * (1.0 if fresh else 0.7), 7, 0.7)
            for k in range(2):
                a = r.uniform(0, TAU)
                t.sheet("feuille" if fresh else "osier", 1, 1, 3, 1, lambda u, v, a=a, x=x, y=y: (x + math.cos(a) * u * 0.08 - math.sin(a) * (v - 0.5) * 0.03,
                        y + math.sin(a) * u * 0.05 + math.cos(a) * (v - 0.5) * 0.03, 0.225 + (0.09 * u if fresh else 0.02 * u)))
        t.done(70)


def dechets():
    r = random.Random(3)
    t = Thing("gobelet")
    turn = Z((0, 0, 0.040)) @ Matrix.Rotation(math.radians(86), 4, "X")
    t.lathe("blanc", [(0, 0), (0.028, 0), (0.040, 0.115), (0.043, 0.115), (0.043, 0.12), (0.038, 0.12), (0.027, 0.006)], 16, turn)
    t.lathe("rouge", [(0.0335, 0.045), (0.0365, 0.075)], 16, turn)
    t.done()
    t = Thing("papier_gras")
    t.sheet("kraft", 1, 1, 9, 9, lambda u, v: ((u - 0.5) * 0.24, (v - 0.5) * 0.22, 0.03 + 0.055 * noise.noise(Vector((u * 4, v * 4, 1.0)))), 0.0015)
    t.done(25)
    t = Thing("bouteille")
    turn = Z((0, 0, 0.036)) @ Matrix.Rotation(math.radians(90), 4, "X")
    t.lathe("vert", [(0, 0), (0.034, 0.0), (0.036, 0.01), (0.036, 0.17), (0.016, 0.23), (0.014, 0.28), (0.017, 0.285), (0.017, 0.295), (0.011, 0.295)], 16, turn)
    t.lathe("papier", [(0.0365, 0.05), (0.0365, 0.13)], 16, turn)
    t.done()
    t = Thing("canette")
    turn = Z((0, 0, 0.030)) @ Matrix.Rotation(math.radians(90), 4, "X") @ Matrix.Rotation(0.4, 4, "Y")
    t.lathe("alu", [(0, 0.004), (0.024, 0), (0.032, 0.010), (0.032, 0.012)], 14, turn)
    t.lathe("bleu", [(0.032, 0.012), (0.026, 0.055), (0.032, 0.104)], 14, turn)
    t.lathe("alu", [(0.032, 0.104), (0.026, 0.118), (0, 0.114)], 14, turn)
    t.done()


def raclette():
    t = Thing("raclette")
    t.rod("jaune", (0, -0.16, 0), (0, 0.02, 0), 0.013, 10)
    t.box("acier", (0, 0.03, 0), (0.30, 0.022, 0.016), 0.004)
    t.box("caoutchouc", (0, 0.047, 0), (0.31, 0.020, 0.004))
    t.done()


def affiche():
    """Affiche de la fête : fond, bandeau et silhouettes en papier découpé."""
    t = Thing("affiche")
    t.box("papier", (0, 0.003, 0.30), (0.42, 0.003, 0.60))
    t.box("rouge", (0, 0.0052, 0.50), (0.38, 0.002, 0.13))
    t.box("jaune", (0, 0.0052, 0.10), (0.38, 0.002, 0.10))
    for k in range(3):
        t.box("blanc", (0, 0.0068, 0.535 - k * 0.034), (0.30 - k * 0.05, 0.001, 0.016))
    t.box("bleu", (0, 0.0052, 0.27), (0.27, 0.002, 0.065), 0.0)
    t.box("bleu", (-0.01, 0.0052, 0.32), (0.15, 0.002, 0.05))
    for x in (-0.085, 0.085):
        t.lathe("noir", [(0, 0.002), (0.034, 0.002), (0.034, 0)], 16, Z((x, 0.0052, 0.235)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    for k in range(2):
        t.box("noir", (0, 0.0068, 0.118 - k * 0.032), (0.28 - k * 0.07, 0.001, 0.014))
    t.done()
    t = Thing("rouleau_affiches")
    for k, (x, z) in enumerate([(-0.05, 0.045), (0.05, 0.045), (0.0, 0.125)]):
        t.lathe("papier", [(0.030, -0.21), (0.044, -0.21), (0.044, 0.21), (0.030, 0.21)], 14, Z((x, 0, z)) @ wheel_turn, closed=True)
    t.done()


def pizza():
    t = Thing("boite_pizza")
    for k in range(3):
        t.box("carton" if k < 2 else "papier", (0.004 * (k - 1), 0.003 * k, 0.022 + k * 0.045), (0.36, 0.36, 0.042), 0.003, rot("Z", 2.0 * (k - 1)))
    t.lathe("rouge", [(0, 0.001), (0.11, 0.001), (0.11, 0)], 24, Z((0.004, 0.006, 0.133)))
    t.box("papier", (0.004, 0.006, 0.1345), (0.13, 0.026, 0.001))
    t.done()


def legumes():
    for name, m, q, n in (("caisse_tomates", "tomate", 0.036, 34), ("caisse_salades", "salade", 0.085, 9), ("caisse_oranges", "orange", 0.040, 28)):
        t = Thing(name)
        w, d, h = 0.50, 0.34, 0.17
        t.box("bois_clair", (0, 0, 0.008), (w, d, 0.012))
        for z in (0.045, 0.115):
            for y in (-d / 2, d / 2):
                t.box("bois_clair", (0, y, z), (w, 0.008, 0.055), 0.001)
            for x in (-w / 2, w / 2):
                t.box("bois_clair", (x, 0, z), (0.008, d, 0.055), 0.001)
        for x in (-1, 1):
            for y in (-1, 1):
                t.box("bois", (x * (w / 2 - 0.014), y * (d / 2 - 0.014), h / 2 + 0.01), (0.024, 0.024, h + 0.02))
        r = random.Random(n)
        across = max(2, int((w - 0.05) / (q * 2)))
        for i in range(n):
            x = -w / 2 + 0.03 + q + (i % across) * (w - 0.06 - 2 * q) / max(1, across - 1)
            row = i // across
            rows = max(1, (n - 1) // across)
            y = -d / 2 + 0.03 + q + row * (d - 0.06 - 2 * q) / rows
            ball(t, m, (x, y, h - 0.02 + r.uniform(-0.008, 0.012)), q * r.uniform(0.92, 1.05), 9, 0.9 if m != "salade" else 0.7)
        if m == "salade":
            t.shake(0.016, 0.028)
        t.done(60)


def etal():
    """Étal du marché : plateau sur tréteaux et parasol carré rayé."""
    t = Thing("etal")
    t.box("bois_clair", (0, 0, 0.76), (2.40, 0.90, 0.03), 0.004)
    for x in (-0.95, 0.95):
        for y in (-0.36, 0.36):
            t.rod("bois", (x, y * 1.05, 0), (x, y * 0.55, 0.745), 0.02, 8)
        t.rod("bois", (x, -0.36, 0.30), (x, 0.36, 0.30), 0.014, 6)
    for x in (-1.22, 1.22):
        t.rod("acier", (x, -0.52, 0), (x, -0.52, 2.28), 0.020, 8)
        t.rod("acier", (x, 0.62, 0), (x, 0.62, 2.05), 0.020, 8)
    for k in range(10):
        a, b = -1.36 + k * 0.272, -1.36 + (k + 1) * 0.272
        m = "vert" if k % 2 else "toile"
        t.sheet(m, 1, 1, 1, 6, lambda u, v, a=a, b=b: (a + (b - a) * u, -0.62 + 1.38 * v, 2.33 - 0.30 * v - 0.05 * math.sin(math.pi * v)), 0.004)
        t.sheet(m, 1, 1, 1, 1, lambda u, v, a=a, b=b: (a + (b - a) * u, 0.762, 2.03 - 0.17 * v), 0.004)
    t.done(30)


def depannage():
    t = Thing("jerrican")
    t.box("vert", (0, 0, 0.20), (0.34, 0.165, 0.38), 0.03, seg=3)
    for s in (-1, 1):
        t.box("vert", (0, s * 0.084, 0.20), (0.27, 0.006, 0.030), 0.002, rot("Y", 48))
        t.box("vert", (0, s * 0.084, 0.20), (0.27, 0.006, 0.030), 0.002, rot("Y", -48))
    for y in (-0.045, 0, 0.045):
        t.tube("vert", [(-0.08, y, 0.385), (-0.07, y, 0.435), (0.05, y, 0.435), (0.06, y, 0.385)], 0.009, 6)
    t.rod("acier", (0.125, 0, 0.37), (0.150, 0, 0.43), 0.026, 12)
    t.done()
    t = Thing("cables_batterie")
    for m, y in (("rouge", 0.016), ("noir", -0.016)):
        loop = [(math.cos(TAU * i / 18) * (0.125 + 0.012 * (i // 18)), math.sin(TAU * i / 18) * (0.105 + 0.010 * (i // 18)), 0.016 + i * 0.0011 + (0.02 if m == "noir" else 0)) for i in range(55)]
        t.tube(m, loop, 0.0085, 6)
        t.box(m, (0.17, y * 2.2, 0.045), (0.115, 0.026, 0.040), 0.008, rot("Z", 10 if m == "rouge" else -10), 2)
        t.box("cuivre", (0.232, y * 2.2, 0.045), (0.03, 0.018, 0.020), 0.003)
    t.done()
    t = Thing("roue_secours")
    t.lathe("caoutchouc", [(0.17, 0.0), (0.255, 0.0), (0.282, 0.025), (0.286, 0.08), (0.282, 0.135), (0.255, 0.16), (0.17, 0.16)], 32, closed=True)
    t.lathe("acier", [(0, 0.075), (0.055, 0.075), (0.075, 0.105), (0.125, 0.11), (0.15, 0.06), (0.172, 0.145), (0.172, 0.02)], 28)
    for k in range(4):
        a = TAU * k / 4
        t.lathe("chrome", [(0, 0.022), (0.009, 0.020), (0.010, 0)], 8, Z((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.085)))
    t.done()
    t = Thing("triangle")
    pts = [(math.cos(math.radians(90 + 120 * k)) * 0.24, 0.0, 0.17 + math.sin(math.radians(90 + 120 * k)) * 0.24) for k in range(3)]
    t.tube("rouge", pts, 0.022, 6, loop=True)
    t.box("acier", (0, 0, 0.015), (0.36, 0.14, 0.010), 0.003)
    t.done()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tondeuse(); canape(); fauteuil(); televiseur(); plante(); buches(); parpaing()
    sac("sac_ciment", "ciment", 0.62, 0.38, 0.13, "bleu")
    sac_poubelle(); poubelle(); arrosoir(); fleurs(); dechets(); raclette(); affiche(); pizza(); legumes(); etal(); depannage()
    total = 0
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        n = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += n
        print("%-18s %6d triangles, %d matières" % (o.name, n, len(o.data.materials)))
    bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format="GLB", export_apply=True, export_yup=True, export_vertex_color="NONE")
    print(total, "triangles en tout")


if __name__ == "__main__":
    main()
