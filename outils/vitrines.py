"""Boulangerie et café vus de la rue : la salle (de jour et le soir) et l'étalage derrière chaque vitre, faits avec Blender.

La salle fait 9,4 x 2,8 m et 4,2 m de profondeur, prise à 5 m de la façade ; l'étalage est une image détourée de 2,8 x 1,4 m
placée à 35 cm derrière la vitre (projet/scripts/world/shop_pane.gdshader).
Usage : python3 vitrines.py <dossier des modèles Poly Haven> <dossier de sortie> [salle0 salle1 etal0 etal1 etal2 etal3]
"""
import math
import os
import random
import sys

import bpy

from pieces_maisons import OUT, box, ground, height_of, material, paper, place

W, D, H, CAM = 9.4, 4.2, 2.8, 5.0


def crust(name, dark=(0.36, 0.14, 0.035), light=(0.74, 0.43, 0.15), scale=9.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    co, n, r = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeValToRGB")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = 6
    r.color_ramp.elements[0].position, r.color_ramp.elements[1].position = 0.36, 0.66
    r.color_ramp.elements[0].color, r.color_ramp.elements[1].color = (*dark, 1), (*light, 1)
    nt.links.new(co.outputs["Object"], n.inputs["Vector"])
    nt.links.new(n.outputs["Fac"], r.inputs["Fac"])
    nt.links.new(r.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.62
    return m


def loaf(x, y, z, length, thick, turn, tilt, mat, flour, cuts=5):
    """Pain : fuseau de pâte dorée avec ses coups de lame farinés."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=0.5, location=(x, y, z))
    o = bpy.context.object
    for v in o.data.vertices:
        v.co.x = math.copysign(abs(v.co.x * 2) ** 0.72, v.co.x) * 0.5
        v.co.z *= 0.86 if v.co.z > 0 else 0.55
    o.scale = (length, thick, thick)
    o.rotation_euler = (0, math.radians(tilt), math.radians(turn))
    o.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    for k in range(cuts):
        f = (k + 0.5) / cuts - 0.5
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=0.5)
        c = bpy.context.object
        c.parent = o
        c.location = (f * 0.80, 0, 0.36 * (1 - (2 * f * 0.8) ** 2) ** 0.5)
        c.scale = (0.80 / cuts * 0.9, 0.30, 0.16)
        c.rotation_euler = (0, 0, math.radians(24))
        c.data.materials.append(flour)
        bpy.ops.object.shade_smooth()
    return o


def lights(day, items):
    out = []
    for kind, at, size, energy, color in items:
        ld = bpy.data.lights.new("l", kind)
        ld.color = color
        ld.energy = energy
        if kind == "AREA":
            ld.shape = "RECTANGLE"
            ld.size, ld.size_y = size
        else:
            ld.shadow_soft_size = size
        o = bpy.data.objects.new("l", ld)
        o.location = at
        if kind == "AREA":
            o.rotation_euler = (math.radians(90), 0, 0)
        o.visible_camera = False
        bpy.context.scene.collection.objects.link(o)
        out.append(o)
    return out


def camera(x, y, z, width, near, res, shift=0.0):
    sc = bpy.context.scene
    cd = bpy.data.cameras.new("oeil")
    cd.sensor_fit = "HORIZONTAL"
    cd.angle = 2 * math.atan(width / 2 / near)
    cd.shift_y = shift
    cam = bpy.data.objects.new("oeil", cd)
    cam.location = (x, y, z)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("noir")
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    return sc


def shoot(sc, name):
    sc.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("VITRINE", name, flush=True)


def shell(wall, look, floor):
    walls = material("mur", wall, 0.85, paper(look))
    white = material("blanc", (0.74, 0.71, 0.64), 0.8)
    box("sol", (-W / 2, 0, -0.1), (W / 2, D, 0), material("sol", (0.3, 0.2, 0.1), 0.3, ground(floor)))
    box("plafond", (-W / 2, 0, H), (W / 2, D, H + 0.1), white)
    box("gauche", (-W / 2 - 0.1, 0, 0), (-W / 2, D, H), walls)
    box("droite", (W / 2, 0, 0), (W / 2 + 0.1, D, H), walls)
    box("fond", (-W / 2, D, 0), (W / 2, D + 0.1, H), walls)
    box("moulure", (-W / 2, D - 0.05, H - 0.12), (W / 2, D, H), white)


def bakery():
    shell((0.80, 0.74, 0.60), "tiles", "tiles")
    wood = material("bois", (0.26, 0.13, 0.05), 0.45)
    dark = material("peint", (0.03, 0.10, 0.07), 0.4)
    marble = material("marbre", (0.72, 0.70, 0.66), 0.2)
    glass = material("verre", (0.9, 0.95, 0.95), 0.05)
    glass.node_tree.nodes["Principled BSDF"].inputs["Transmission Weight"].default_value = 1.0
    brown, blond, flour = crust("cuit"), crust("blond", (0.50, 0.24, 0.07), (0.82, 0.56, 0.25)), crust("farine", (0.72, 0.50, 0.25), (0.88, 0.78, 0.60), 20)
    rnd = random.Random(4)
    for z in (0.95, 1.40, 1.85, 2.28):                      # étagères à pain contre le mur du fond
        box("planche", (-4.4, D - 0.42, z - 0.03), (2.2, D - 0.02, z), wood)
        x = -4.2
        while x < 2.0:
            if z in (0.95, 1.85):
                loaf(x, D - 0.24, z + 0.075, 0.34, 0.20, rnd.uniform(-20, 20), 0, brown if rnd.random() < 0.6 else blond, flour, 3)
                x += 0.36
            else:
                loaf(x, D - 0.22, z + 0.06, 0.52, 0.12, rnd.uniform(-8, 8), 0, blond if rnd.random() < 0.6 else brown, flour, 5)
                x += 0.50
    for x in (-4.42, -2.2, 0.0, 2.2):
        box("montant", (x - 0.03, D - 0.44, 0.0), (x + 0.03, D - 0.02, 2.35), wood)
    for x in (2.75, 3.25, 3.75):                            # paniers de baguettes debout
        place("wicker_basket_02", x, D - 0.45, 0.72, rnd.uniform(0, 90), 1.7)
        for k in range(7):
            o = loaf(x + rnd.uniform(-0.12, 0.12), D - 0.45 + rnd.uniform(-0.10, 0.10), 1.20, 0.70, 0.07, rnd.uniform(0, 360), 78 + rnd.uniform(-6, 6), blond, flour, 6)
    box("socle", (2.4, D - 0.75, 0.0), (4.2, D - 0.1, 0.72), dark)
    box("comptoir", (-3.4, 2.0, 0.0), (2.6, 2.62, 0.90), dark)
    for x in range(8):
        box("panneau", (-3.3 + x * 0.74, 1.985, 0.14), (-2.72 + x * 0.74, 2.0, 0.78), wood)
    box("dessus", (-3.45, 1.95, 0.90), (2.65, 2.66, 0.94), marble)
    x = -3.2
    while x < 0.9:                                          # pâtisseries sous la verrière du comptoir
        kind = rnd.choice(["carrot_cake", "strawberry_chocolate_cake", "croissant", "croissant", "hamburger_buns"])
        place(kind, x, 2.22, 0.96, rnd.uniform(0, 360), 1.15)
        x += 0.34 if "cake" in kind else 0.24
    box("vitre", (-3.4, 1.98, 0.94), (1.1, 1.99, 1.26), glass)
    box("vitre", (-3.4, 1.98, 1.26), (1.1, 2.40, 1.27), glass)
    box("caisse", (1.55, 2.15, 0.94), (1.95, 2.5, 1.18), material("caisse", (0.10, 0.10, 0.11), 0.4))
    box("ardoise", (2.75, D - 0.03, 1.75), (3.95, D - 0.01, 2.45), material("ardoise", (0.02, 0.025, 0.022), 0.8))
    for k in range(5):
        box("craie", (2.85, D - 0.035, 2.32 - k * 0.12), (2.85 + rnd.uniform(0.45, 0.95), D - 0.03, 2.35 - k * 0.12), material("craie", (0.7, 0.68, 0.6), 0.9))
    return [-2.6, 0.0, 2.6], 2.3


def cafe():
    shell((0.62, 0.42, 0.20), "plain", "tiles")
    wood = material("bois", (0.17, 0.065, 0.028), 0.35)
    zinc = material("zinc", (0.50, 0.50, 0.50), 0.25)
    mirror = material("miroir", (0.55, 0.55, 0.52), 0.05)
    mirror.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 1.0
    rnd = random.Random(8)
    box("lambris", (-W / 2, D - 0.04, 0), (W / 2, D, 1.15), wood)
    box("lambris", (W / 2 - 0.04, 0, 0), (W / 2, D, 1.15), wood)
    box("lambris", (-W / 2, 0, 0), (-W / 2 + 0.04, D, 1.15), wood)
    box("miroir", (-3.9, D - 0.06, 1.25), (-0.4, D - 0.03, 2.45), mirror)
    colors = [(0.05, 0.12, 0.05), (0.20, 0.05, 0.02), (0.35, 0.22, 0.05), (0.02, 0.05, 0.10), (0.45, 0.42, 0.35), (0.25, 0.02, 0.02)]
    glassy = [material("bouteille", c, 0.08) for c in colors]
    label = material("etiquette", (0.70, 0.64, 0.50), 0.8)
    for z in (1.30, 1.72, 2.12):
        box("etagere", (-3.95, D - 0.30, z - 0.03), (-0.35, D - 0.04, z), wood)
        x = -3.85
        while x < -0.45:
            r = rnd.uniform(0.032, 0.045)
            h = rnd.uniform(0.17, 0.22)
            mat = rnd.choice(glassy)
            for radius, z0, z1 in ((r, 0, h), (r * 0.36, h, h + 0.09)):
                bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=z1 - z0, location=(x, D - 0.17, z + (z0 + z1) / 2), vertices=14)
                bpy.context.object.data.materials.append(mat)
                bpy.ops.object.shade_smooth()
            bpy.ops.mesh.primitive_cylinder_add(radius=r + 0.001, depth=h * 0.45, location=(x, D - 0.17, z + h * 0.45), vertices=14)
            bpy.context.object.data.materials.append(label)
            x += r * 2 + rnd.uniform(0.02, 0.07)
    box("comptoir", (-4.1, 2.55, 0.0), (-0.3, 3.10, 1.05), wood)
    for k in range(6):
        box("panneau", (-4.0 + k * 0.62, 2.53, 0.18), (-3.5 + k * 0.62, 2.55, 0.90), material("panneau", (0.24, 0.10, 0.04), 0.35))
    box("zinc", (-4.15, 2.48, 1.05), (-0.25, 3.15, 1.10), zinc)
    box("machine", (-2.0, 2.8, 1.10), (-1.3, 3.08, 1.52), material("inox", (0.6, 0.6, 0.6), 0.2))
    box("machine", (-2.05, 2.74, 1.44), (-1.25, 3.1, 1.60), material("rouge", (0.35, 0.02, 0.02), 0.25))
    for x, y, turn in [(-3.3, 2.1, 5), (-2.5, 2.1, -10), (-1.0, 2.15, 20)]:
        for z0, z1, r in ((0.0, 0.03, 0.18), (0.03, 0.72, 0.025), (0.72, 0.78, 0.17)):
            bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=z1 - z0, location=(x, y, (z0 + z1) / 2), vertices=20)
            bpy.context.object.data.materials.append(wood if z0 > 0.5 else zinc)
    for x, y in [(1.1, 2.3), (3.2, 1.6), (3.0, 3.3)]:
        place("round_wooden_table_01", x, y, 0, rnd.uniform(0, 90), 0.62)
        for k in range(3):
            a = k * 2.1 + rnd.uniform(-0.3, 0.3)
            place("dining_chair_02", x + math.cos(a) * 0.68, y + math.sin(a) * 0.68, 0, math.degrees(a) + 90 + rnd.uniform(-15, 15), 0.95)
    for x, z, name in [(0.7, 1.75, "fancy_picture_frame_01"), (1.9, 1.8, "hanging_picture_frame_01"), (3.0, 1.75, "fancy_picture_frame_02"), (4.0, 1.8, "hanging_picture_frame_02")]:
        pivot, new = place(name, x, D - 0.05, z, 0, 1.2)
        low, top = height_of(new)
        pivot.location.z += z - (low + top) / 2
    return [-3.0, 0.4, 3.0], 2.1


def room(kind):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lamps, drop = bakery() if kind else cafe()
    for x in lamps:
        pivot, new = place("hanging_industrial_lamp", x, 2.0, 0, 0, 0.7)
        low, top = height_of(new)
        pivot.location.z += H - top
    sc = camera(0, -CAM, H / 2, W, CAM, (1536, 512))
    sc.render.pixel_aspect_x = (W / 1536) / (H / 512)
    day = lights(True, [("AREA", (x, -0.05, 1.5), (2.7, 1.8), 85.0, (0.82, 0.91, 1.0)) for x in (-3.1, 3.1)])
    warm = (1.0, 0.72, 0.42) if kind else (1.0, 0.60, 0.30)
    night = lights(False, [("POINT", (x, 2.0, drop - 0.55), 0.09, 62.0, warm) for x in lamps] + [("POINT", (0.0, 0.8, 2.5), 0.3, 30.0, warm)])
    for name, on, off in (("jour", day, night), ("soir", night, day)):
        for o in on:
            o.hide_render = False
        for o in off:
            o.hide_render = True
        shoot(sc, f"salle{kind}_{name}")


def stall(k):
    """Étalage : 2,8 m de large ; la base de l'image est l'appui de la vitrine."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rnd = random.Random(20 + k)
    wood = material("bois", (0.36, 0.20, 0.09), 0.5)
    cloth = material("nappe", (0.72, 0.70, 0.64), 0.9)
    box("tablette", (-1.4, -0.32, -0.05), (1.4, 0.32, 0.0), wood)
    if k < 2:
        brown, blond, flour = crust("cuit"), crust("blond", (0.50, 0.24, 0.07), (0.82, 0.56, 0.25)), crust("farine", (0.72, 0.50, 0.25), (0.88, 0.78, 0.60), 20)
        box("gradin", (-1.4, 0.04, 0.0), (1.4, 0.32, 0.17), cloth)
        x = -1.24
        while x < 1.25:
            if (k == 0) == (x < 0.1):
                for j in range(2):
                    place("croissant", x + rnd.uniform(-0.02, 0.02), -0.20 + j * 0.13, 0.005, rnd.uniform(-25, 25), 1.0)
                x += 0.215
            else:
                name = rnd.choice(["carrot_cake", "strawberry_chocolate_cake", "strawberry_chocolate_cake"])
                bpy.ops.mesh.primitive_cylinder_add(radius=0.15, depth=0.012, location=(x + 0.05, -0.15, 0.05), vertices=32)
                bpy.context.object.data.materials.append(cloth)
                place(name, x + 0.05, -0.15, 0.057, rnd.uniform(0, 360), 1.12)
                x += 0.36
        x = -1.2
        while x < 1.25:
            pick = rnd.random()
            if pick < 0.40:
                place("wicker_basket_01", x + 0.08, 0.17, 0.17, rnd.uniform(-10, 10), 1.0)
                for j in range(5):
                    loaf(x + 0.08 + rnd.uniform(-0.10, 0.10), 0.17 + rnd.uniform(-0.05, 0.05), 0.28 + j * 0.012, 0.26, 0.12, rnd.uniform(-40, 40), rnd.uniform(-12, 12), rnd.choice([brown, blond]), flour, 3)
                x += 0.46
            elif pick < 0.75:
                loaf(x + 0.05, 0.15, 0.26, 0.36, 0.25, rnd.uniform(-20, 20), 0, brown, flour, 4)
                x += 0.40
            else:
                place("wicker_basket_02", x, 0.18, 0.17, rnd.uniform(0, 90), 1.15)
                for j in range(6):
                    loaf(x + rnd.uniform(-0.07, 0.07), 0.18 + rnd.uniform(-0.05, 0.05), 0.46, 0.60, 0.065, rnd.uniform(0, 360), 80 + rnd.uniform(-8, 8), blond, flour, 6)
                x += 0.33
    else:
        place("standing_chalkboard_01", -0.9 if k == 2 else 0.9, 0.05, 0.0, 8 if k == 2 else -10, 0.62)
        for x in ((0.95, 0.2, -0.25) if k == 2 else (-1.0, -0.6, 0.15)):
            place("wine_bottles_01", x, rnd.uniform(-0.1, 0.1), 0.0, rnd.uniform(0, 90), 1.0)
        place("potted_plant_04" if k == 2 else "potted_plant_01", 0.55 if k == 2 else -0.2, 0.1, 0.0, 30, 0.62 if k == 2 else 0.42)
        place("tea_set_01", -0.2 if k == 2 else 0.35, -0.08, 0.0, 20, 1.0)
        place("wicker_basket_01", 1.18 if k == 2 else -1.22, -0.05, 0.0, 10, 0.9)
        for j in range(6):
            place("lemon" if k == 2 else "food_apple_01", (1.18 if k == 2 else -1.22) + rnd.uniform(-0.1, 0.1), -0.05 + rnd.uniform(-0.07, 0.07), 0.08 + 0.02 * (j % 3), rnd.uniform(0, 360), 1.0)
    # l'œil est 45 cm au-dessus de l'étalage, à 3 m ; l'image couvre de -0,05 à 1,35 m
    sc = camera(0, -3.0, 0.45, 2.8, 3.0, (1024, 512), (0.65 - 0.45) / 2.8)
    sc.render.film_transparent = True
    sc.render.image_settings.color_mode = "RGBA"
    lights(True, [("AREA", (0, -0.9, 1.5), (2.6, 1.2), 26.0, (1.0, 0.97, 0.92)), ("AREA", (0, -2.0, 0.6), (3.0, 1.6), 22.0, (0.86, 0.93, 1.0)),
        ("POINT", (0.8, -0.3, 1.25), 0.1, 5.0, (1.0, 0.85, 0.6))])
    shoot(sc, f"etal{k}")


for job in sys.argv[3:] or ["salle0", "salle1", "etal0", "etal1", "etal2", "etal3"]:
    (stall if job.startswith("etal") else room)(int(job[-1]))
