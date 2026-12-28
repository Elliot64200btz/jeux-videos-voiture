"""Fabrique les voitures du jeu : chaque panneau et chaque pièce mécanique est un objet séparé.

La peau vient de carrosserie.py (forme) et decoupe.py (panneaux), les cotes de modeles.py.
L'avant pointe vers +Y dans Blender (devient -Z dans Godot).

Usage : python3 make_cars.py <dossier_de_sortie> [--preview <dossier>] [--only nom] [--views avant,cote]
"""
import json
import math
import sys
import warnings

warnings.filterwarnings("ignore")

import bpy  # doit être importé avant bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import decoupe
import dessous
import modeles
from carrosserie import Body, Panels, step
from habitacle import build_boot, build_engine_bay, build_interior, build_underside
from jantes import build_caliper, build_tire, rim_radius
from pieces import Part, add_text, coarse


class Car:
    """Carrosserie découpée + mesures utiles aux autres pièces."""

    def __init__(self, name):
        self.name = name
        self.c = modeles.fit(name)
        self.k = self.c["cuts"]
        self.b = Body(self.c)
        self.shell = decoupe.carve(self.b)
        self.p = Panels(self.shell)
        self.parts = {}
        self.anchors = {}      # repères exportés : nom -> (pièce, position, rotation)
        self.info = {}
        self.sedan = bool(self.k.get("door2_rear"))
        self.hatch = self.k["lid_top"] is not None

    def part(self, name, origin=(0, 0, 0)):
        if name not in self.parts:
            self.parts[name] = Part(name, origin=origin)
        return self.parts[name]

    def belt(self, y):
        return float(self.b.belt(y))

    def half(self, y, z=0.60):
        return self.b.skin_x(y, z)

    def normal_at(self, p):
        return Vector(self.b.normal(np.array([p], float))[0])

    def flank_point(self, y, z, side, lift=0.0):
        x = self.b.skin_x(y, z)
        n = self.normal_at((x, y, z))
        q = Vector((x, y, z)) + n * lift
        return Vector((q.x * side, q.y, q.z)), Vector((n.x * side, n.y, n.z))

    def put(self, part, regions, side="both", depth=None, default=0.018, open_edge=0.045):
        """Ajoute des zones à une pièce, avec le bon traitement selon la matière."""
        depth = depth or {}
        family = set(regions)

        def lip(own):
            def of(around):
                others = [r for r, m in around if r not in family]
                if len(around) == 1:
                    return open_edge
                if not others:
                    return 0.0
                return depth.get(others[0], default)
            return of

        for region in regions:
            for mat in self.p.mats(region):
                faces = self.p.faces(region, mat)
                if mat == "moulding":
                    self.p.emit(part, faces, "black_plastic", side, lift=0.007, flange=0.009, round_edge=0.004)
                elif mat == "glass":
                    first = len(part.verts)
                    self.p.emit(part, faces, "glass", side, lift=-0.004)
                    for i in range(first, len(part.verts)):
                        part.tag[i] = self.window(region, part.verts[i][0] > 0) / 8.0
                elif region.endswith("_rim"):
                    self.p.emit(part, faces, mat, side,
                                flange=lambda a: 0.006 if any(m == "glass" for _, m in a) else 0.0)
                else:
                    self.p.emit(part, faces, mat, side, flange=lip(region))

    @staticmethod
    def window(region, right):
        """Numéro de vitre : 1 pare-brise, 2 lunette, 3-4 arrière droite et gauche, 5-6 avant droite et gauche."""
        return {"windshield": 1, "backlight": 2, "win_r": 3 if right else 4, "win_f": 5 if right else 6}[region]

    def gap_floor(self, part, names, side="both", deep=0.013):
        for name in names:
            faces = self.p.faces("gap:" + name)
            coarse(part, lambda q: self.p.emit(q, faces, "liner", side, lift=-deep), 0.45)


def oriented_box(part, center, normal, size, mat, bevel=0.0, up=(0, 0, 1)):
    """Boîte plaquée sur la peau : size = (le long de la voiture, vers le haut, épaisseur)."""
    n = Vector(normal).normalized()
    u = Vector(up).cross(n).normalized()
    v = n.cross(u)
    rot = Matrix((u, v, n)).transposed()
    part.box(tuple(center), size, mat, bevel=bevel, rot=rot)


