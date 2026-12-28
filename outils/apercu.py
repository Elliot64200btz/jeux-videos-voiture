"""Rendu de contrôle (Cycles, processeur) des voitures fabriquées."""
import math
import os

import bpy
from mathutils import Vector

SKY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../projet/assets/sky/sky.hdr")


def render_preview(car, folder, views=None, size=(840, 474), samples=10):
    scene = bpy.context.scene
    c, k = car.c, car.k
    tire, cal = bpy.data.objects["tire"], bpy.data.objects["caliper"]
    before = set(bpy.data.objects)
    import jantes
    from jantes import rim_radius
    rim = jantes.build_rim(c["rim_style"]).build(sharp_angle=40)
    rr = rim_radius(c)
    for side in (1, -1):
        for ay in car.b.axles:
            for src in (tire, cal, rim):
                o = src.copy()
                o.location = (side * c["track"] / 2, ay, c["wheel_r"])
                o.rotation_euler = (0, 0, 0 if side > 0 else math.pi)
                if src is rim:
                    o.scale = (c["tire_w"], rr, rr)
                scene.collection.objects.link(o)
    for o in (tire, cal, rim, bpy.data.objects["turbo"], bpy.data.objects["far"]):
        o.hide_render = True
    for o in bpy.data.objects:
        if o.name.startswith("sous_"):               # ne se voit que pièce démontée
            o.hide_render = True
    if not k.get("spoiler"):
        bpy.data.objects["spoiler"].hide_render = True
    bpy.ops.mesh.primitive_plane_add(size=60)
    fm = bpy.data.materials.new("sol")
    fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.20, 0.205, 1)
    bpy.context.object.data.materials.append(fm)
    w = bpy.data.worlds.new("w")
    scene.world = w
    w.use_nodes = True
    env = w.node_tree.nodes.new("ShaderNodeTexEnvironment")
    env.image = bpy.data.images.load(SKY)
    w.node_tree.links.new(env.outputs[0], w.node_tree.nodes["Background"].inputs[0])
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.1
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.5, 0.02
    sun.rotation_euler = (math.radians(42), math.radians(28), 0)
    scene.collection.objects.link(sun)
    cam = bpy.data.cameras.new("cam")
    cam.clip_start = 0.02
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.transparent_max_bounces = 24
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.view_settings.view_transform = "Standard"
    s = c["length"] / 3.6
    eye = car.info["eye"]
    all_views = {
        "avant": ((3.0 * s, 4.7 * s, 1.35), (0, 0.15, 0.56), 60), "cote": ((9.5 * s, 0.0, 1.0), (0, 0, 0.66), 72),
        "arriere": ((3.0 * s, -4.9 * s, 1.55), (0, -0.15, 0.58), 60), "face": ((0, 9 * s, 0.9), (0, 0, 0.66), 95),
        "volant": ((eye[0], -eye[2], eye[1]), (eye[0] + 0.05, -eye[2] + 2.0, eye[1] - 0.75), 19),
        "habitacle": ((0.95, 1.5, 1.75), (-0.15, -0.1, 0.62), 40),
        "moteur": ((0.55, c["nose"] + 0.65, 1.75), (0.0, c["nose"] - 0.62, 0.62), 42),
        "coffre": ((0.9, c["tail"] - 1.2, 1.7), (0, c["tail"] + 0.4, 0.6), 40),
        "auvent": ((0.75, c["windshield"]["base"][0] + 0.95, 1.55), (0.35, c["windshield"]["base"][0], 0.90), 60),
        "lunette": ((1.5, c["tail"] - 0.95, 1.35), (0.62, c["tail"] + 0.25, 0.92), 70),
        "bouclier": ((1.5, c["tail"] - 1.1, 0.75), (0.55, c["tail"] + 0.2, 0.52), 60),
        "phare": ((1.15, c["nose"] + 0.75, 0.95), (0.45, c["nose"] - 0.25, 0.60), 60),
    }
    for vn in (views.split(",") if views else ["avant", "cote", "arriere", "volant", "moteur"]):
        pos, target, lens = all_views[vn]
        hide = []
        if vn == "moteur":
            hide = ["hood"]
        elif vn == "habitacle":
            hide = ["body", "door_r", "door_l", "hood", "windshield"]
        elif vn == "coffre":
            hide = ["trunk"]
        for h in hide:
            if h in bpy.data.objects:
                bpy.data.objects[h].hide_render = True
        co.location = pos
        cam.lens = lens
        co.rotation_euler = (Vector(target) - co.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{folder}/{car.name}_{vn}.png"
        bpy.ops.render.render(write_still=True)
        for h in hide:
            if h in bpy.data.objects:
                bpy.data.objects[h].hide_render = False
