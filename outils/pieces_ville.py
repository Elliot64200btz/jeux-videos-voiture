"""Bureaux, boutiques et halls vus derrière les vitres de Grandval, calculés une fois avec Blender (Cycles).

Même principe que pieces_maisons.py : l'image est prise depuis le milieu de la façade, reculée d'une profondeur de pièce,
et la matière des immeubles (projet/scripts/world/city_facade.gdshader) y retrouve n'importe quel point de la pièce.
Ici tous les meubles sont fabriqués par le programme. Planche : 8 pièces de jour, puis les mêmes lumières allumées.
Usage : python3 pieces_ville.py <dossier de travail> [numéros] ; sans numéro, assemble aussi assets/facades/ville.jpg
"""
import math
import os
import random
import sys

import bpy

OUT = sys.argv[1]
PROJECT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "projet")
SIZE = 512
MATS = {}


def mat(name, color, rough=0.7, glow=0.0, metal=0.0):
    key = (name, color, rough, glow)
    if key not in MATS:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*color, 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = glow
        MATS[key] = m
    return MATS[key]


def box(x0, x1, y0, y1, z0, z1, m):
    bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    o = bpy.context.object
    o.scale = (x1 - x0, y1 - y0, z1 - z0)
    o.data.materials.append(m)
    return o


def rod(x, y, z0, z1, r, m):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0, location=(x, y, (z0 + z1) / 2), vertices=16)
    bpy.context.object.data.materials.append(m)


def ball(x, y, z, r, m):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=(x, y, z), segments=16, ring_count=10)
    bpy.context.object.data.materials.append(m)


WHITE = ("blanc", (0.72, 0.72, 0.70), 0.7)
DARK = ("noir", (0.02, 0.02, 0.022), 0.5)
STEEL = ("acier", (0.45, 0.46, 0.48), 0.35)
WOOD = ("bois", (0.36, 0.20, 0.10), 0.5)


def chair(x, y, turn, tone):
    c = mat("siege", tone, 0.8)
    s, k = math.sin(turn), math.cos(turn)
    box(x - 0.24, x + 0.24, y - 0.24, y + 0.24, 0.44, 0.52, c)
    o = box(x - 0.23, x + 0.23, y - 0.03, y + 0.03, 0.55, 1.05, c)
    o.location = (x + s * 0.24, y - k * 0.24, 0.80)
    o.rotation_euler = (0, 0, turn)
    rod(x, y, 0.08, 0.44, 0.03, mat(*DARK))
    rod(x, y, 0.02, 0.07, 0.27, mat(*DARK))


def desk(x, y, r, busy=True):
    top = mat("plateau", (0.62, 0.52, 0.40), 0.4)
    box(x - 0.75, x + 0.75, y - 0.38, y + 0.38, 0.71, 0.74, top)
    for sx in (-0.70, 0.70):
        box(x + sx - 0.02, x + sx + 0.02, y - 0.35, y + 0.35, 0.0, 0.71, mat(*STEEL))
    if busy:
        box(x - 0.30, x + 0.30, y + 0.10, y + 0.13, 0.90, 1.27, mat(*DARK))
        box(x - 0.28, x + 0.28, y + 0.095, y + 0.099, 0.92, 1.25, mat("ecran", (0.35, 0.50, 0.70), 0.3, 1.2))
        box(x - 0.05, x + 0.05, y + 0.08, y + 0.16, 0.74, 0.92, mat(*DARK))
        box(x - 0.22, x + 0.22, y - 0.18, y - 0.05, 0.74, 0.76, mat(*WHITE))
        for k in range(r.randint(1, 3)):
            u = r.uniform(-0.65, 0.55)
            box(x + u, x + u + 0.21, y - 0.25, y + 0.05, 0.74, 0.74 + r.uniform(0.01, 0.12), mat("papier", (0.75, 0.74, 0.70), 0.9))


def plant(x, y, r, tall=1.3):
    rod(x, y, 0, 0.42, 0.19, mat("pot", (0.60, 0.58, 0.55), 0.6))
    for k in range(38):
        a, u = r.uniform(0, 6.283), r.uniform(0.0, 1.0)
        z = 0.5 + u * (tall - 0.5)
        d = 0.34 * math.sin(3.1 * min(1.0, u + 0.12)) * r.uniform(0.4, 1.0)
        o = box(x + math.cos(a) * d - 0.02, x + math.cos(a) * d + 0.10, y + math.sin(a) * d - 0.05, y + math.sin(a) * d + 0.05, z, z + 0.012,
                mat("feuille", (0.06, 0.16 + 0.05 * (k % 3), 0.04), 0.5))
        o.rotation_euler = (r.uniform(-0.8, 0.8), r.uniform(-0.8, 0.8), a)