def build_shell(car):
    """Caisse et panneaux démontables."""
    b, k, p = car.b, car.k, car.p
    fa, ra = b.axles
    body = car.part("body")
    door_y = decoupe.edge_line(k["door_front"])
    hinge_y = k["door_front"][0]

    regions = ["body", "cowl", "windshield_rim", "windshield"]
    if not car.sedan:
        regions += ["win_r_rim", "win_r"]
    if not car.hatch:
        regions += ["backlight_rim", "backlight"]
    deep = {"gap:door_f": 0.060, "gap:door_r": 0.060, "gap:hood": 0.030, "gap:trunk": 0.040,
            "gap:headlight": 0.030, "gap:taillight": 0.030, "win_r_rim": 0.0, "windshield_rim": 0.0,
            "grille_rim": 0.0}
    # le flanc gauche n'a pas de trappe à essence : la zone redevient de la tôle lisse
    car.put(body, regions, "both", deep)
    fuel = p.faces("fuel") + p.faces("gap:fuel")
    p.emit(body, fuel, "paint", "left")
    p.emit(body, p.faces("fuel"), "paint", "right", flange=0.010)
    car.gap_floor(body, ["fuel"], "right", 0.008)
    panels = ["hood", "cowl", "trunk", "door_f", "door_r", "fender", "bumper_f", "bumper_r", "headlight", "taillight"]
    car.gap_floor(body, panels)

    # Garnitures vues de l'intérieur : pavillon, montants, côtés arrière
    centers = np.array([p.v[f].mean(axis=0) for f in p.shell.faces])
    over = b.over(centers)
    ya, yb = car.c["backlight"]["base"][0] - 0.05, car.c["windshield"]["base"][0]
    cabin = [f for f, r, y, o in zip(p.shell.faces, p.shell.region, centers[:, 1], over)
             if r == "body" and o > 0.0 and ya < y < yb]
    coarse(body, lambda q: p.emit(q, cabin, "headliner", "both", lift=-0.030, flip=True), 0.30)
    if not car.sedan:
        y0, y1 = k["cabin_back"] - 0.12, k["door_rear"][0] + 0.05
        quarter = [f for f, r, c_, o in zip(p.shell.faces, p.shell.region, centers, over)
                   if r in ("body", "fuel", "gap:fuel") and o <= 0.0 and y0 < c_[1] < y1 and c_[2] > 0.30]
        coarse(body, lambda q: p.emit(q, quarter, "door_card", "both", lift=-0.055, flip=True), 0.25)

    # Calandre : fond en retrait, lames, emblème
    grille = p.faces("grille")
    if grille:
        back = lambda q, n: q - np.array([0.0, 0.040, 0.0])
        p.emit(body, grille, "liner", "both", push=back)
        for mat in p.mats("grille_rim"):
            p.emit(body, p.faces("grille_rim", mat), mat, "both", lift=0.002,
                   flange=lambda a: 0.040 if any(r == "grille" for r, _ in a) else 0.004)
        zs = [q[1] for q in k["grille"]]
        z0, z1 = min(zs) + 0.004, max(zs) - 0.004
        x1 = min(q[0] for q in k["grille"] if q[0] > 0) - 0.006
        if k.get("round"):
            x1 = min(x1, min(xc - r for xc, _, r in k["round"]) - 0.012)
        for i in range(k["slats"]):
            z = z0 + (z1 - z0) * (i + 0.5) / k["slats"]
            line = [(x, b.skin_y(abs(x), z) - 0.010, z) for x in np.linspace(-x1, x1, 21)]
            body.tube(line, 0.0052, k["slat_mat"], sides=6)
        zc = (z0 + z1) / 2
        at = Vector((0, b.skin_y(0, zc) + 0.002, zc))
        if k.get("double"):
            twin_grille(body, b, k["double"])
        else:
            emblem(body, at)
    else:
        zc = car.c["bump_f"]["z"] + 0.075
        emblem(body, Vector((0, b.skin_y(0, zc) + 0.004, zc)))

    # Capot
    yh = car.c["windshield"]["base"][0] + 0.055
    hood = car.part("hood", (0, yh, b.skin_z(0.0, yh)))
    car.put(hood, ["hood"], default=0.022)
    coarse(hood, lambda q: p.emit(q, p.faces("hood"), "paint", "both", lift=-0.020, flip=True), 0.20)

    # Coffre ou hayon, avec sa lunette pour le hayon
    if car.hatch:
        yt = car.c["backlight"]["top"][0] + 0.02
        trunk = car.part("trunk", (0, yt, b.skin_z(0.0, yt) - 0.02))
        car.put(trunk, ["trunk", "backlight_rim", "backlight"], depth={"backlight_rim": 0.0}, default=0.024)
    else:
        yt = car.c["backlight"]["base"][0] - 0.05
        trunk = car.part("trunk", (0, yt, b.skin_z(0.0, yt) - 0.02))
        car.put(trunk, ["trunk"], default=0.024)
    coarse(trunk, lambda q: p.emit(q, p.faces("trunk"), "paint", "both", lift=-0.022, flip=True), 0.20)

    # Boucliers, prise d'air, antibrouillards
    for name in ("bumper_f", "bumper_r"):
        bumper = car.part(name)
        rs = [name] + (["fog_rim", "fog", "blinker_rim", "blinker"] if name == "bumper_f" else [])
        car.put(bumper, rs, depth={"intake": 0.035}, default=0.020, open_edge=0.040)
        coarse(bumper, lambda q: p.emit(q, p.faces(name), "black_plastic", "both", lift=-0.012, flip=True), 0.12)
    intake = p.faces("intake")
    p.emit(car.part("bumper_f"), intake, "liner", "both", push=lambda q, n: q - np.array([0.0, 0.035, 0.0]))
    zs = [q[1] for q in k["intake"]]
    for i in range(2):
        z = min(zs) + (max(zs) - min(zs)) * (i + 1) / 3
        x1 = min(q[0] for q in k["intake"] if q[0] > 0) - 0.02
        line = [(x, b.skin_y(abs(x), z) - 0.016, z) for x in np.linspace(-x1, x1, 21)]
        car.part("bumper_f").tube(line, 0.0045, "black_plastic", sides=5)

    # Ailes et portes, des deux côtés
    for side, way, tag in (("right", 1, "r"), ("left", -1, "l")):
        fender = car.part("fender_" + tag)
        car.put(fender, ["fender"], side, default=0.022)
        coarse(fender, lambda q: p.emit(q, p.faces("fender"), "liner", side, lift=-0.010, flip=True), 0.15)
        build_door(car, "door_" + tag, "door_f", ["win_f_rim", "win_f"], "handle", side, way,
                   (way * (car.half(hinge_y, 0.6) - 0.03), hinge_y, 0.60), True)
        if car.sedan:
            y2 = k["door_rear"][0]
            build_door(car, "door_r" + tag, "door_r", ["win_r_rim", "win_r"], "handle2", side, way,
                       (way * (car.half(y2, 0.6) - 0.03), y2, 0.60), False)
        build_wheel_house(car, body, way)
        # répétiteur de clignotant
        y = (fa - b.arch_r + hinge_y) / 2
        at, n = car.flank_point(y, 0.655, way, 0.004)
        if not k.get("modern"):
            oriented_box(fender, at, n, (0.060, 0.024, 0.012), "indicator", bevel=0.005)


