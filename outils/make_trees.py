"""Fabrique les arbres et l'herbe du jeu à partir de photos de feuilles et d'écorce
(ambientCG, licence CC0).

Usage : python3 make_trees.py <dossier des textures ambientCG> <dossier de sortie>
"""
import math
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageEnhance

SOURCE, OUT = sys.argv[1], sys.argv[2]


# ---------------------------------------------------------------------------
# Textures : rameaux de feuilles et touffes d'herbe
# ---------------------------------------------------------------------------

def cut_leaves(name):
    """Découpe chaque feuille de la planche (colonne par colonne, puis ligne)."""
    color = Image.open(f"{SOURCE}/{name}/{name}_1K-JPG_Color.jpg").convert("RGB")
    alpha = Image.open(f"{SOURCE}/{name}/{name}_1K-JPG_Opacity.jpg").convert("L")
    full = color.convert("RGBA")
    full.putalpha(alpha.point(lambda a: 255 if a > 110 else 0))
    mask = full.getchannel("A")
    w, h = mask.size

    def runs(profile, gap=4):
        out, start, last = [], None, None
        for i, v in enumerate(profile):
            if v:
                if start is None:
                    start = i
                last = i
            elif start is not None and i - last > gap:
                out.append((start, last + 1))
                start = None
        if start is not None:
            out.append((start, last + 1))
        return out

    cols = runs([mask.crop((x, 0, x + 1, h)).getbbox() is not None for x in range(w)])
    leaves = []
    for x0, x1 in cols:
        strip = mask.crop((x0, 0, x1, h))
        for y0, y1 in runs([strip.crop((0, y, x1 - x0, y + 1)).getbbox() is not None for y in range(h)]):
            if x1 - x0 > 60 and y1 - y0 > 60:
                leaves.append(full.crop((x0, y0, x1, y1)))
    return leaves


def natural(im, target):
    """Ramène la photo d'une feuille au vert moyen voulu, sans perdre ses nervures."""
    px = np.asarray(im.convert("RGBA")).astype(np.float32) / 255.0
    rgb, alpha = px[..., :3] ** 2.2, px[..., 3:]
    on = alpha[..., 0] > 0.5
    mean = rgb[on].mean(0)
    want = (np.array(target, np.float32) / 255.0) ** 2.2
    detail = rgb.mean(-1, keepdims=True) / mean.mean()
    out = want * (0.35 * rgb / mean + 0.65 * detail)
    out = np.clip(out, 0, 1) ** (1 / 2.2)
    return Image.fromarray((np.concatenate([out, alpha], -1) * 255).astype(np.uint8), "RGBA")