def person(x, y, r):
    skin = mat("peau", r.choice([(0.55, 0.34, 0.24), (0.30, 0.17, 0.10), (0.62, 0.42, 0.32)]), 0.6)
    top = mat("haut", r.choice([(0.10, 0.14, 0.24), (0.70, 0.70, 0.68), (0.35, 0.06, 0.06), (0.12, 0.22, 0.16)]), 0.9)
    leg = mat("bas", (0.05, 0.055, 0.075), 0.9)
    for s in (-0.09, 0.09):
        rod(x + s, y, 0.0, 0.86, 0.075, leg)
        rod(x + s * 2.6, y, 0.80, 1.40, 0.048, top)
    rod(x, y, 0.84, 1.46, 0.17, top)
    ball(x, y, 1.62, 0.115, skin)
    ball(x, y + 0.02, 1.66, 0.118, mat("cheveux", (0.05, 0.03, 0.02), 0.7))


def bust(x, y, tone):
    """Mannequin de vitrine : un buste habillé sur son pied."""
    cloth = mat("robe", tone, 0.95)
    rod(x, y, 0.0, 0.025, 0.19, mat(*STEEL))
    rod(x, y, 0.0, 0.9, 0.018, mat(*STEEL))
    rings = [(0.62, 0.25, 0.18), (0.80, 0.215, 0.16), (0.96, 0.19, 0.135), (1.08, 0.145, 0.11), (1.24, 0.175, 0.13), (1.36, 0.195, 0.125), (1.44, 0.17, 0.09), (1.47, 0.06, 0.055)]
    n = 24
    verts = [(x + math.cos(k * 2 * math.pi / n) * a, y + math.sin(k * 2 * math.pi / n) * b, z) for z, a, b in rings for k in range(n)]
    faces = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k) for i in range(len(rings) - 1) for k in range(n)]
    m = bpy.data.meshes.new("buste")
    m.from_pydata(verts, [], faces)
    m.materials.append(cloth)
    for f in m.polygons:
        f.use_smooth = True
    bpy.context.collection.objects.link(bpy.data.objects.new("buste", m))
    rod(x, y, 1.46, 1.56, 0.052, mat("cou", (0.62, 0.55, 0.46), 0.6))
    ball(x, y, 1.575, 0.035, mat(*WOOD))


def shelves(x0, x1, y, r, rows, items):
    box(x0, x1, y - 0.02, y, 0, 2.3, mat(*WHITE))
    for k in range(rows):
        z = 0.15 + k * 2.1 / rows
        box(x0, x1, y - 0.42, y, z - 0.03, z, mat("tablette", (0.55, 0.50, 0.42), 0.5))
        x = x0 + 0.05
        while x < x1 - 0.15:
            w = r.uniform(*items["w"])
            h = min(r.uniform(*items["h"]), 2.1 / rows - 0.06)
            box(x, x + w * 0.9, y - 0.36, y - 0.08, z, z + h, mat("objet", r.choice(items["c"]), 0.6))
            x += w


def office_open(r, w, d, h):
    for row, y in enumerate((1.3, 3.0, 4.6)):
        for x in (-1.9, -0.2, 1.7):
            desk(x + r.uniform(-0.1, 0.1), y, r, r.random() < 0.9)
            chair(x + r.uniform(-0.2, 0.2), y - 0.7, r.uniform(-0.6, 0.6), (0.05, 0.06, 0.09))
        if row < 2:
            box(-w + 0.3, w - 0.3, y + 0.42, y + 0.45, 0.6, 1.25, mat("cloison", (0.25, 0.33, 0.36), 0.9))
    person(0.75, 2.2, r)
    plant(-w + 0.35, 0.6, r)
    shelves(0.6, w - 0.1, d - 0.02, r, 4, dict(w=(0.05, 0.1), h=(0.28, 0.34), c=[(0.1, 0.12, 0.2), (0.4, 0.05, 0.05), (0.55, 0.55, 0.5), (0.08, 0.2, 0.12)]))