def emblem(part, at):
    part.cylinder(at, 0.032, 0.010, "dial", axis="y", segments=28)
    part.torus(at + Vector((0, 0.005, 0)), 0.030, 0.0042, "chrome", axis="y", seg=32, sub=6)
    part.box(at + Vector((0, 0.007, 0)), (0.007, 0.004, 0.038), "chrome", bevel=0.001)
    part.box(at + Vector((0, 0.007, 0)), (0.038, 0.004, 0.007), "chrome", bevel=0.001)


def twin_grille(part, b, spec):
    """Double calandre centrale cerclée de chrome : (demi-écart, largeur, bas, haut)."""
    gap, w, z0, z1 = spec
    for way in (1, -1):
        x0, x1 = way * gap, way * (gap + w)
        ring = []
        for x, z in ((x0, z0 + 0.012), (x0, z1 - 0.012), (x0 + way * 0.012, z1), (x1 - way * 0.012, z1), (x1, z1 - 0.012),
                     (x1, z0 + 0.012), (x1 - way * 0.012, z0), (x0 + way * 0.012, z0)):
            ring.append((x, b.skin_y(abs(x), z) + 0.010, z))
        part.tube(ring + ring[:1], 0.0075, "chrome", sides=8)
        for i in range(5):
            x = x0 + (x1 - x0) * (i + 0.5) / 5
            part.tube([(x, b.skin_y(abs(x), z) + 0.004, z) for z in np.linspace(z0 + 0.004, z1 - 0.004, 5)], 0.0040, "black_plastic", sides=5)


def build_scoop(car):
    """Prise d'air de capot (moteurs à échangeur au-dessus)."""
    b, hood = car.b, car.part("hood")
    x1, y0, y1, h = car.k["scoop"]
    nx, ny = 16, 12
    verts, faces = [], []
    for j in range(ny + 1):
        t = j / ny                       # 0 = bouche à l'avant, 1 = raccord à l'arrière
        y = y0 + (y1 - y0) * t
        for i in range(nx + 1):
            u = -1 + 2 * i / nx
            x = u * x1 * (1.0 - 0.10 * t)
            side = 1.0 - abs(u) ** 7
            back = 1.0 - t ** 2.6
            verts.append((x, y - (0.0 if t > 0 else 0.0), b.skin_z(abs(x), y) + 0.001 + h * side * back))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append([a, a + 1, a + nx + 2, a + nx + 1])
    hood.add(verts, faces, "paint", weld=True)
    hood.add([tuple(np.array(v) - (0, 0, 0.010)) for v in verts], [f[::-1] for f in faces], "liner", weld=True)
    lip = verts[:nx + 1]
    hood.tube(lip, 0.006, "paint", sides=6)
    base = [(x, y - 0.075, b.skin_z(abs(x), y - 0.075) + 0.004) for x, y, _ in lip]
    for p, q, r, s in zip(lip, lip[1:], base[1:], base):
        hood.quad([p, q, r, s], "liner", toward=(0, y0 + 3, 1.0))


def build_door(car, name, region, window, handle, side, way, origin, front):
    b, k, p = car.b, car.k, car.p
    door = car.part(name, origin)
    car.put(door, [region] + window, side, depth={handle: 0.016}, default=0.030)
    faces = p.faces(region) + p.faces(handle)

    def inner(q, n):
        low = 1.0 - step(b.over(q), -0.05, 0.015)
        return q - n * (0.026 + 0.045 * low)[:, None]
    coarse(door, lambda q: p.emit(q, faces, "door_card", side, push=inner, flip=True), 0.40)
    # poignée encastrée
    yh, dz = k[handle]
    zh = car.belt(yh) + dz
    cup = p.faces(handle)
    from decoupe import outline, rect
    shape = outline(rect(yh, zh, 0.165, 0.052), 0.020)

    def dish(q, n):
        d = np.clip(-shape(q[:, 1], q[:, 2]) / 0.018, 0.0, 1.0)
        return q - n * (0.016 * (1 - (1 - d) ** 2))[:, None]
    pull = "paint" if k.get("modern") else "black_plastic"
    p.emit(door, cup, "paint" if k.get("modern") else "trim", side, push=dish)
    at, n = car.flank_point(yh + 0.004, zh + 0.006, way, 0.0)
    oriented_box(door, at, n, (0.160, 0.026, 0.020) if k.get("modern") else (0.128, 0.026, 0.016), pull, bevel=0.006)
    if front and not k.get("modern"):
        at, n = car.flank_point(yh - 0.103, zh - 0.002, way, 0.001)
        rot = Vector((1, 0, 0)).rotation_difference(n).to_matrix()
        door.cylinder(at, 0.0095, 0.006, "chrome", axis="x", segments=18, rot=rot)
    # accoudoir, bac et manivelle
    ya = yh + (0.36 if front else 0.30)
    za = car.belt(ya) - 0.215
    xa = car.half(ya, za) - 0.085
    door.box((way * (xa - 0.018), ya - 0.03, za), (0.058, 0.40 if front else 0.30, 0.045), "interior", bevel=0.018)
    door.box((way * (xa - 0.006), ya - 0.02, 0.385), (0.045, 0.46 if front else 0.30, 0.095), "interior", bevel=0.015)
    pivot = Vector((way * (xa + 0.004), ya + 0.02, za + 0.075))
    door.cylinder(pivot, 0.017, 0.020, "black_plastic", axis="x", segments=18)
    door.box(pivot + Vector((-way * 0.012, -0.040, -0.012)), (0.010, 0.085, 0.017), "black_plastic", bevel=0.004)
    door.cylinder(pivot + Vector((-way * 0.024, -0.078, -0.022)), 0.010, 0.030, "black_plastic", axis="x", segments=14)
    door.box((way * (xa - 0.002), ya - 0.215, za + 0.075), (0.012, 0.085, 0.022), "chrome", bevel=0.005)
    if front:
        build_mirror(car, door, way)


