"""Pièces de maison vues par la fenêtre : huit intérieurs meublés, calculés une fois avec Blender (Cycles).

Chaque image est prise depuis le milieu de la façade, à 3,60 m en avant, si bien que l'ouverture remplit tout le cadre :
le shader des fenêtres (projet/scripts/world/pane.gdshader) y retrouve n'importe quel point de la pièce.
Usage : python3 pieces_maisons.py <dossier des modèles Poly Haven> <dossier de sortie> [numéros]
"""
import math
import os
import random
import sys

import bpy
import mathutils

SRC, OUT = sys.argv[1], sys.argv[2]
W, D, H = 3.6, 3.6, 2.6
CAM = 3.6
SIZE = 512

ROOMS = [
    # salon aux fleurs
    dict(wall=(0.62, 0.50, 0.33), paper="stripes", floor="wood", lamp="Chandelier_02", items=[
        ("Sofa_01", -0.55, 3.0, 0, 180), ("CoffeeTable_01", -0.4, 1.95, 0, 0), ("fancy_picture_frame_01", -0.5, 3.57, 1.55, 0),
        ("vintage_grandfather_clock_01", 1.35, 3.35, 0, 0), ("ArmChair_01", 1.15, 2.2, 0, 115)]),
    # cuisine
    dict(wall=(0.72, 0.68, 0.52), paper="tiles", floor="tiles", lamp="hanging_industrial_lamp", items=[
        ("electric_stove", -1.35, 3.25, 0, 0), ("painted_wooden_cabinet", 0.0, 3.3, 0, 0), ("round_wooden_table_01", 0.35, 1.75, 0, 0),
        ("painted_wooden_chair_01", -0.45, 1.8, 0, 90), ("painted_wooden_chair_01", 1.15, 1.9, 0, -95), ("Television_01", 1.45, 3.2, 0.9, -20),
        ("hanging_picture_frame_01", 1.0, 3.57, 1.7, 0)]),
    # chambre
    dict(wall=(0.42, 0.50, 0.58), paper="flowers", floor="wood", lamp="modern_ceiling_lamp_01", items=[
        ("vintage_day_bed", 0.45, 2.7, 0, 90), ("ClassicNightstand_01", -1.0, 3.2, 0, 0), ("GothicCommode_01", -1.45, 1.9, 0, 90),
        ("hanging_picture_frame_02", 0.5, 3.57, 1.6, 0), ("ornate_mirror_01", -1.77, 1.9, 1.5, 90)]),
    # salle à manger
    dict(wall=(0.50, 0.18, 0.13), paper="wainscot", floor="wood", lamp="Chandelier_02", items=[
        ("dining_table", 0.0, 2.0, 0, 0), ("WoodenChair_01", -0.75, 1.55, 0, 20), ("WoodenChair_01", 0.7, 2.55, 0, 190), ("vintage_cabinet_01", -0.9, 3.25, 0, 0),
        ("fancy_picture_frame_02", 0.75, 3.57, 1.6, 0), ("antique_ceramic_vase_01", 0.0, 2.0, 0.76, 0)]),
    # bibliothèque
    dict(wall=(0.30, 0.36, 0.25), paper="plain", floor="wood", lamp="modern_ceiling_lamp_01", items=[
        ("wooden_bookshelf_worn", -0.95, 3.35, 0, 0), ("wooden_bookshelf_worn", 0.35, 3.35, 0, 0), ("ArmChair_01", 0.95, 2.1, 0, 150),
        ("side_table_01", 0.15, 1.9, 0, 0), ("potted_plant_02", -1.45, 1.6, 0, 0)]),
    # séjour des années 90
    dict(wall=(0.70, 0.66, 0.58), paper="flowers", floor="carpet", lamp="hanging_industrial_lamp", items=[
        ("sofa_02", 0.2, 3.05, 0, 180), ("Television_01", -1.35, 2.3, 0.62, 70), ("drawer_cabinet", -1.4, 2.3, 0, 90), ("CoffeeTable_01", 0.3, 1.9, 0, 5),
        ("hanging_picture_frame_01", 0.0, 3.57, 1.65, 0), ("hanging_picture_frame_02", 0.8, 3.57, 1.6, 0), ("potted_plant_01", 1.45, 3.1, 0, 0)]),
    # entrée, porte entrouverte
    dict(wall=(0.68, 0.62, 0.46), paper="wainscot", floor="tiles", lamp="modern_ceiling_lamp_01", door=0.5, items=[
        ("side_table_01", -1.3, 3.2, 0, 0), ("ornate_mirror_01", -1.2, 3.57, 1.45, 0), ("WoodenChair_01", 1.35, 3.0, 0, 200), ("antique_ceramic_vase_01", -1.3, 3.2, 0.72, 0)]),
    # chambre d'enfant, claire
    dict(wall=(0.74, 0.74, 0.70), paper="stripes", floor="wood", lamp="hanging_industrial_lamp", items=[
        ("painted_wooden_cabinet", -1.0, 3.25, 0, 0), ("vintage_day_bed", 0.85, 2.6, 0, 90), ("painted_wooden_table", -1.3, 1.9, 0, 90), ("fancy_picture_frame_01", 0.7, 3.57, 1.6, 0),
        ("hanging_picture_frame_02", -0.1, 3.57, 1.65, 0)]),
]