def spray(leaves, seed, path, target, leaf=(0.046, 0.068), size=1024, twigs=34, wide=0.43):
    """Un rameau vu à plat : une tige souple, des brindilles alternées et leurs petites feuilles rangées de part et d'autre."""
    rng = random.Random(seed)
    leaves = [natural(im, target) for im in leaves]
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    spots = []

    def walk(start, angle, length, level):
        n = max(3, int(length / (size * 0.027)))
        at, turn, points = Vector(start), angle, [Vector(start)]
        for k in range(n):
            turn += rng.gauss(0, 0.07)
            at = at + Vector((math.sin(turn), -math.cos(turn))) * length / n
            points.append(at)
            side = 1 if k % 2 else -1
            spots.append((at, turn + side * rng.uniform(0.55, 1.15)))
            if level == 1 and 1 < k < n - 1 and rng.random() < 0.78:
                walk(at, turn - side * rng.uniform(0.5, 0.95), length * rng.uniform(0.24, 0.42), 2)
        spots.append((at, turn + rng.uniform(-0.2, 0.2)))
        for a, b in zip(points, points[1:]):
            draw.line([tuple(a), tuple(b)], fill=(70, 58, 40, 255), width=3 if level == 1 else 2)
    at, turn = Vector((size * 0.5, size * 0.995)), rng.uniform(-0.05, 0.05)
    for k in range(twigs):
        turn += rng.gauss(0, 0.045) - 0.12 * turn
        to = at + Vector((math.sin(turn), -math.cos(turn))) * size * 0.80 / twigs
        draw.line([tuple(at), tuple(to)], fill=(66, 54, 38, 255), width=max(3, int(9 * (1 - k / twigs))))
        at = to
        f = k / (twigs - 1)
        if k > 2:                                   # feuilles du milieu, pour ne pas laisser la tige nue
            for _ in range(3):
                spots.append((at + Vector((rng.gauss(0, 1), rng.gauss(0, 1))) * size * 0.020, turn + rng.uniform(-1.5, 1.5)))
        if k > 1 and rng.random() < 0.88:
            side = 1 if k % 2 else -1
            reach = size * wide * math.sin(math.pi * (0.14 + 0.78 * f)) * rng.uniform(0.62, 1.05)
            walk(at, turn + side * rng.uniform(0.70, 1.15) * (1.0 - 0.15 * f), reach, 1)
    walk(at, turn, size * 0.08, 2)
    rng.shuffle(spots)
    for i, (at, turn) in enumerate(spots):
        im = rng.choice(leaves)
        f = i / len(spots)
        tall = size * rng.uniform(*leaf)
        im = im.resize((max(3, int(im.width * tall / im.height * rng.uniform(0.45, 1.0))), max(4, int(tall))), Image.LANCZOS)
        im = ImageEnhance.Brightness(im).enhance(lerp(0.46, 1.12, f ** 0.8) * rng.uniform(0.82, 1.18))
        half = im.height + 2
        canvas = Image.new("RGBA", (half * 2, half * 2), (0, 0, 0, 0))
        canvas.paste(im, (half - im.width // 2, 2), im)
        canvas = canvas.rotate(-math.degrees(turn), resample=Image.BICUBIC)
        x, y = min(max(int(at.x) - half, 0), size - half * 2), min(max(int(at.y) - half, 0), size - half * 2)
        img.alpha_composite(canvas, (x, y))
    cover = np.asarray(img.getchannel("A")).mean() / 255
    print(f"rameau : {len(spots)} feuilles, {cover:.0%} de la surface")
    bleed(img).save(path, optimize=True)


def bleed(img):
    """Étale la couleur des feuilles sous les pixels transparents : pas de liseré clair ou noir de loin."""
    px = np.asarray(img).astype(np.float32)
    rgb, alpha = px[..., :3] * (px[..., 3:] / 255.0), px[..., 3:] / 255.0
    fill, weight = rgb.copy(), alpha.copy()
    out = np.where(alpha > 0.02, rgb / np.maximum(alpha, 1e-3), 0.0)
    known = alpha[..., 0] > 0.02
    h, w = known.shape
    while h > 1:
        fill = fill.reshape(h // 2, 2, w // 2, 2, 3).sum((1, 3))
        weight = weight.reshape(h // 2, 2, w // 2, 2, 1).sum((1, 3))
        h, w = h // 2, w // 2
        k = px.shape[0] // h
        big = np.repeat(np.repeat(fill / np.maximum(weight, 1e-3), k, 0), k, 1)
        has = np.repeat(np.repeat(weight[..., 0] > 0.02, k, 0), k, 1)
        put = has & ~known
        out[put] = big[put]
        known |= put
    return Image.fromarray(np.concatenate([np.clip(out, 0, 255), px[..., 3:]], -1).astype(np.uint8), "RGBA")


def geranium(leaves, path, seed=12, size=512):
    """Plante de jardinière : petites feuilles rondes et boules de fleurs rouges."""
    rng = random.Random(seed)
    leaves = [natural(im, (62, 92, 42)) for im in leaves]
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    for i in range(190):
        f = i / 190
        x, y = rng.gauss(0.5, 0.20), rng.uniform(0.38, 0.95)
        im = rng.choice(leaves)
        tall = int(size * rng.uniform(0.09, 0.15))
        im = im.resize((max(3, int(tall * rng.uniform(0.7, 1.1))), tall), Image.LANCZOS)
        im = ImageEnhance.Brightness(im).enhance(lerp(0.40, 1.15, f)).rotate(rng.uniform(0, 360), expand=True)
        px, py = int(min(0.93, max(0.03, x)) * size) - im.width // 2, int(y * size) - im.height // 2
        img.alpha_composite(im, (min(max(px, 0), size - im.width), min(max(py, 0), size - im.height)))
    for _ in range(17):
        cx, cy = size * min(0.9, max(0.1, rng.gauss(0.5, 0.2))), size * rng.uniform(0.10, 0.62)
        draw.line([(cx, cy), (cx + rng.uniform(-20, 20), cy + size * 0.24)], fill=(70, 96, 48, 255), width=3)
        r = size * rng.uniform(0.045, 0.065)
        for k in range(60):
            a, d = rng.uniform(0, 6.283), r * math.sqrt(rng.random())
            x, y, w = cx + math.cos(a) * d, cy + math.sin(a) * d * 0.85, size * rng.uniform(0.008, 0.014)
            v = rng.uniform(0.55, 1.1) * (1.0 - 0.35 * (y - cy) / r)
            draw.ellipse([x - w, y - w, x + w, y + w], fill=(min(255, int(196 * v)), int(26 * v), int(30 * v), 255))
    bleed(img).save(path, optimize=True)


def grass_cell(kind, seed, size=512):
    """Une case d'herbe. Rouge = clarté du brin, vert = part de paille, bleu = hauteur ; la couleur vient du sol.
    kind : « touffe » (sauvage), « gazon » (brins serrés d'un bord à l'autre), « blé » (tiges et épis)."""
    rng = random.Random(seed)
    big = size * 3
    img = Image.new("RGBA", (big, big), (150, 40, 0, 0))
    draw = ImageDraw.Draw(img)
    blades = []
    if kind == "touffe":
        for _ in range(165):
            x = rng.gauss(0.5, 0.17)
            if not 0.06 < x < 0.94:
                continue
            edge = 1.0 - (abs(x - 0.5) / 0.5) ** 2
            blades.append((x, rng.uniform(0.25, 0.62) + (rng.random() < 0.28) * rng.uniform(0.1, 0.34) * edge,
                           (x - 0.5) * rng.uniform(0.1, 0.8) + rng.gauss(0, 0.10), rng.uniform(0.0036, 0.0074)))
    elif kind == "gazon":
        n = 150
        for k in range(n):
            x = (k + rng.random()) / n
            blades.append((x, 0.36 + 0.56 * rng.betavariate(1.7, 2.2), rng.gauss(0, 0.085), rng.uniform(0.0046, 0.0092)))
    else:
        for k in range(46):
            x = (k + rng.random()) / 46
            blades.append((x, rng.uniform(0.70, 0.86), rng.gauss(0, 0.028), rng.uniform(0.0030, 0.0042)))
        for k in range(52):
            blades.append((rng.random(), rng.uniform(0.35, 0.68), rng.gauss(0, 0.09), rng.uniform(0.0044, 0.0074)))
    blades.sort(key=lambda b: -b[1])
    for x, height, lean, thick in blades:
        width = big * thick
        light = rng.uniform(0.50, 1.18) * (0.78 + 0.35 * (1 - height))
        straw = 0.75 if rng.random() < (0.16 if kind == "touffe" else 0.08) else rng.uniform(0.0, 0.28)
        last = None
        for shift in ((0.0,) if kind == "touffe" else (-1.0, 0.0, 1.0)):       # le gazon et le blé se raccordent bord à bord
            if shift and not (x + lean + shift > -0.08 and x + lean + shift < 1.08):
                continue
            last = None
            for k in range(15):
                f = k / 14
                px = big * (x + shift + lean * f ** 2.2)
                py = big * (1.0 - height * (f - 0.12 * abs(lean) * f ** 3))
                w = width * (1.0 - f ** 1.7) + 0.7
                if last:
                    tone = (min(255, int(150 * light * (0.70 + 0.55 * f))), int(255 * min(1.0, straw + 0.25 * f * f)), int(255 * height * f), 255)
                    draw.polygon([(last[0] - last[2], last[1]), (last[0] + last[2], last[1]), (px + w, py), (px - w, py)], fill=tone)
                last = (px, py, w)
            if kind == "blé" and height > 0.695 and thick < 0.0043:                                 # épi barbu
                way = 1 if lean > 0 else -1
                for q in range(9):
                    ex, ey = last[0] + way * q * big * 0.0011, last[1] - q * big * 0.0075
                    for s in (-1, 1):
                        draw.line([(ex, ey), (ex + s * big * 0.010, ey - big * 0.030)], fill=(int(178 * light), 200, int(255 * height), 255), width=2)
                    draw.ellipse([ex - big * 0.0062, ey - big * 0.0075, ex + big * 0.0062, ey + big * 0.0075],
                                 fill=(min(255, int((150 + 14 * (q % 3)) * light)), 205, int(255 * height), 255))
        if kind == "touffe" and height > 0.72 and rng.random() < 0.6:            # épillet
            for q in range(7):
                ex, ey = last[0] - q * big * 0.0016 * (1 if lean > 0 else -1), last[1] + q * big * 0.008
                draw.ellipse([ex - big * 0.004, ey - big * 0.006, ex + big * 0.004, ey + big * 0.006], fill=(int(140 * light), 215, int(255 * height), 255))
    return bleed(img.resize((size, size), Image.LANCZOS))


def grass_tuft(path):
    """Quatre cases : touffe sauvage, gazon, blé, autre gazon."""
    sheet = Image.new("RGBA", (1024, 1024), (150, 40, 0, 0))
    for (cx, cy), (kind, seed) in {(0, 0): ("touffe", 5), (1, 0): ("gazon", 8), (0, 1): ("blé", 3), (1, 1): ("gazon", 21)}.items():
        sheet.paste(grass_cell(kind, seed), (cx * 512, cy * 512))
    sheet.save(path, optimize=True)


def fir_branch(path, seed=4, size=1024):
    """Rameau d'épicéa : une tige, des brindilles inégales et leurs aiguilles fines."""
    rng = random.Random(seed)
    big = size * 2
    img = Image.new("RGBA", (big, big), (38, 58, 30, 0))
    draw = ImageDraw.Draw(img)
    greens = [(58, 82, 44), (48, 71, 39), (68, 92, 50), (78, 101, 56), (41, 62, 35)]

    def twig(a, b, needle, dense, w, light):
        draw.line([a, b], fill=(70, 54, 38, 255), width=w)
        d = Vector((b[0] - a[0], b[1] - a[1]))
        n = int(d.length / dense)
        d.normalize()
        side = Vector((-d.y, d.x))
        for i in range(n):
            f = i / max(1, n - 1)
            p = Vector(a).lerp(Vector(b), f)
            reach = needle * (1.0 - 0.35 * f) * rng.uniform(0.7, 1.15)
            for s in (-1, 1, 0):
                if s == 0 and rng.random() < 0.6:
                    continue
                q = p + (side * s * rng.uniform(0.55, 0.95) + d * rng.uniform(0.35, 0.9)) * reach
                k = light * rng.uniform(0.75, 1.2)
                c = tuple(min(255, int(v * k)) for v in rng.choice(greens))
                draw.line([tuple(p), tuple(q)], fill=c + (255,), width=rng.choice((4, 5, 6)))
    root, tip = (big * 0.5, big * 0.99), (big * 0.5, big * 0.03)
    twigs = []
    for i in range(24):
        f = 0.02 + 0.92 * i / 23
        for s in (-1, 1):
            p = (root[0], root[1] + (tip[1] - root[1]) * (f + rng.uniform(-0.012, 0.012)))
            reach = big * 0.46 * (1.0 - f * 0.80) * rng.uniform(0.62, 1.08)
            ang = math.radians(rng.uniform(40, 62))
            q = (p[0] + s * reach * math.sin(ang) * 1.12, p[1] - reach * math.cos(ang))
            twigs.append((p, q, reach))
            # ramille secondaire
            m = Vector(p).lerp(Vector(q), rng.uniform(0.35, 0.6))
            t = m + Vector((s * math.sin(ang - 0.6), -math.cos(ang - 0.6))) * reach * 0.42
            twigs.append((tuple(m), tuple(t), reach * 0.4))
    rng.shuffle(twigs)
    for i, (p, q, reach) in enumerate(twigs):
        twig(p, q, big * 0.030, 5.0, 5, lerp(0.62, 1.12, i / len(twigs)))
    twig(root, tip, big * 0.030, 5.0, 9, 1.0)
    bleed(img.resize((size, size), Image.LANCZOS)).save(path, optimize=True)


def fir(seed, height, trunk_r, low_r, whorls, light=False):
    """Épicéa : un tronc droit et des étages de branches tombantes."""
    rng = random.Random(seed)
    b = Builder()
    b.tube([Vector((0, 0, -0.1)), Vector((0, 0, height * 0.5)), Vector((0, 0, height * 0.97))], [trunk_r * 1.2, trunk_r * 0.6, 0.02], 6 if light else 9)
    turn = 0.0
    for i in range(whorls):
        f = (i + 0.35) / whorls
        z = height * (0.10 + 0.88 * f)
        reach = low_r * (1.0 - f) ** 0.85 + 0.22
        count = (5 if light else 8) if f < 0.72 else (4 if light else 5)
        turn += 0.7
        for j in range(count):
            a = turn + 2 * math.pi * j / count + rng.uniform(-0.18, 0.18)
            out = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-out.y, out.x, 0))
            drop = -0.50 + 0.66 * f + rng.uniform(-0.12, 0.12)
            along = (out + Vector((0, 0, drop))).normalized()
            r = reach * rng.uniform(0.86, 1.1)
            wide = max(0.30, r * (0.72 if light else 0.60))
            # chaque branche est pliée en toit : elle garde du volume vue de côté
            for s in (-1, 1):
                edge = (side * s * math.cos(0.75) - Vector((0, 0, math.sin(0.75)))) * wide
                start = len(b.verts)
                p0, p1 = Vector((0, 0, z)), Vector((0, 0, z)) + along * r
                for c, t in ((p0, (0.5, 0)), (p0 + edge, (0.5 + 0.5 * s, 0)), (p1 + edge, (0.5 + 0.5 * s, 1)), (p1, (0.5, 1))):
                    b.verts.append(c)
                    b.normals.append((Vector((c.x, c.y, 0)) * 0.9 + Vector((0, 0, 0.55 + 0.4 * f)) + out * 0.15).normalized())
                    b.uvs.append(t)
                b.faces.append([start, start + 1, start + 2, start + 3])
                b.mats.append(1)
    b.hollow = lambda v: 0.34 + 0.66 * smooth(0.25, 1.0, math.hypot(v.x, v.y) / (low_r * max(0.06, 1.0 - v.z / height) ** 0.85 + 0.22))
    # flèche
    for a in (0.0, 1.57):
        r = Vector((math.cos(a), math.sin(a), 0)) * 0.28
        b.card(Vector((0, 0, height - 0.35)), r, Vector((0, 0, 0.55)), Vector((0, 0, height * 0.6)))
    return b


def lerp(a, b, f):
    return a + (b - a) * f


# ---------------------------------------------------------------------------
# Arbres
# ---------------------------------------------------------------------------

class Builder:
    def __init__(self):
        self.verts, self.faces, self.mats, self.uvs, self.normals = [], [], [], [], []
        self.nuances = {}                    # sommet -> teinte du rameau, de 0 à 1
        self.attaches = {}                   # sommet -> ombre au pied du rameau
        self.hollow = None                   # fonction position -> clarté, de 0 (au cœur) à 1 (au bord)

    def tube(self, points, radii, sides):
        start = len(self.verts)
        up = None
        length = 0.0
        for i, (p, r) in enumerate(zip(points, radii)):
            a = points[max(0, i - 1)]
            b = points[min(len(points) - 1, i + 1)]
            d = (b - a).normalized()
            u = d.orthogonal().normalized() if up is None else (up - d * up.dot(d)).normalized()
            up = u
            v = d.cross(u)
            if i:
                length += (p - points[i - 1]).length
            for k in range(sides + 1):
                ang = 2 * math.pi * k / sides
                n = u * math.cos(ang) + v * math.sin(ang)
                self.verts.append(p + n * r)
                self.normals.append(n)
                self.uvs.append((k / sides * 2.0, length / 0.9))
        for i in range(len(points) - 1):
            for k in range(sides):
                a = start + i * (sides + 1) + k
                b = a + sides + 1
                self.faces.append([a, a + 1, b + 1, b])
                self.mats.append(0)

    def card(self, center, right, up, crown_center):
        start = len(self.verts)
        # chaque rameau a sa nuance : plus ou moins clair, plus ou moins jaune
        nuance = math.modf(abs(math.sin(center.x * 12.9898 + center.y * 78.233 + center.z * 37.719)) * 43758.5453)[0]
        for k in range(4):
            self.nuances[start + k] = nuance
            self.attaches[start + k] = 0.58 if k < 2 else 1.0      # plus sombre à l'attache qu'à la pointe
        corners = [center - right - up, center + right - up, center + right + up, center - right + up]
        uv = [(0, 0), (1, 0), (1, 1), (0, 1)]
        for c, t in zip(corners, uv):
            self.verts.append(c)
            # normales « en boule » : la couronne s'éclaire comme un volume
            n = (c - crown_center)
            n.z += 0.6
            self.normals.append(n.normalized())
            self.uvs.append(t)
        self.faces.append([start, start + 1, start + 2, start + 3])
        self.mats.append(1)

    def export(self, name):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        for mn, color in (("bark", (0.2, 0.15, 0.1, 1)), ("leaves", (0.2, 0.35, 0.05, 1))):
            m = bpy.data.materials.new(mn)
            m.use_nodes = True
            m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = color
            mesh.materials.append(m)
        layer = mesh.uv_layers.new(name="UVMap")
        for poly, mn in zip(mesh.polygons, self.mats):
            poly.material_index = mn
            poly.use_smooth = True
            for li, vi in zip(poly.loop_indices, poly.vertices):
                layer.data[li].uv = self.uvs[vi]
        mesh.update()
        mesh.normals_split_custom_set_from_vertices([tuple(n) for n in self.normals])
        shade = mesh.color_attributes.new(name="Creux", type="FLOAT_COLOR", domain="POINT")
        for i, v in enumerate(self.verts):
            k = 1.0 if self.hollow is None else min(1.0, max(0.0, self.hollow(v)))
            shade.data[i].color = (k * self.attaches.get(i, 1.0), self.nuances.get(i, 0.5), k, 1.0)
        mesh.color_attributes.active_color = shade
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_image_format="NONE",
                                  export_yup=True, export_vertex_color="ACTIVE")
        print(f"{name}: {sum(len(p.vertices) - 2 for p in mesh.polygons)} triangles")
        return ob


def upright(rng, outward):
    """Plan d'un rameau : presque vertical, sinon il dessine un plateau quand on le voit d'en bas."""
    a = rng.uniform(0, 2 * math.pi)
    n = Vector((math.cos(a) + outward.x * 0.55, math.sin(a) + outward.y * 0.55, 0.0))
    if n.length < 0.05:
        n = Vector((1, 0, 0))
    n.normalize()
    n.z = rng.uniform(-0.34, 0.46)
    return n.normalized()


def on_sphere(k, n, rng, wild=0.35):
    """Direction numéro k sur n, réparties régulièrement puis dérangées."""
    z = 1 - 2 * (k + 0.5) / n
    a = k * 2.399963
    d = Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z))
    return (d + Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))) * wild * 2.0 / math.sqrt(n)).normalized()