def build_mirror(car, door, way):
    """Rétroviseur : pied, coque arrondie et glace."""
    b, k = car.b, car.k
    z = None
    y = k["door_front"][0]
    # coin avant de la vitre, là où se fixe le pied
    while y > 0.0:
        z = car.belt(y) + 0.045
        x = b.skin_x(y, z)
        q = np.array([[x, y, z]])
        if b.ws(q)[0] < -(k["a_pillar"] + 0.040) and b.sd(q)[0] > -0.02:
            break
        y -= 0.01
    x = b.skin_x(y, z)
    shell_mat = "black_plastic" if k["bumper"] == "black_plastic" else "paint"
    foot = Vector((way * (x + 0.012), y, z + 0.004))
    door.box(foot, (0.050, 0.075, 0.050), "black_plastic", bevel=0.012)
    door.box(foot + Vector((way * 0.035, 0.0, 0.012)), (0.060, 0.045, 0.024), "black_plastic", bevel=0.009)
    c = Vector((way * (x + 0.118), y + 0.012, z + 0.050))
    # coque : superellipsoïde aplati à l'arrière
    nu, nv = 30, 16
    rx, ry, rz = 0.088, 0.062, 0.058
    verts, faces = [], []
    power = lambda v, e: math.copysign(abs(v) ** e, v)
    for i in range(nv + 1):
        phi = math.pi / 2 * i / nv
        for j in range(nu):
            th = 2 * math.pi * j / nu
            r = math.cos(phi) ** 0.55
            px = power(math.cos(th), 0.62) * r * rx * (1.0 + 0.06 * way * math.cos(th))
            pz = power(math.sin(th), 0.62) * r * rz
            py = (math.sin(phi) ** 0.85) * ry
            verts.append((c.x + px, c.y - 0.020 + py, c.z + pz + way * px * 0.10))
    for i in range(nv):
        for j in range(nu):
            a, d = i * nu + j, i * nu + (j + 1) % nu
            faces.append([a, a + nu, d + nu, d])
    door.add(verts, faces, shell_mat, weld=True)
    rim = [verts[j] for j in range(nu)]
    lip = [(c.x + (v[0] - c.x) * 0.93, v[1] + 0.006, c.z + (v[2] - c.z) * 0.91) for v in rim]
    for j in range(nu):
        i2 = (j + 1) % nu
        door.quad([rim[j], rim[i2], lip[i2], lip[j]], "black_plastic", toward=(c.x, c.y - 9, c.z))
    door.quad(lip, "mirror", toward=(c.x, c.y - 9, c.z))
    if k.get("modern"):                              # répétiteur en travers de la coque
        line = [(c.x + way * rx * math.sin(a) * 1.01, c.y - 0.020 + ry * math.cos(a) * 1.02, c.z - 0.006) for a in np.linspace(0.25, 1.35, 9)]
        door.tube(line, 0.0050, "indicator", sides=6)


def build_wheel_house(car, body, way):
    """Passage de roue : coque noire derrière l'aile."""
    b, c = car.b, car.c
    inner = way * (c["track"] / 2 - c["tire_w"] / 2 - 0.045)
    r = b.arch_r + 0.004
    for ay in b.axles:
        arc = [(ay - r * math.cos(math.pi * t / 26 * 1.18 - 0.28), b.arch_z + r * math.sin(math.pi * t / 26 * 1.18 - 0.28))
               for t in range(27)]
        arc = [(y, max(z, 0.175)) for y, z in arc]
        outer = [way * (b.skin_x(y, max(z, 0.2)) - 0.030) for y, z in arc]
        hub = (inner, ay, c["wheel_r"])
        for (y0, z0), (y1, z1), x0, x1 in zip(arc, arc[1:], outer, outer[1:]):
            body.quad([(inner, y0, z0), (x0, y0, z0), (x1, y1, z1), (inner, y1, z1)], "liner",
                      toward=(way * 0.7, ay, c["wheel_r"]))
            body.quad([hub, (inner, y0, z0), (inner, y1, z1)], "liner", toward=(way * 9, ay, c["wheel_r"]))
            if car.k.get("modern") and ay > 0 and max(y0, y1) < c["windshield"]["base"][0] + 0.02:
                # voitures à cabine avancée : l'arrière du passage de roue se voit depuis les pieds du passager
                side, up = inner - way * 0.006, (ay, c["wheel_r"])
                q0, q1 = [(up[0] + (y - up[0]) * 1.012, up[1] + (z - up[1]) * 1.012) for y, z in ((y0, z0), (y1, z1))]
                body.quad([(side, *q0), (x0, *q0), (x1, *q1), (side, *q1)], "liner", toward=(way * 0.7, ay - 9, c["wheel_r"] + 2))
                body.quad([(side, ay, c["wheel_r"]), (side, *q0), (side, *q1)], "liner", toward=(0, ay, c["wheel_r"]))