def material(name, color, rough=0.8, build=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    if build:
        build(nt, b, color)
    return m


def paper(kind):
    def build(nt, b, color):
        co = nt.nodes.new("ShaderNodeTexCoord")
        dark = tuple(c * 0.72 for c in color)
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.inputs["A"].default_value = (*color, 1)
        mix.inputs["B"].default_value = (*dark, 1)
        if kind == "stripes":
            w = nt.nodes.new("ShaderNodeTexWave")
            w.inputs["Scale"].default_value = 3.2
            mp = nt.nodes.new("ShaderNodeMapping")
            mp.inputs["Rotation"].default_value = (0, 0, math.radians(45))
            nt.links.new(co.outputs["Object"], mp.inputs["Vector"])
            nt.links.new(mp.outputs["Vector"], w.inputs["Vector"])
            nt.links.new(w.outputs["Fac"], mix.inputs["Factor"])
        elif kind == "flowers":
            v = nt.nodes.new("ShaderNodeTexVoronoi")
            v.inputs["Scale"].default_value = 9.0
            v.inputs["Randomness"].default_value = 0.35
            r = nt.nodes.new("ShaderNodeMath")
            r.operation = "LESS_THAN"
            r.inputs[1].default_value = 0.26
            nt.links.new(co.outputs["Object"], v.inputs["Vector"])
            nt.links.new(v.outputs["Distance"], r.inputs[0])
            nt.links.new(r.outputs[0], mix.inputs["Factor"])
        elif kind == "tiles":
            t = nt.nodes.new("ShaderNodeTexBrick")
            t.offset = 0.0
            t.inputs["Scale"].default_value = 3.0
            t.inputs["Mortar Size"].default_value = 0.012
            nt.links.new(co.outputs["Generated"], t.inputs["Vector"])
            t.inputs["Color1"].default_value = (*color, 1)
            t.inputs["Color2"].default_value = (*(c * 1.08 for c in color), 1)
            t.inputs["Mortar"].default_value = (*dark, 1)
            nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
            return
        else:
            n = nt.nodes.new("ShaderNodeTexNoise")
            n.inputs["Scale"].default_value = 2.0
            nt.links.new(co.outputs["Object"], n.inputs["Vector"])
            nt.links.new(n.outputs["Fac"], mix.inputs["Factor"])
        nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    return build


def ground(kind):
    def build(nt, b, color):
        co = nt.nodes.new("ShaderNodeTexCoord")
        t = nt.nodes.new("ShaderNodeTexBrick")
        if kind == "wood":
            t.inputs["Scale"].default_value = 1.0
            t.inputs["Brick Width"].default_value = 1.1
            t.inputs["Row Height"].default_value = 0.11
            t.inputs["Mortar Size"].default_value = 0.002
            t.inputs["Color1"].default_value = (0.30, 0.16, 0.07, 1)
            t.inputs["Color2"].default_value = (0.20, 0.10, 0.045, 1)
            t.inputs["Mortar"].default_value = (0.05, 0.03, 0.02, 1)
        elif kind == "tiles":
            t.offset = 0.0
            t.inputs["Scale"].default_value = 1.0
            t.inputs["Brick Width"].default_value = 0.3
            t.inputs["Row Height"].default_value = 0.3
            t.inputs["Mortar Size"].default_value = 0.004
            t.inputs["Color1"].default_value = (0.42, 0.15, 0.08, 1)
            t.inputs["Color2"].default_value = (0.36, 0.13, 0.07, 1)
            t.inputs["Mortar"].default_value = (0.35, 0.30, 0.25, 1)
        else:
            b.inputs["Base Color"].default_value = (0.24, 0.11, 0.07, 1)
            return
        nt.links.new(co.outputs["Object"], t.inputs["Vector"])
        nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    return build


def box(name, low, high, mat):
    c = [(a + b) / 2 for a, b in zip(low, high)]
    bpy.ops.mesh.primitive_cube_add(size=1, location=c)
    o = bpy.context.object
    o.name = name
    o.scale = [b - a for a, b in zip(low, high)]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(mat)
    return o


def place(model, x, y, z, turn, scale=1.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=f"{SRC}/{model}/{model}.gltf")
    new = [o for o in bpy.data.objects if o not in before]
    roots = [o for o in new if o.parent is None]
    pivot = bpy.data.objects.new("pivot", None)
    bpy.context.scene.collection.objects.link(pivot)
    for r in roots:
        r.parent = pivot
    pivot.location = (x, y, z)
    pivot.rotation_euler = (0, 0, math.radians(turn))
    pivot.scale = (scale,) * 3
    return pivot, new


def height_of(objects):
    top = -9.0
    low = 9.0
    bpy.context.view_layer.update()
    for o in objects:
        if o.type == "MESH":
            for c in o.bound_box:
                q = o.matrix_world @ mathutils.Vector(c)
                top = max(top, q.z)
                low = min(low, q.z)
    return low, top


def build(k):
    room = ROOMS[k]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(k)
    sc = bpy.context.scene
    walls = material("papier", room["wall"], 0.9, paper(room["paper"]))
    white = material("blanc", (0.74, 0.72, 0.66), 0.7)
    floor = material("sol", (0.3, 0.2, 0.1), 0.35, ground(room["floor"]))
    wood = material("boiserie", (0.30, 0.16, 0.08) if k % 2 else (0.66, 0.63, 0.55), 0.45)
    box("sol", (-W / 2, 0, -0.1), (W / 2, D, 0), floor)
    box("plafond", (-W / 2, 0, H), (W / 2, D, H + 0.1), white)
    box("gauche", (-W / 2 - 0.1, 0, 0), (-W / 2, D, H), walls)
    box("droite", (W / 2, 0, 0), (W / 2 + 0.1, D, H), walls)
    box("fond", (-W / 2, D, 0), (W / 2, D + 0.1, H), walls)
    for x0, x1, y0, y1 in [(-W / 2, W / 2, D - 0.02, D), (-W / 2, -W / 2 + 0.02, 0, D), (W / 2 - 0.02, W / 2, 0, D)]:
        box("plinthe", (x0, y0, 0), (x1, y1, 0.12), wood)
        box("corniche", (x0, y0 - (0.04 if y0 > 1 else 0), H - 0.07), (x1 + (0.04 if x0 < -1 and x1 < 0 else 0), y1, H), white)
        if room["paper"] == "wainscot":
            box("lambris", (x0, y0, 0.12), (x1, y1, 0.95), wood)
    if "door" in room:
        x = room["door"]
        box("porte", (x - 0.42, D - 0.05, 0), (x + 0.42, D - 0.01, 2.05), wood)
        for z0, z1 in [(0.2, 0.9), (1.05, 1.9)]:
            box("panneau", (x - 0.30, D - 0.065, z0), (x + 0.30, D - 0.045, z1), wood)
    for model, x, y, z, turn in room["items"]:
        pivot, new = place(model, x, y, z, turn)
        if "picture" in model or "mirror" in model:
            low, top = height_of(new)
            pivot.location.z += z - (low + top) / 2
    pivot, new = place(room["lamp"], 0.05, 1.75, 0, 0)
    low, top = height_of(new)
    if top - low > 1.0:
        pivot.scale = (1.0 / (top - low),) * 3
        low, top = height_of(new)
    pivot.location.z += H - top
    bulb = max(1.55, H - (top - low) - 0.10)
    ld = bpy.data.lights.new("ampoule", "POINT")
    ld.color = (1.0, 0.66, 0.36)
    ld.shadow_soft_size = 0.10
    lamp = bpy.data.objects.new("ampoule", ld)
    lamp.location = (0.05, 1.75, bulb)
    sc.collection.objects.link(lamp)
    wd = bpy.data.lights.new("fenetre", "AREA")
    wd.shape = "RECTANGLE"
    wd.size, wd.size_y = 1.3, 1.6
    wd.color = (0.80, 0.90, 1.0)
    win = bpy.data.objects.new("fenetre", wd)
    win.location = (0, -0.05, 1.5)
    win.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(win)
    win.visible_camera = False
    cd = bpy.data.cameras.new("oeil")
    cd.sensor_fit = "HORIZONTAL"
    cd.angle = 2 * math.atan(W / 2 / CAM)
    cam = bpy.data.objects.new("oeil", cd)
    cam.location = (0, -CAM, H / 2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.world = bpy.data.worlds.new("noir")
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.resolution_x = sc.render.resolution_y = SIZE
    sc.render.pixel_aspect_x = W / H
    sc.render.pixel_aspect_y = 1.0
    sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"
    for name, day, night in [("jour", 60.0, 0.0), ("soir", 0.0, 55.0)]:
        wd.energy = day
        ld.energy = night
        win.hide_render = day == 0.0
        lamp.hide_render = night == 0.0
        sc.render.filepath = os.path.join(OUT, f"piece{k}_{name}.png")
        bpy.ops.render.render(write_still=True)
        print("PIECE", k, name, flush=True)


if __name__ == "__main__":
    for k in [int(v) for v in sys.argv[3:]] or range(len(ROOMS)):
        build(k)