def crowned(name, seed, height, trunk_r, crown_r, crown_z, count, size, narrow=False, light=False):
    """Un arbre : le tronc, des charpentières qui montent, et des rameaux posés comme des tuiles sur une couronne bosselée."""
    rng = random.Random(seed)
    b = Builder()
    up, down = height - crown_z, (crown_z - height * 0.10) if narrow else (crown_z - height * 0.27)
    lobes = [(on_sphere(k, 15, rng, 0.9), rng.uniform(0.12, 0.34), rng.uniform(0.60, 0.80)) for k in range(15)]
    holes = [(on_sphere(k, 9, rng, 0.9), rng.uniform(0.90, 0.965)) for k in range(9)]

    def edge(d):
        bump = max(a * smooth(w, 1.0, d.dot(l)) for l, a, w in lobes)
        return Vector((d.x * crown_r, d.y * crown_r, d.z * (up if d.z > 0 else down))) * (0.76 + bump)
    crown = Vector((0, 0, crown_z))
    lean = Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 0))
    top = Vector((lean.x, lean.y, height * (0.90 if narrow else 0.62)))
    trunk = [Vector((0, 0, -0.12))] + [Vector((lean.x * f * f + rng.uniform(-0.05, 0.05), lean.y * f * f + rng.uniform(-0.05, 0.05), top.z * f)) for f in (0.12, 0.35, 0.6, 0.8, 1.0)]
    radii = [trunk_r * 1.55, trunk_r * 1.08, trunk_r * 0.92, trunk_r * 0.72, trunk_r * 0.45, trunk_r * 0.16]
    sides = 6 if light else 12
    b.tube(trunk[::5] if light else trunk, [trunk_r * 1.2, trunk_r * 0.3] if light else radii, sides)
    if not light:                                                       # charpentières et branches secondaires
        limbs = 13 if narrow else 9
        for k in range(limbs):
            f = lerp(0.35, 0.92, k / (limbs - 1))
            start = Vector((lean.x * f * f, lean.y * f * f, top.z * f))
            a = k * 2.399 + rng.uniform(-0.3, 0.3)
            d = Vector((math.cos(a), math.sin(a), rng.uniform(0.1, 0.9) if not narrow else 1.6)).normalized()
            end = crown + edge(d) * 0.74
            if end.z < start.z + 0.25:
                end.z = start.z + 0.25 + rng.uniform(0, 0.4)
            mid = start.lerp(end, 0.48) + Vector((0, 0, (end - start).length * 0.10))
            w = trunk_r * lerp(0.50, 0.22, f)
            b.tube([start, start.lerp(mid, 0.55), mid, end], [w, w * 0.78, w * 0.58, w * 0.15], 6)
            for s in (-1, 1):
                out = (end - start).normalized().cross(Vector((0, 0, 1))) * s
                far = mid + (out * 0.8 + (end - mid).normalized() * 0.5 + Vector((0, 0, 0.25))) * (end - start).length * rng.uniform(0.30, 0.48)
                b.tube([mid, mid.lerp(far, 0.5) + Vector((0, 0, 0.06)), far], [w * 0.42, w * 0.28, w * 0.07], 5)
    if light:
        count, size = int(count * 0.36), size * 1.52
    shell = int(count * 0.70)
    for k in range(count):
        outer = k < shell
        d = on_sphere(k, shell, rng) if outer else on_sphere(k - shell, count - shell, rng, 1.2)
        if outer and any(d.dot(h) > w for h, w in holes) and rng.random() < 0.7:
            continue                                                    # trouées par où l'on voit le ciel
        if d.z < -0.62 and rng.random() < 0.55:
            continue
        s = size * rng.uniform(0.78, 1.22) / 2
        flat = Vector((d.x, d.y, 0)) if Vector((d.x, d.y, 0)).length > 0.05 else Vector((1, 0, 0))
        flat.normalize()
        wild = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1)))
        tip = crown + edge(d) * (rng.uniform(0.90, 1.05) if outer else rng.uniform(0.42, 0.80))
        if narrow:
            axis = (Vector((0, 0, 1.0)) + flat * 0.34 + wild * 0.16).normalized()
            normal = flat + wild * 0.45
        elif outer and k % 3:                                           # tuiles : face vers l'extérieur
            normal = d * 0.95 + wild * 0.34
            normal.z = min(max(normal.z, -0.45), 0.72)
            axis = flat * 0.55 + Vector((0, 0, 0.30 - 0.55 * max(0.0, -d.z))) + Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.5))) * 0.55
        else:                                                           # pointes : elles dépassent et découpent la silhouette
            axis = d + Vector((0, 0, 0.12)) + wild * 0.30
            normal = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.55)))
            if normal.dot(d) < 0:
                normal = -normal
        normal.normalize()
        axis = axis - normal * axis.dot(normal)
        if axis.length < 0.05:
            axis = normal.orthogonal()
        axis.normalize()
        b.card(tip - axis * s * 0.72, axis.cross(normal) * s, axis * s, crown + Vector((0, 0, -0.10 * height)))

    def hollow(v):
        d = v - crown
        if d.length < 0.05:
            return 0.3
        far = d.length / max(0.1, edge(d.normalized()).length)
        side = 0.5 + 0.5 * d.z / up
        return (0.30 + 0.70 * smooth(0.40, 1.02, far)) * (0.70 + 0.30 * smooth(0.05, 0.75, side))
    b.hollow = hollow
    return b


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bush(seed):
    rng = random.Random(seed)
    b = Builder()
    crown = Vector((0, 0, 0.45))
    for i in range(90):
        while True:
            p = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 1)))
            if p.length <= 1.0:
                break
        center = crown + Vector((p.x * 0.62, p.y * 0.62, p.z * 0.55))
        normal = upright(rng, (center - crown).normalized())
        right = normal.orthogonal().normalized()
        right.rotate(Matrix.Rotation(rng.uniform(0, 6.28), 3, normal))
        s = rng.uniform(0.2, 0.3)
        b.card(center, right * s, normal.cross(right) * s, crown)
    b.tube([Vector((0, 0, 0)), Vector((0.05, 0, 0.35))], [0.05, 0.02], 6)
    b.hollow = lambda v: 0.32 + 0.68 * smooth(0.35, 1.05, Vector((v.x / 0.72, v.y / 0.72, (v.z - 0.45) / 0.62)).length) * (0.6 + 0.4 * smooth(0.0, 0.8, v.z))
    return b