def build_lights(car):
    """Optiques : glace, parabole, ampoule, clignotant ; feux arrière à compartiments."""
    b, k, p = car.b, car.k, car.p
    body = car.part("body")
    lens = p.faces("headlight", "lens")
    zs = [q[1] for q in k["headlight"]]
    zc = (min(zs) + max(zs)) / 2 - 0.002
    x0, x1 = k["headlight"][0][0], k["indicator"]
    height = max(zs) - min(zs)
    n_bowls = 2 if (x1 - x0) > height * 2.3 else 1
    rounds = k.get("round")
    for side, way, tag in (("right", 1, "r"), ("left", -1, "l")):
        lamp = car.part("headlight_" + tag)
        for mat in p.mats("headlight"):
            p.emit(lamp, p.faces("headlight", mat), mat, side,
                   flange=lambda a: 0.012 if any(r.startswith("gap") for r, _ in a) else 0.0,
                   flange_mat="black_plastic")
        shift = np.array([0.0, -0.052, 0.0]) if k.get("wrap_f", 0.2) < 0.3 else np.array([0.0, -0.045, -0.038])
        p.emit(lamp, lens, "reflector", side, push=lambda q, n: q + shift)
        p.walls(lamp, lens, "reflector", shift, side)
        for xc, z, r in rounds or ():
            bowl(lamp, Vector((way * xc, b.skin_y(xc + r * 0.8, z) - 0.008, z)), r * 0.96, 0.050)
            ring = [(way * (xc + r * 1.03 * math.cos(a)), z + r * 1.03 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 37)]
            lamp.tube([(x, b.skin_y(abs(x), zz) + 0.001, zz) for x, zz in ring], 0.0045, k.get("ring_mat", "chrome"), sides=6)
        for i in range(0 if rounds else n_bowls):
            xc = x0 + (x1 - x0) * (i + 0.5) / n_bowls
            r = min(height * 0.44, (x1 - x0) / n_bowls * 0.46)
            front = b.skin_y(xc + r, zc) - 0.007
            front = min(front, b.skin_y(xc, zc + r * 1.06) - 0.010)
            bowl(lamp, Vector((way * xc, front, zc)), r, 0.044)
        if k.get("modern"):
            signature(car, lamp, way)
        at = b.skin_y((x0 + x1) / 2, zc)
        car.info.setdefault("headlights", []).append([way * (x0 + x1) / 2, zc, -at])

        rear = car.part("taillight_" + tag)
        for mat in p.mats("taillight"):
            p.emit(rear, p.faces("taillight", mat), mat, side,
                   flange=lambda a: 0.014 if any(r.startswith("gap") for r, _ in a) else 0.0, flange_mat="trim")
        for xc, z, r in k.get("round_tail") or ():
            ring = [(way * (xc + r * 1.02 * math.cos(a)), z + r * 1.02 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 41)]
            rear.tube([(x, b.skin_y(abs(x), zz, -1) - 0.002, zz) for x, zz in ring], 0.0050, "black_plastic", sides=6)
        p.emit(rear, p.faces("taillight"), "trim", side, push=lambda q, n: q + np.array([0.0, 0.030, 0.0]))


def signature(car, lamp, way):
    """Feu de jour : un trait de lumière qui suit le bas du phare et remonte vers la calandre."""
    b, k = car.b, car.k
    outer, inner = k["headlight"][-1], k["headlight"][0]
    path = [(min(q[0], 0.86 * b.skin_x(car.c["front_axle"], 0.6)), q[1]) for q in ([k["headlight"][-2], outer] if len(k["headlight"]) > 5 else [outer])] + [inner, k["headlight"][1]]
    mid = np.mean([q for q in k["headlight"]], axis=0)
    line = []
    for (xa, za), (xb, zb) in zip(path, path[1:]):
        for t in np.linspace(0, 1, 9)[:-1]:
            x, z = xa + (xb - xa) * t, za + (zb - za) * t
            x, z = x + (mid[0] - x) * 0.07, z + (mid[1] - z) * 0.24
            line.append((way * x, b.skin_y(x, z) - 0.010, z))
    lamp.tube(line, 0.0062, "bulb", sides=6)


def bowl(part, center, r, depth):
    """Parabole de phare avec son ampoule."""
    rings, seg = 7, 28
    verts, normals, faces = [], [], []
    for i in range(rings + 1):
        q = r * i / rings
        y = -depth * (1 - (q / r) ** 2)
        for j in range(seg):
            a = 2 * math.pi * j / seg
            verts.append((center.x + q * math.cos(a), center.y + y, center.z + q * math.sin(a)))
            slope = 2 * depth * q / (r * r)
            n = Vector((-slope * math.cos(a), 1.0, -slope * math.sin(a))).normalized()
            normals.append(tuple(n))
    for i in range(rings):
        for j in range(seg):
            a, d = i * seg + j, i * seg + (j + 1) % seg
            faces.append([d, a, a + seg, d + seg])
    part.surface(verts, normals, faces, "reflector")
    part.torus(center, r, 0.0022, "chrome", axis="y", seg=seg, sub=5)
    part.cylinder(center + Vector((0, -depth * 0.55, 0)), 0.0095, 0.022, "bulb", axis="y", segments=12, radius2=0.007)