def office_boss(r, w, d, h):
    desk(0.4, 2.6, r)
    chair(0.4, 3.4, math.pi, (0.03, 0.03, 0.035))
    for x in (-0.3, 1.0):
        chair(x, 1.6, 0.1, (0.28, 0.10, 0.06))
    box(-w + 0.05, -w + 0.45, 1.4, 4.2, 0, 0.9, mat(*WOOD))
    box(-0.9, 1.4, d - 0.05, d - 0.02, 1.2, 2.3, mat("toile", (0.62, 0.30, 0.12), 0.9))
    box(-0.2, 0.7, d - 0.06, d - 0.05, 1.45, 2.05, mat("toile2", (0.08, 0.18, 0.34), 0.9))
    plant(w - 0.45, d - 0.6, r, 1.8)
    plant(-w + 0.5, 0.6, r, 1.1)


def office_meeting(r, w, d, h):
    box(-1.0, 1.0, 1.4, 4.4, 0.71, 0.76, mat(*WOOD))
    box(-0.35, 0.35, 1.9, 3.9, 0.0, 0.71, mat(*DARK))
    for y in (1.7, 2.5, 3.3, 4.1):
        chair(-1.45, y, -math.pi / 2, (0.12, 0.14, 0.16))
        chair(1.45, y, math.pi / 2, (0.12, 0.14, 0.16))
    box(-1.1, 1.1, d - 0.06, d - 0.02, 1.1, 2.35, mat("toile blanche", (0.55, 0.62, 0.72), 0.5, 0.9))
    for k, z in enumerate((2.1, 1.85, 1.6, 1.35)):
        box(-0.9, -0.9 + r.uniform(0.7, 1.7), d - 0.07, d - 0.06, z, z + 0.07, mat("trait", (0.06, 0.12, 0.30), 0.5))
    person(1.7, d - 0.7, r)


def office_hall(r, w, d, h):
    box(-w + 0.02, -w + 0.25, 0.3, d - 0.2, 0, h - 0.2, mat("noyer", (0.20, 0.10, 0.05), 0.4))
    for y in (1.6, 3.6):
        box(0.2, w - 0.3, y, y + 0.7, 0.0, 0.42, mat("canape", (0.35, 0.36, 0.38), 0.95))
        box(0.2, w - 0.3, y + 0.55, y + 0.75, 0.42, 0.85, mat("canape", (0.35, 0.36, 0.38), 0.95))
    rod(1.0, 2.9, 0.0, 0.40, 0.42, mat(*WOOD))
    plant(-0.6, 1.2, r, 1.9)
    plant(w - 0.4, d - 0.5, r, 2.0)


def shop_clothes(r, w, d, h):
    tones = [(0.55, 0.08, 0.10), (0.08, 0.12, 0.30), (0.70, 0.66, 0.58), (0.05, 0.05, 0.055), (0.16, 0.30, 0.22), (0.65, 0.42, 0.12)]
    for side in (-1, 1):
        for y in (1.7, 3.6):
            x0 = side * (w - 0.55)
            box(x0 - 0.02, x0 + 0.02, y - 0.8, y + 0.8, 1.62, 1.65, mat(*STEEL))
            for k in range(20):
                box(x0 - 0.22, x0 + 0.22, y - 0.76 + k * 0.08, y - 0.72 + k * 0.08, 0.7 + r.uniform(0, 0.25), 1.6, mat("habit", r.choice(tones), 0.95))
    box(-0.9, 0.9, 2.3, 3.3, 0, 0.75, mat(*WOOD))
    for k in range(4):
        x = -0.7 + k * 0.45
        for q in range(r.randint(2, 5)):
            box(x, x + 0.34, 2.45, 2.8, 0.75 + q * 0.05, 0.795 + q * 0.05, mat("pull", r.choice(tones), 0.95))
    for x, c in ((-1.45, (0.10, 0.13, 0.26)), (1.4, (0.42, 0.07, 0.08))):
        bust(x, 0.7, c)
    shelves(-1.6, 1.6, d - 0.02, r, 5, dict(w=(0.3, 0.4), h=(0.12, 0.28), c=tones))