def impostor(ob, name, leaf_texture, width, height):
    """Photo de l'arbre de côté, pour les forêts lointaines."""
    scene = bpy.context.scene
    bark = Image.open(f"{OUT}/bark.jpg").convert("L").convert("RGB")
    bark = Image.blend(bark, Image.open(f"{OUT}/bark.jpg").convert("RGB"), 0.45)
    ImageEnhance.Brightness(bark).enhance(0.62).save(f"{OUT}/_tronc.png")
    for mat, texture in zip(ob.data.materials, (f"{OUT}/_tronc.png", leaf_texture)):
        nodes, links = mat.node_tree.nodes, mat.node_tree.links
        image = nodes.new("ShaderNodeTexImage")
        image.image = bpy.data.images.load(texture)
        bsdf = nodes["Principled BSDF"]
        dark = nodes.new("ShaderNodeVertexColor")
        dark.layer_name = "Creux"
        parts = nodes.new("ShaderNodeSeparateColor")
        links.new(dark.outputs["Color"], parts.inputs["Color"])
        tone = nodes.new("ShaderNodeMixRGB")            # mêmes nuances que dans region_leaves.gdshader
        tone.inputs["Color1"].default_value = (0.70, 0.76, 0.74, 1)
        tone.inputs["Color2"].default_value = (1.26, 1.20, 0.98, 1)
        links.new(parts.outputs["Green"], tone.inputs["Fac"])
        hue = nodes.new("ShaderNodeMixRGB")
        hue.blend_type = "MULTIPLY"
        hue.inputs["Fac"].default_value = 1.0
        links.new(image.outputs["Color"], hue.inputs["Color1"])
        links.new(tone.outputs["Color"], hue.inputs["Color2"])
        mix = nodes.new("ShaderNodeMixRGB")
        mix.blend_type = "MULTIPLY"
        mix.inputs["Fac"].default_value = 1.0
        links.new(hue.outputs["Color"], mix.inputs["Color1"])
        links.new(parts.outputs["Red"], mix.inputs["Color2"])
        links.new(mix.outputs["Color"], bsdf.inputs["Base Color"])
        if texture.endswith(".png"):
            links.new(image.outputs["Alpha"], bsdf.inputs["Alpha"])
        bsdf.inputs["Roughness"].default_value = 0.9
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.75, 0.82, 0.95, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.45
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 1.7
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(45), math.radians(-30), 0)
    scene.collection.objects.link(so)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = max(width, height)
    co = bpy.data.objects.new("cam", cam)
    scene.collection.objects.link(co)
    co.location = (0, -30, height / 2)
    co.rotation_euler = (math.radians(90), 0, 0)
    scene.camera = co
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.device = "CPU"
    scene.cycles.transparent_max_bounces = 64
    scene.render.film_transparent = True
    scene.render.resolution_x = int(512 * width / max(width, height))
    scene.render.resolution_y = int(512 * height / max(width, height))
    scene.view_settings.view_transform = "Standard"
    scene.render.filepath = f"{OUT}/{name}_far.png"
    bpy.ops.render.render(write_still=True)