def build_trimmings(car):
    """Plaques, logos, essuie-glaces, baguettes de toit, antenne, aileron."""
    b, k, c = car.b, car.k, car.c
    body = car.part("body")

    # plaques
    z = k["plate_f"]
    y = max(b.skin_y(x, z + dz) for x in (0.0, 0.2) for dz in (-0.05, 0.0, 0.05)) + 0.012
    plate(car, "plate_f", "bumper_f", (0, y, z), 0.0, 1)
    where, z = k["plate_r"]
    y = min(b.skin_y(x, z + dz, -1) for x in (0.0, 0.2) for dz in (-0.05, 0.05)) - 0.010
    n = car.normal_at((0.0, b.skin_y(0.0, z, -1), z))
    plate(car, "plate_r", where, (0, y, z), math.atan2(n.z, -n.y), -1)

    # nom de la marque et du modèle
    x, z = k["badge"]
    y = b.skin_y(0.0, z, -1)
    trunk = car.part("trunk" if not k.get("badge_part") else k["badge_part"])
    add_text(trunk, c["brand"], (x, y - 0.002, z), 0.050, "chrome")

    # baguettes de gouttière
    y0, y1 = c["backlight"]["top"][0] - 0.02, c["windshield"]["top"][0] - 0.02
    for way in (1, -1) if k.get("drip", True) else ():
        line = []
        for y in np.linspace(y0, y1, 20):
            x = 0.30
            while x < 0.75:
                zz = b.skin_z(x, y)
                if b.normal(np.array([[x, y, zz]]))[0, 0] > 0.42:
                    break
                x += 0.006
            line.append((way * x, y, b.skin_z(x, y) + 0.0005))
        for _ in range(2):
            line = [line[0]] + [tuple((np.array(a) + 2 * np.array(m) + np.array(d)) / 4)
                                for a, m, d in zip(line, line[1:], line[2:])] + [line[-1]]
        skin = b.project(np.array([[abs(q[0]), q[1], q[2]] for q in line]), 4)
        lift = skin + b.normal(skin) * 0.0012
        body.tube([(way * q[0], q[1], q[2]) for q in lift], 0.0050, "black_plastic", sides=5)

    # essuie-glaces
    ws = c["windshield"]
    for pivot, tip, up in ((0.10, 0.62, 0.115), (-0.52, 0.02, 0.095)):
        line = []
        for i in range(11):
            f = i / 10
            x = pivot + (tip - pivot) * f
            t = 0.045 + up * f
            yb = ws["base"][0] + (ws["top"][0] - ws["base"][0]) * t - ws["bow"] * (x / 0.65) ** 2
            zb = ws["base"][1] + (ws["top"][1] - ws["base"][1]) * t
            q = b.project(np.array([[abs(x), yb, zb]]), 4)[0]
            m = b.normal(q[None])[0]
            q = q + m * (0.010 + 0.010 * math.sin(math.pi * min(1.0, f * 1.6)) * (f < 0.62))
            line.append((math.copysign(q[0], x), q[1], q[2]))
        body.tube(line, 0.0058, "trim", sides=5)
        root = Vector(line[0])
        body.cylinder(root + Vector((0, 0.012, -0.008)), 0.013, 0.030, "black_plastic", segments=16)

    # antenne
    ya = (c["windshield"]["top"][0] - 0.10) if k.get("antenna", "front") == "front" else k["antenna"]
    foot = Vector((0.0, ya, b.skin_z(0.0, ya)))
    if k.get("modern"):
        shark_fin(body, b, c["backlight"]["top"][0] + 0.24)
        build_spoiler(car)
        return
    body.cylinder(foot + Vector((0, 0, 0.006)), 0.016, 0.018, "black_plastic", segments=18, radius2=0.010)
    body.segment(foot + Vector((0, 0, 0.012)), foot + Vector((0, -0.30, 0.26)), 0.0026, "black_plastic", sides=6)

    build_spoiler(car)


def shark_fin(body, b, y0):
    """Antenne en aileron de requin."""
    rows = []
    for t in np.linspace(0, 1, 9):                   # du bord d'attaque à la fuite
        y = y0 - 0.150 * t
        z = b.skin_z(0.0, y) - 0.003
        h = 0.060 * max(0.0, min(1.0, t / 0.72)) ** 1.4 * (1.0 if t < 0.72 else 1.0 - ((t - 0.72) / 0.28) ** 2.2 * 0.85) + 0.004
        w = 0.026 * math.sin(math.pi * min(1.0, 0.10 + 0.82 * t)) + 0.002
        rows.append([(w * math.cos(a), y - 0.012 * math.sin(a), z + h * math.sin(a)) for a in np.linspace(0, math.pi, 11)])
    n = 11
    faces = [[i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j] for i in range(8) for j in range(n - 1)]
    body.add([v for r in rows for v in r], faces, "paint", weld=True)