def shop_grocery(r, w, d, h):
    tones = [(0.75, 0.12, 0.05), (0.80, 0.55, 0.05), (0.10, 0.40, 0.10), (0.75, 0.74, 0.70), (0.08, 0.20, 0.50), (0.50, 0.22, 0.08)]
    goods = dict(w=(0.08, 0.2), h=(0.14, 0.32), c=tones)
    shelves(-w + 0.1, w - 0.1, d - 0.02, r, 5, goods)
    for y in (2.3, 3.8):
        shelves(-w + 0.6, w - 1.6, y, r, 4, goods)
    for k in range(4):
        x = -w + 0.6 + k * 0.85
        box(x, x + 0.78, 0.4, 1.0, 0.0, 0.62, mat(*WOOD))
        c = r.choice([(0.80, 0.20, 0.03), (0.60, 0.05, 0.04), (0.20, 0.45, 0.08), (0.85, 0.65, 0.08)])
        for i in range(8):
            for j in range(5):
                ball(x + 0.07 + i * 0.092, 0.46 + j * 0.115, 0.66 + 0.03 * j, 0.05, mat("fruit", c, 0.45))
    box(w - 1.1, w - 0.4, 1.0, 2.6, 0, 0.95, mat("caisse", (0.12, 0.30, 0.20), 0.5))


def shop_restaurant(r, w, d, h):
    for x, y in ((-2.0, 1.1), (-0.4, 1.3), (1.4, 1.0), (-1.6, 2.9), (0.2, 3.1), (1.8, 2.8)):
        rod(x, y, 0.72, 0.75, 0.40, mat("nappe", (0.74, 0.72, 0.68), 0.8))
        rod(x, y, 0, 0.72, 0.04, mat(*DARK))
        chair(x - 0.62, y, -math.pi / 2, (0.25, 0.06, 0.05))
        chair(x + 0.62, y, math.pi / 2, (0.25, 0.06, 0.05))
        rod(x, y, 0.75, 0.95, 0.03, mat("bouteille", (0.05, 0.16, 0.06), 0.15))
        ball(x, y, 1.95, 0.13, mat("suspension", (1.0, 0.62, 0.30), 0.5, 3.0))
        rod(x, y, 2.05, h, 0.008, mat(*DARK))
    box(-w + 0.4, w - 0.4, d - 0.9, d - 0.4, 0, 1.08, mat(*WOOD))
    shelves(-1.8, 1.8, d - 0.02, r, 5, dict(w=(0.08, 0.11), h=(0.26, 0.32), c=[(0.05, 0.2, 0.08), (0.35, 0.18, 0.05), (0.6, 0.6, 0.5), (0.3, 0.03, 0.05)]))


def shop_books(r, w, d, h):
    goods = dict(w=(0.03, 0.06), h=(0.2, 0.3), c=[(0.5, 0.08, 0.06), (0.08, 0.14, 0.32), (0.65, 0.60, 0.48), (0.10, 0.25, 0.16), (0.55, 0.36, 0.08), (0.05, 0.05, 0.06)])
    shelves(-w + 0.1, w - 0.1, d - 0.02, r, 6, goods)
    for x in (-1.5, 1.3):
        shelves(x - 0.9, x + 0.9, 3.4, r, 5, goods)
    for x in (-1.3, 0.9):
        box(x - 0.7, x + 0.7, 0.9, 1.7, 0, 0.7, mat(*WOOD))
        for i in range(5):
            for j in range(3):
                box(x - 0.64 + i * 0.26, x - 0.44 + i * 0.26, 0.96 + j * 0.24, 1.14 + j * 0.24, 0.7, 0.7 + r.uniform(0.04, 0.2), mat("livre", r.choice(goods["c"]), 0.6))
    plant(w - 0.4, 0.6, r, 1.2)


#        demi-largeur, profondeur, hauteur, murs, sol, meubles, plafond lumineux
ROOMS = [(2.7, 5.4, 2.9, (0.66, 0.66, 0.63), (0.20, 0.22, 0.25), office_open, True), (2.7, 5.4, 2.9, (0.60, 0.55, 0.47), (0.28, 0.15, 0.08), office_boss, True),
         (2.7, 5.4, 2.9, (0.55, 0.60, 0.62), (0.16, 0.17, 0.19), office_meeting, True), (2.7, 5.4, 2.9, (0.68, 0.67, 0.64), (0.42, 0.40, 0.37), office_hall, True),
         (3.0, 6.0, 3.3, (0.70, 0.67, 0.62), (0.38, 0.26, 0.16), shop_clothes, False), (3.0, 6.0, 3.3, (0.70, 0.70, 0.66), (0.45, 0.45, 0.43), shop_grocery, True),
         (3.0, 6.0, 3.3, (0.34, 0.12, 0.08), (0.22, 0.12, 0.07), shop_restaurant, False), (3.0, 6.0, 3.3, (0.50, 0.46, 0.36), (0.30, 0.17, 0.09), shop_books, False)]