def average(im):
    small = [p for p in im.resize((32, 32)).getdata() if p[3] > 120]
    return [sum(p[k] for p in small) / max(1, len(small)) for k in range(3)]


def main():
    Image.open(f"{SOURCE}/Bark012/Bark012_1K-JPG_Color.jpg").resize((512, 512), Image.LANCZOS).save(
        f"{OUT}/bark.jpg", quality=88)
    Image.open(f"{SOURCE}/Bark012/Bark012_1K-JPG_NormalGL.jpg").resize((512, 512), Image.LANCZOS).save(
        f"{OUT}/bark_nor.jpg", quality=88)
    hazel = cut_leaves("LeafSet009")
    maple = cut_leaves("LeafSet010")
    print("feuilles découpées :", len(hazel), len(maple))
    spray(hazel, 3, f"{OUT}/leaves_a.png", (92, 112, 52))
    spray(maple, 8, f"{OUT}/leaves_b.png", (82, 106, 50), leaf=(0.056, 0.080), twigs=30)
    grass_tuft(f"{OUT}/grass_tuft.png")
    geranium(hazel, f"{OUT}/geranium.png")
    if "--fleurs" in sys.argv:
        return
    specs = [] if "--sapin" in sys.argv else [
        # nom, graine, hauteur, rayon du tronc, rayon couronne, centre couronne, rameaux, taille, étroit, feuilles
        ("tree_a", 11, 8.0, 0.21, 2.95, 5.05, 430, 1.25, False, "leaves_a"),
        ("tree_b", 23, 6.3, 0.17, 2.30, 4.0, 330, 1.0, False, "leaves_b"),
        ("poplar", 31, 11.2, 0.18, 1.20, 6.2, 400, 1.05, True, "leaves_a"),
    ]
    fir_branch(f"{OUT}/needles.png")
    shots = []
    for name, seed, height, trunk_r, crown_r, crown_z, cards, size, narrow, leaves in specs:
        crowned(name, seed, height, trunk_r, crown_r, crown_z, cards, size, narrow, light=True).export(name + "_light")
        b = crowned(name, seed, height, trunk_r, crown_r, crown_z, cards, size, narrow)
        ob = b.export(name)
        width = max(abs(v.x) for v in b.verts) * 2
        tall = max(v.z for v in b.verts)
        impostor(ob, name, f"{OUT}/{leaves}.png", width, tall)
        shots.append((name, width, tall))
        print(f"{name}: largeur {width:.2f} hauteur {tall:.2f}")
    fir(9, 12.0, 0.17, 2.45, 13, light=True).export("fir_light")
    b = fir(9, 12.0, 0.17, 2.45, 24)
    ob = b.export("fir")
    width, tall = max(abs(v.x) for v in b.verts) * 2, max(v.z for v in b.verts)
    impostor(ob, "fir", f"{OUT}/needles.png", width, tall)
    shots.append(("fir", width, tall))
    print(f"fir: largeur {width:.2f} hauteur {tall:.2f}")
    b = bush(5)
    ob = b.export("bush")
    width, tall = max(abs(v.x) for v in b.verts) * 2, max(v.z for v in b.verts)
    impostor(ob, "bush", f"{OUT}/leaves_b.png", width, tall)
    shots.append(("bush", width, tall))
    # planche commune : une case par espèce, dans l'ordre utilisé par le terrain
    for n, w, t in (("tree_a", 7.03, 7.83), ("tree_b", 4.80, 5.97), ("poplar", 4.32, 10.97)):
        if not specs:
            shots.append((n, w, t))
    order = ["tree_a", "tree_b", "poplar", "fir", "bush"]
    sizes = {n: (w, t) for n, w, t in shots}
    sheet = Image.new("RGBA", (256 * len(order), 512), (40, 60, 25, 0))
    for i, n in enumerate(order):
        im = Image.open(f"{OUT}/{n}_far.png").convert("RGBA").resize((252, 508), Image.LANCZOS)
        flat = Image.new("RGBA", im.size, tuple(int(v) for v in average(im)) + (0,))
        flat.alpha_composite(im)
        sheet.paste(flat, (256 * i + 2, 2))
    sheet.save(f"{OUT}/arbres_loin.png", optimize=True)
    print("cases", {n: [round(v, 2) for v in sizes[n]] for n in order})


main()