def plate(car, name, where, at, tilt, way):
    """Plaque quadrillée, pour se plier avec le pare-chocs ; le numéro est dessiné par la matière."""
    part = car.part(where)
    rot = Matrix.Rotation(-tilt if way < 0 else 0.0, 3, "X")
    at = Vector(at)
    out = rot @ Vector((0, way, 0))

    def slab(w, h, front, back, mat, nx, nz):
        place = lambda x, z, d: tuple(at + out * d + rot @ Vector((x, 0, z)))
        xs, zs = np.linspace(-w / 2, w / 2, nx + 1), np.linspace(-h / 2, h / 2, nz + 1)
        toward = at + out * 9
        for x0, x1 in zip(xs, xs[1:]):
            for z0, z1 in zip(zs, zs[1:]):
                part.quad([place(x0, z0, front), place(x1, z0, front), place(x1, z1, front), place(x0, z1, front)], mat, toward=toward)
            for z in (zs[0], zs[-1]):
                part.quad([place(x0, z, front), place(x1, z, front), place(x1, z, back), place(x0, z, back)], mat, away=at)
        for z0, z1 in zip(zs, zs[1:]):
            for x in (xs[0], xs[-1]):
                part.quad([place(x, z0, front), place(x, z1, front), place(x, z1, back), place(x, z0, back)], mat, away=at)

    slab(0.540, 0.128, 0.0035, -0.012, "black_plastic", 14, 4)
    slab(0.520, 0.110, 0.0085, 0.0030, "plate", 14, 4)
    euler = (-tilt, 0.0, 0.0) if way < 0 else (0.0, 0.0, math.pi)
    car.anchors[name] = (where, tuple(at + out * 0.0085), euler)


def build_spoiler(car):
    """Aileron, monté ou non selon la personnalisation."""
    b, c, k = car.b, car.c, car.k
    part = car.part("spoiler", car.parts["trunk"].origin)
    if car.hatch:
        y0 = c["backlight"]["top"][0] - 0.02
        z0 = b.skin_z(0.0, y0) + 0.012
        w, chord, lift, legs = 0.52, 0.17, 0.0, False
    else:
        y0 = c["tail"] + 0.215
        z0 = b.skin_z(0.0, y0) + 0.105
        w, chord, lift, legs = 0.70 * b.width(y0) / 0.82, 0.175, 0.01, True
        if k.get("high_wing"):
            z0 += 0.115
            w, chord = w + 0.02, 0.205
    n = 14
    top, low = [], []
    for i in range(n + 1):
        t = i / n
        y = y0 + 0.02 - chord * t
        thick = 0.026 * math.sqrt(max(0.0, t + 0.02)) * (1.15 - t) + 0.003
        z = z0 + lift * t - (0.030 * t if car.hatch else -0.012 * t * t)
        top.append((y, z + thick * 0.6))
        low.append((y, z - thick * 0.6))
    ring = top + low[::-1]
    m = len(ring)
    verts, faces = [], []
    xs = np.linspace(-w, w, 25)
    for x in xs:
        bend = 0.050 * (abs(x) / w) ** 2.2
        drop = (0.030 if car.hatch else -0.002) * (abs(x) / w) ** 2
        for y, z in ring:
            verts.append((x, y + bend, z - drop))
    for i in range(len(xs) - 1):
        for j in range(m):
            a, d = i * m + j, i * m + (j + 1) % m
            faces.append([a, a + m, d + m, d])
    faces.append([j for j in range(m)][::-1][::-1])
    faces.append([(len(xs) - 1) * m + j for j in range(m)][::-1])
    part.add(verts, faces, "paint", weld=True)
    if legs:
        for way in (1, -1):
            zb = b.skin_z(w * 0.78, y0 - 0.05)
            part.box((way * w * 0.78, y0 - 0.055, (zb + z0) / 2), (0.032, 0.105, z0 - zb + 0.02), "paint", bevel=0.012)
    y_l = y0 + 0.02 - chord - 0.001 + 0.004
    part.box((0, y_l, z0 - (0.030 if car.hatch else -0.010)), (0.30, 0.008, 0.012), "taillight", bevel=0.002)


# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------