def build(k):
    w, d, h, wall, ground, furnish, panels = ROOMS[k]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATS.clear()
    r = random.Random(40 + k)
    sc = bpy.context.scene
    paint, white = mat("mur", wall, 0.9), mat(*WHITE)
    box(-w, w, 0, d, -0.1, 0, mat("sol", ground, 0.35))
    box(-w, w, 0, d, h, h + 0.1, white)
    box(-w - 0.1, -w, 0, d, 0, h, paint)
    box(w, w + 0.1, 0, d, 0, h, paint)
    box(-w, w, d, d + 0.1, 0, h, paint)
    box(-w, w, d - 0.02, d, 0, 0.1, white)
    furnish(r, w, d, h)
    lamps = []
    spots = [(x, y) for x in (-w * 0.5, w * 0.5) for y in (d * 0.22, d * 0.55, d * 0.85)]
    for x, y in spots:
        if panels:
            box(x - 0.6, x + 0.6, y - 0.15, y + 0.15, h - 0.012, h - 0.002, mat("dalle", (0.95, 0.97, 1.0), 0.5, 5.0))
        else:
            rod(x, y, h - 0.03, h - 0.002, 0.09, mat("spot", (1.0, 0.85, 0.62), 0.5, 14.0))
        ld = bpy.data.lights.new("lampe", "AREA")
        ld.size = 0.8 if panels else 0.25
        ld.energy = 34.0 if panels else 42.0
        ld.color = (0.95, 0.97, 1.0) if panels else (1.0, 0.80, 0.56)
        o = bpy.data.objects.new("lampe", ld)
        o.location = (x, y, h - 0.05)
        sc.collection.objects.link(o)
        o.visible_camera = False
        lamps.append(o)
    wd = bpy.data.lights.new("fenetre", "AREA")
    wd.shape = "RECTANGLE"
    wd.size, wd.size_y = w * 1.8, h * 0.85
    wd.color = (0.82, 0.91, 1.0)
    wd.energy = 80.0
    win = bpy.data.objects.new("fenetre", wd)
    win.location = (0, -0.05, h / 2)
    win.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(win)
    win.visible_camera = False
    cd = bpy.data.cameras.new("oeil")
    cd.sensor_fit = "HORIZONTAL"
    cd.angle = 2 * math.atan(w / d)
    cam = bpy.data.objects.new("oeil", cd)
    cam.location = (0, -d, h / 2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("noir")
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 5
    sc.render.resolution_x = sc.render.resolution_y = SIZE
    # l'ouverture remplit tout le cadre, en largeur comme en hauteur
    sc.render.pixel_aspect_x, sc.render.pixel_aspect_y = max(1.0, 2 * w / h), 1.0
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    for name, day in (("jour", True), ("soir", False)):
        win.hide_render = not day
        for o in lamps:
            o.hide_render = False
            o.data.energy *= 0.35 if day else 1 / 0.35 * 0.8
        sc.render.filepath = os.path.join(OUT, f"ville{k}_{name}.png")
        bpy.ops.render.render(write_still=True)
        print("PIECE", k, name, flush=True)


def sheet():
    from PIL import Image
    out = Image.new("RGB", (4 * SIZE, 4 * SIZE))
    for k in range(8):
        for q, name in enumerate(("jour", "soir")):
            out.paste(Image.open(os.path.join(OUT, f"ville{k}_{name}.png")).convert("RGB"), (k % 4 * SIZE, (k // 4 + 2 * q) * SIZE))
    out.save(os.path.join(PROJECT, "assets/facades/ville.jpg"), quality=90)


if __name__ == "__main__":
    # numéros des pièces à calculer (toutes par défaut), ou « planche » pour assembler celles déjà faites
    if "planche" not in sys.argv:
        for k in [int(v) for v in sys.argv[2:]] or range(8):
            build(k)
    if len(sys.argv) < 3 or "planche" in sys.argv:
        sheet()