def shade(objects, samples=14):
    """Ombres de contact calculées une fois pour toutes, rangées dans les sommets."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.light_settings.distance = 0.32
    lids = ("hood", "trunk", "turbo", "spoiler", "tire", "caliper")
    inside = ("bay", "engine", "spark_plugs", "battery", "radiator", "air_filter", "alternator", "turbo", "boot")
    glass = [m for m in bpy.data.materials if m.name in ("glass", "lens")]
    for m in glass:      # les vitres ne font pas d'ombre
        m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.0
    under = [n for n in objects if n.startswith("sous_")]
    for group in (0, 1, 2):
        kind = lambda n: 2 if n in under else 1 if n in inside else 0
        chosen = [o for n, o in objects.items() if kind(n) == group and n not in ("tire", "caliper")]
        for n, o in objects.items():
            # ce qui n'est visible que pièce démontée ne doit pas assombrir le reste, et inversement
            o.hide_render = (n in lids or n in (dessous.COVERED if group == 2 else under)) and o not in chosen
        for o in bpy.data.objects:
            o.select_set(False)
        for o in chosen:
            o.hide_render = False
            data = o.data
            keep = np.empty(len(data.vertices) * 4, np.float32)
            data.color_attributes["Col"].data.foreach_get("color", keep)
            ao = data.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
            data.color_attributes.active_color = ao
            o["edge"] = 1
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            store[o.name] = keep
        bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
        for o in chosen:
            data = o.data
            ao = np.empty(len(data.vertices) * 4, np.float32)
            data.color_attributes["ao"].data.foreach_get("color", ao)
            keep = store.pop(o.name)
            keep[1::4] = np.clip(ao[0::4], 0.0, 1.0)
            data.color_attributes["Col"].data.foreach_set("color", keep)
            data.color_attributes.remove(data.color_attributes["ao"])
            data.color_attributes.active_color = data.color_attributes["Col"]
            del o["edge"]
    for o in objects.values():
        o.hide_render = False
    for m in glass:
        from pieces import MATS
        m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = MATS[m.name][0][3]


store = {}


def far_version(objects, names, target=5200):
    """Silhouette légère de la voiture entière, affichée de loin."""
    copies = []
    for n in names:
        if n not in objects:
            continue
        o = objects[n].copy()
        o.data = objects[n].data.copy()
        bpy.context.collection.objects.link(o)
        copies.append(o)
    merge = {"frit": "trim", "chrome": "trim", "liner": "trim", "black_plastic": "trim", "headliner": "trim", "door_card": "trim",
             "interior": "trim", "reflector": "lens", "bulb": "lens", "dial": "trim", "mirror": "trim", "lamp_white": "lens",
             "indicator": "taillight", "accent": "taillight", "plate_band": "plate", "carpet": "trim"}
    from pieces import material
    for o in copies:
        for slot in o.material_slots:
            slot.material = material(merge.get(slot.material.name, slot.material.name))
    for o in bpy.data.objects:
        o.select_set(o in copies)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    far = bpy.context.view_layer.objects.active
    far.name = far.data.name = "far"
    bpy.ops.object.material_slot_remove_unused()
    # une seule entrée par matière
    first = {}
    remap = []
    for i, m in enumerate(far.data.materials):
        remap.append(first.setdefault(m.name, i))
    idx = np.empty(len(far.data.polygons), np.int32)
    far.data.polygons.foreach_get("material_index", idx)
    far.data.polygons.foreach_set("material_index", np.array(remap, np.int32)[idx])
    bpy.ops.object.material_slot_remove_unused()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.mesh.remove_doubles(threshold=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    count = sum(len(p.vertices) - 2 for p in far.data.polygons)
    mod = far.modifiers.new("light", "DECIMATE")
    mod.ratio = min(1.0, target / count)
    bpy.ops.object.modifier_apply(modifier="light")
    far.data.set_sharp_from_angle(angle=math.radians(45))
    return far


def export_car(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    car = Car(name)
    build_shell(car)
    build_lights(car)
    build_trimmings(car)
    if car.k.get("scoop"):
        build_scoop(car)
    dessous.build(car)
    objects = {}
    for part in car.parts.values():
        objects[part.name] = part.build(sharp_angle=40)
    for part in build_interior(car) + build_engine_bay(car) + [build_boot(car), build_underside(car)]:
        objects[part.name] = part.build(sharp_angle=40)
    objects["floor"] = car.floor.build(sharp_angle=40)
    objects["tire"] = build_tire(car).build(sharp_angle=35)
    objects["caliper"] = build_caliper(car).build(sharp_angle=40)
    if "--quick" not in sys.argv:
        shade(objects)
    far_version(objects, ["body", "hood", "trunk", "door_l", "door_r", "door_rl", "door_rr", "fender_l", "fender_r",
                          "bumper_f", "bumper_r", "headlight_l", "headlight_r", "taillight_l", "taillight_r", "floor"])
    for key, (where, at, euler) in car.anchors.items():
        car.info[key] = where
        e = bpy.data.objects.new(key, None)
        bpy.context.collection.objects.link(e)
        parent = objects[where]
        e.parent = parent
        e.location = Vector(at) - parent.location
        e.rotation_euler = euler
    bpy.ops.export_scene.gltf(filepath=f"{out_dir}/{name}.glb", export_format="GLB", export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
    c = car.c
    car.info["windows"] = sorted({int(round(t * 8)) for q in car.parts.values() for t in q.tag.values()} - {0})
    car.info.update(rim_radius=rim_radius(c), length=c["length"], half_length=c["length"] / 2, front_axle=c["front_axle"],
                    wheelbase=c["wheelbase"], track=c["track"], tire_radius=c["wheel_r"], tire_width=c["tire_w"],
                    width=2 * car.half(0.0), height=car.b.skin_z(0.0, -0.3), doors=4 if car.sedan else 2,
                    hatch=car.hatch, seat=[-0.36, 0.0, -car.k["seat_y"]], cowl=[c["windshield"]["base"][1], -c["windshield"]["base"][0]],
                    trunk_y=c["tail"], rim=c["rim_style"], belt=car.belt(0.0),
                    spoiler=bool(car.k.get("spoiler")), brand=c["brand"])
    with open(f"{out_dir}/{name}.json", "w") as f:
        json.dump(car.info, f, indent=1)
    print(f"{name}: {sum(tris.values())} triangles", {k: v for k, v in sorted(tris.items(), key=lambda q: -q[1])[:14]})
    return car


def main():
    out_dir = sys.argv[1]
    get = lambda key: sys.argv[sys.argv.index(key) + 1] if key in sys.argv else None
    preview, only, views = get("--preview"), get("--only"), get("--views")
    for name in (only.split(",") if only else modeles.MODELS):
        car = export_car(name, out_dir)
        if preview:
            from apercu import render_preview
            render_preview(car, preview, views)


if __name__ == "__main__":
    main()
