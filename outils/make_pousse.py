"""Fait pousser herbe, mousse, lierre et feuilles mortes sur les voitures abandonnées.

La terre s'accumule dans les joints, les gouttières et les trous : c'est là que les plantes s'installent.
Chaque panneau a sa propre végétation (« pousse_<pièce> ») ; « trou_<pièce> » n'apparaît que si la pièce manque.

Usage : python3 make_pousse.py <dossier Poly Haven> <dossier_de_sortie> [--only nom] [--vue dossier]
Couleur de sommet : rouge = ordre de disparition, vert = ombre, bleu = souplesse au vent, alpha = 0 feuille volante.
"""
import math
import random
import sys
import warnings

warnings.filterwarnings("ignore")

import bpy  # doit être importé avant bmesh
import numpy as np
from mathutils import Matrix, Vector

import dessous
import make_cars as mc

PLANTS = sys.argv[1]
UP = Vector((0, 0, 1))
# côté : flanc le plus envahi (-1 gauche) ; lierre : nombre de tiges
STYLES = {
    "citadine": {"herbe": 1.15, "mousse": 1.0, "feuilles": 0.7, "lierre": 0, "cote": -1},
    "berline": {"herbe": 0.95, "mousse": 1.3, "feuilles": 1.7, "lierre": 1, "cote": 1},
    "coupe": {"herbe": 0.95, "mousse": 1.0, "feuilles": 0.8, "lierre": 4, "cote": -1},
}
DEFAULT = {"herbe": 0.8, "mousse": 0.9, "feuilles": 0.8, "lierre": 1, "cote": -1}


class Mesh:
    """Géométrie d'un nœud : deux matières, « pousse » (planche de feuilles) et « mousse »."""

    def __init__(self, name, origin):
        self.name, self.origin = name, Vector(origin)
        self.v, self.n, self.uv, self.c, self.f, self.m = [], [], [], [], [], []

    def add(self, verts, normals, uvs, colors, faces, mat=0):
        k = len(self.v)
        self.v += [tuple(Vector(p) - self.origin) for p in verts]
        self.n += [tuple(Vector(q).normalized()) for q in normals]
        self.uv += uvs
        self.c += colors
        self.f += [[k + i for i in f] for f in faces]
        self.m += [mat] * len(faces)

    def build(self, mats):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v, [], self.f)
        for m in mats:
            mesh.materials.append(m)
        mesh.polygons.foreach_set("material_index", np.array(self.m, np.int32))
        mesh.polygons.foreach_set("use_smooth", np.ones(len(self.f), bool))
        idx = np.empty(len(mesh.loops), np.int32)
        mesh.loops.foreach_get("vertex_index", idx)
        layer = mesh.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", np.array(self.uv, np.float32)[idx].ravel())
        col = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        col.data.foreach_set("color", np.array(self.c, np.float32).ravel())
        mesh.normals_split_custom_set([self.n[i] for i in idx])
        mesh.update()
        ob = bpy.data.objects.new(self.name, mesh)
        ob.location = self.origin
        bpy.context.collection.objects.link(ob)
        return ob


def cell(i, u, v):
    """Coin d'une des seize feuilles de la planche (v = 0 au pédoncule)."""
    return ((i % 4 + 0.03 + 0.94 * u) / 8.0, 1.0 - (i // 4 + 1.0 - 0.02 - 0.96 * v) / 4.0)


def strip(i, u, v):
    return (0.75 + (i + 0.06 + 0.88 * u) / 32.0, 0.01 + 0.48 * v)


class Garden:
    def __init__(self, name):
        self.name = name
        self.style = STYLES.get(name, DEFAULT)
        self.rng = random.Random(sum(map(ord, name)) * 7)
        self.car = mc.Car(name)
        mc.build_shell(self.car)
        mc.build_trimmings(self.car)
        dessous.build(self.car)
        self.nodes = {}
        self.seams = self.find_seams()
        faces = self.car.shell.faces
        self.centers = np.array([self.car.p.v[f].mean(axis=0) for f in faces])
        self.phase = [self.rng.uniform(0, 9) for _ in range(4)]

    # --- repérage ---------------------------------------------------------------------------

    def slot(self, region, tag):
        car = self.car
        if region.startswith("gap:"):
            region = region[4:]
        if region == "hood":
            return "hood"
        if region == "trunk" or (region.startswith("backlight") and car.hatch):
            return "trunk"
        if region == "fender":
            return "fender_" + tag
        if region in ("door_f", "handle", "win_f", "win_f_rim"):
            return "door_" + tag
        if region in ("door_r", "handle2") or (region.startswith("win_r") and car.sedan):
            return "door_r" + tag
        if region in ("bumper_f", "intake", "fog", "fog_rim", "blinker", "blinker_rim"):
            return "bumper_f"
        if region == "bumper_r":
            return "bumper_r"
        if region in ("headlight", "taillight"):
            return region + "_" + tag
        return "body"

    def node(self, slot, empty=False):
        name = ("trou_" if empty else "pousse_") + slot
        if name not in self.nodes:
            origin = (0, 0, 0) if empty or slot not in self.car.parts else self.car.parts[slot].origin
            self.nodes[name] = Mesh(name, origin)
        return self.nodes[name]

    def find_seams(self):
        """Arêtes entre deux zones, rangées par type de joint."""
        p = self.car.p
        out = {}
        for (a, b), users in p.users.items():
            regions = sorted({r for r, _ in users})
            if len(users) == 1:
                key = ("bord", regions[0])
            elif len(regions) == 2:
                key = tuple(regions)
            else:
                continue
            out.setdefault(key, []).append((a, b))
        return out

    def along(self, keys, count, keep=lambda q, n: True):
        """Points tirés le long de joints : (position, normale, zone, sens du joint)."""
        p = self.car.p
        pool = []
        for key, edges in self.seams.items():
            for want, host in keys:
                if key == tuple(sorted(want)) or key == want:
                    for a, b in edges:
                        q = (p.v[a] + p.v[b]) / 2
                        n = p.n[a] + p.n[b]
                        n = n / max(np.linalg.norm(n), 1e-9)
                        if keep(q, n):
                            pool.append((np.linalg.norm(p.v[a] - p.v[b]), p.v[a], p.v[b], n, host))
        if not pool:
            return []
        weights = [w[0] for w in pool]
        out = []
        tries = 0
        while len(out) < count and tries < count * 12:
            tries += 1
            _, a, b, n, host = self.rng.choices(pool, weights)[0]
            q = a + (b - a) * self.rng.random()
            way = self.pick_side()
            if self.patchy(q, way) < self.rng.random():
                continue
            m = np.array([way, 1, 1])
            out.append((Vector(q * m), Vector(n * m), host, Vector((b - a) * m).normalized(), way))
        return out

    def pick_side(self):
        return self.style["cote"] if self.rng.random() < 0.66 else -self.style["cote"]

    def patchy(self, q, way):
        """Les plantes vont par paquets."""
        a, b, c, d = self.phase
        s = math.sin(q[1] * 5.1 + a + way) * math.sin(q[0] * 6.3 * way + b) + 0.6 * math.sin(q[1] * 13.0 + c) * math.sin(q[0] * 11.0 + q[2] * 9 + d)
        return min(1.0, max(0.12, 0.55 + 0.75 * s))

    def ident(self, low=0.0, high=1.0):
        return self.rng.uniform(low + 0.02, high)

    # --- plantes ------------------------------------------------------------------------------

    def tuft(self, node, root, up, height, blades=11, spread=0.014, dry=0.3, lean=0.55, ident=None):
        """Touffe d'herbe : de vrais brins courbés."""
        rng = self.rng
        ident = self.ident() if ident is None else ident
        up = Vector(up).normalized()
        side = up.orthogonal().normalized()
        other = up.cross(side)
        v, n, uv, c, f = [], [], [], [], []
        for _ in range(blades):
            a = rng.uniform(0, 2 * math.pi)
            out = side * math.cos(a) + other * math.sin(a)
            base = Vector(root) + out * spread * rng.random() ** 0.5
            h = height * rng.uniform(0.45, 1.0)
            tilt = rng.uniform(0.05, lean)
            bow = rng.uniform(0.15, 0.75) * h
            wide = min(0.0085, h * 0.050) * rng.uniform(0.7, 1.2)
            across = out.cross(up).normalized()
            across = (across + out * rng.uniform(-0.5, 0.5)).normalized()
            tex = rng.choice((6, 7, 7, 5)) if rng.random() < dry else rng.choice((0, 1, 2, 3, 4))
            k = len(v)
            rows = 4
            for i in range(rows):
                t = i / (rows - 1)
                q = base + (up + out * tilt).normalized() * h * t + out * bow * t * t * 0.6 - UP * bow * t ** 3 * 0.55
                w = wide * (1.0 - 0.15 * t)
                nor = (out * 0.35 + up * 0.8 + across * 0.0)
                for s in (-1, 1):
                    v.append(q + across * (w * s))
                    n.append(nor + across * (0.45 * s))
                    uv.append(strip(tex, 0.5 + 0.5 * s, 0.10 + 0.88 * t))
                    c.append((ident, 0.35 + 0.65 * t, t * t * min(1.0, h * 7), 1.0))
            for i in range(rows - 1):
                f.append([k + 2 * i, k + 2 * i + 1, k + 2 * i + 3, k + 2 * i + 2])
        node.add(v, n, uv, c, f)

    def hank(self, node, root, out, length, blades=7):
        """Mèche d'herbe sèche restée accrochée dessous : molle, elle retombe."""
        rng = self.rng
        ident = self.ident()
        out = Vector(out).normalized()
        sway = Vector((rng.gauss(0, 0.10), rng.uniform(-0.40, 0.12), 0))
        v, n, uv, c, f = [], [], [], [], []
        for _ in range(blades):
            base = Vector(root) + Vector((rng.gauss(0, 0.010), rng.gauss(0, 0.030), 0))
            h = length * rng.uniform(0.35, 1.0)
            start = out * rng.uniform(0.05, 0.42) * h
            swing = (sway + Vector((rng.gauss(0, 0.12), rng.gauss(0, 0.16), 0))) * h
            wide = rng.uniform(0.0016, 0.0030)
            across = Vector((out.y, -out.x, 0)).normalized() + out * rng.uniform(-0.6, 0.6)
            tex = rng.choice((5, 6, 7, 7))
            k = len(v)
            for i in range(5):
                t = i / 4
                q = base + start * (1 - (1 - t) ** 2) + swing * t * t - UP * h * (0.30 * t + 0.62 * t * t)
                for s in (-1, 1):
                    v.append(q + across * (wide * s * (1 - 0.4 * t)))
                    n.append(out * 0.8 + UP * 0.4 + across * (0.4 * s))
                    uv.append(strip(tex, 0.5 + 0.5 * s, 0.10 + 0.88 * t))
                    c.append((ident, 0.40 + 0.35 * t, t * min(1.0, h * 8), 1.0))
            for i in range(4):
                f.append([k + 2 * i, k + 2 * i + 1, k + 2 * i + 3, k + 2 * i + 2])
        node.add(v, n, uv, c, f)

    def leaf(self, node, at, normal, toward, size, tex, ident, loose=False, curl=0.12, shade=1.0):
        """Feuille pliée le long de sa nervure ; « toward » : direction de la pointe."""
        nor = Vector(normal).normalized()
        y = (Vector(toward) - nor * Vector(toward).dot(nor))
        y = y.normalized() if y.length > 1e-5 else nor.orthogonal().normalized()
        x = y.cross(nor)
        v, n, uv, c, f = [], [], [], [], []
        for j in range(3):
            t = j / 2
            for i in range(3):
                u = i / 2 - 0.5
                lift = curl * size * (abs(u) * 2) ** 1.5 - curl * size * 1.1 * max(0.0, t - 0.5) ** 1.3
                v.append(Vector(at) + x * (u * size) + y * (t * size) + nor * lift)
                n.append(nor - x * (u * curl * 3.0) + y * (0.3 * (t - 0.5)))
                uv.append(cell(tex, u + 0.5, t))
                c.append((ident, shade * (0.75 + 0.25 * t), 0.0 if loose else 0.18 * t, 0.0 if loose else 1.0))
        for j in range(2):
            for i in range(2):
                a = j * 3 + i
                f.append([a, a + 1, a + 4, a + 3])
        node.add(v, n, uv, c, f)

    def clump(self, node, at, normal, along, size, ident=None):
        """Coussin de mousse."""
        rng = self.rng
        ident = self.ident(0.25) if ident is None else ident
        nor = Vector(normal).normalized()
        x = (Vector(along) - nor * Vector(along).dot(nor))
        x = x.normalized() if x.length > 1e-5 else nor.orthogonal().normalized()
        y = nor.cross(x)
        long, high = rng.uniform(1.0, 2.2), rng.uniform(0.22, 0.42)
        seg = 9
        v, n, uv, c, f = [Vector(at) + nor * size * high], [nor], [(0.0, 0.0)], [(ident, 1.0, 0.0, 1.0)], []
        jag = [rng.uniform(0.75, 1.25) for _ in range(seg)]
        off = (rng.random(), rng.random())
        for r, h in ((0.45, 0.86), (0.80, 0.45), (1.0, -0.06)):
            for s in range(seg):
                a = 2 * math.pi * s / seg
                k = r * (1.0 + (jag[s] - 1.0) * r)
                dx, dy = math.cos(a) * k * long * size, math.sin(a) * k * size
                v.append(Vector(at) + x * dx + y * dy + nor * (size * high * h))
                n.append(nor * (1.1 - r * 0.6) + (x * math.cos(a) + y * math.sin(a)) * r)
                uv.append((dx, dy))
                c.append((ident, 0.45 + 0.55 * max(0.0, h), 0.0, 1.0))
        uv = [((u + off[0]) / 0.22, (w + off[1]) / 0.22) for u, w in uv]
        for s in range(seg):
            t = (s + 1) % seg
            f.append([0, 1 + s, 1 + t])
            for r in range(2):
                a, b = 1 + r * seg, 1 + (r + 1) * seg
                f.append([a + s, b + s, b + t, a + t])
        node.add(v, n, uv, c, f, 1)

    def plant(self, node, kind, at, up, scale, ident=None):
        """Plante sauvage tirée d'un modèle photographié."""
        rng = self.rng
        ident = self.ident(0.0, 0.8) if ident is None else ident
        v, n, uv, faces, tall = PLANT_MESHES[kind]
        spin = Matrix.Rotation(rng.uniform(0, 2 * math.pi), 3, "Z")
        turn = UP.rotation_difference(Vector(up).normalized()).to_matrix() @ spin
        pts = [Vector(at) + turn @ (Vector(p) * scale) for p in v]
        col = [(ident, 0.45 + 0.55 * min(1.0, p[2] / tall), min(1.0, p[2] / tall) ** 2 * min(1.0, tall * scale * 5), 1.0) for p in v]
        node.add(pts, [turn @ Vector(q) for q in n], uv, col, faces)

    # --- lierre --------------------------------------------------------------------------------

    def region_at(self, q):
        i = int(np.argmin(((self.centers - np.array([abs(q[0]), q[1], q[2]])) ** 2).sum(axis=1)))
        return self.car.shell.region[i]

    def surface(self, q):
        """Projette un point sur la peau, des deux côtés."""
        b = self.car.b
        way = 1.0 if q[0] >= 0 else -1.0
        r = b.project(np.array([[abs(q[0]), q[1], q[2]]]), 4)[0]
        n = b.normal(r[None])[0]
        return Vector((r[0] * way, r[1], r[2])), Vector((n[0] * way, n[1], n[2]))

    def ivy(self, start, aim, length, big=0.052, depth=0):
        """Une tige rampe sur la tôle, avec ses feuilles et parfois une ramification."""
        rng = self.rng
        q, n = self.surface(start)
        d = Vector(aim).normalized()
        step = 0.022
        ident0 = rng.uniform(0.35, 0.9)
        path = []
        total = int(length / step)
        swing = rng.uniform(0, 6)
        for i in range(total):
            d = (d + Vector((rng.gauss(0, 0.16), rng.gauss(0, 0.16), rng.gauss(0, 0.13))) + Vector(aim) * 0.05
                 + n.cross(d) * 0.10 * math.sin(i * 0.16 + swing)).normalized()
            d = (d - n * d.dot(n)).normalized()
            q2, n2 = self.surface(q + d * step)
            if q2.z < 0.22 or (q2 - q).length < step * 0.2:
                break
            path.append((q2, n2, d.copy()))
            q, n = q2, n2
        for i, (at, nor, way) in enumerate(path):
            slot = self.slot(self.region_at(at), "r" if at.x > 0 else "l")
            node = self.node(slot)
            ident = min(0.98, ident0 + 0.02 * i / 10)
            if i + 1 < len(path):
                self.stem(node, at + nor * 0.004, path[i + 1][0] + path[i + 1][1] * 0.004, 0.0024 * (1.0 - 0.5 * i / total) + 0.0006, ident)
            fade = 1.0 - 0.55 * i / total
            for _ in range(2 if rng.random() < 0.72 else 1):
                side = nor.cross(way) * rng.choice((-1, 1))
                tip = (side * rng.uniform(0.5, 1.2) + way * rng.uniform(-0.3, 0.9) + UP * -0.25).normalized()
                size = big * rng.uniform(0.55, 1.15) * fade
                root = at + nor * rng.uniform(0.006, 0.020) + side * rng.uniform(0.002, 0.024)
                tilt = (nor + side * rng.uniform(-0.45, 0.45) + UP * 0.25 + way * rng.uniform(-0.35, 0.35)).normalized()
                self.leaf(node, root, tilt, tip, size, rng.choices((0, 1, 2, 3, 4, 5, 6), (3, 5, 3, 3, 4, 4, 1))[0], ident, curl=rng.uniform(0.05, 0.2),
                          shade=rng.uniform(0.7, 1.0))
            if depth < 2 and i > 8 and rng.random() < 0.055:
                turn = (way + nor.cross(way) * rng.choice((-1.1, 1.1))).normalized()
                self.ivy(at, turn, length * rng.uniform(0.25, 0.5), big * 0.85, depth + 1)

    def stem(self, node, a, b, r, ident):
        d = (b - a)
        if d.length < 1e-5:
            return
        d.normalize()
        u = d.orthogonal().normalized()
        w = d.cross(u)
        v, n, uv, c, f = [], [], [], [], []
        for p in (a, b):
            for s in range(3):
                g = 2 * math.pi * s / 3
                o = u * math.cos(g) + w * math.sin(g)
                v.append(p + o * r)
                n.append(o)
                uv.append((0.6075, 0.955))
                c.append((ident, 0.7, 0.0, 1.0))
        for s in range(3):
            t = (s + 1) % 3
            f.append([s, t, 3 + t, 3 + s])
        node.add(v, n, uv, c, f)

    # --- plantation ------------------------------------------------------------------------------

    def grow(self):
        rng, st, car = self.rng, self.style, self.car
        b, c, k = car.b, car.c, car.k
        up_facing = lambda least: (lambda q, n: n[2] > least)
        tag = lambda way: "r" if way > 0 else "l"
        lift = lambda n, a: (Vector(n) * (1 - a) + UP * a).normalized()

        def plantation(keys, tufts, mosses, high, keep=up_facing(0.25), dry=0.3, leaves=0, sink=0.0, upright=0.7, blades=11):
            for q, n, host, along, way in self.along(keys, int(tufts * st["herbe"]), keep):
                h = rng.uniform(*high)
                if host in ("cowl", "body") and q.y > 0.5 and -0.72 < q.x < -0.02:
                    h = min(h, 0.075)                       # le conducteur doit voir la route
                self.tuft(self.node(self.slot(host, tag(way))), q - n * sink, lift(n, upright), h, rng.randint(blades - 3, blades + 4), 0.012, dry)
            for q, n, host, along, way in self.along(keys, int(mosses * st["mousse"]), keep):
                self.clump(self.node(self.slot(host, tag(way))), q - n * 0.002, n, along, rng.uniform(0.010, 0.026))
            for q, n, host, along, way in self.along(keys, int(leaves * st["feuilles"]), keep):
                self.dead(self.node(self.slot(host, tag(way))), q, n)

        # auvent, base du pare-brise : la terre y est la plus épaisse
        plantation([(("cowl", "windshield_rim"), "cowl"), (("cowl", "gap:cowl"), "cowl"), (("gap:hood", "cowl"), "cowl"), (("body", "cowl"), "cowl")],
                   30, 26, (0.05, 0.17), up_facing(0.1), 0.25, 20, upright=0.8, blades=13)
        # joints du capot, des ailes et du coffre
        plantation([(("gap:hood", "fender"), "fender"), (("gap:hood", "body"), "body")], 20, 26, (0.035, 0.10), leaves=8)
        plantation([(("gap:trunk", "body"), "body"), (("gap:trunk", "backlight_rim"), "body")], 16, 20, (0.035, 0.11), leaves=8)
        plantation([(("backlight_rim", "body"), "body"), (("backlight_rim", "trunk"), "trunk")], 9, 16, (0.03, 0.09), up_facing(0.3), leaves=10)
        # dessus des boucliers
        plantation([(("bumper_f", "gap:bumper_f"), "bumper_f")], 17, 16, (0.04, 0.12), up_facing(0.05), 0.35, 4)
        plantation([(("bumper_r", "gap:bumper_r"), "bumper_r")], 20, 18, (0.04, 0.13), up_facing(0.05), 0.35, 4)
        # bas des vitres
        belt = lambda q, n: q[2] < car.belt(q[1]) + 0.035
        plantation([(("door_f", "win_f_rim"), "door_f"), (("door_r", "win_r_rim"), "door_r"), (("body", "win_r_rim"), "body")], 10, 24, (0.018, 0.05), belt, 0.2, 3)
        # gouttières de toit
        roof = lambda q, n: q[2] > car.belt(q[1]) + 0.22 and n[2] > 0.3
        plantation([(("body", "gap:door_f"), "body"), (("body", "gap:door_r"), "body"), (("body", "win_r_rim"), "body"), (("body", "windshield_rim"), "body")],
                   9, 26, (0.02, 0.05), roof, 0.2, 5)
        # herbe sèche arrachée au champ : elle pend des bas de caisse et des boucliers
        for q, n, host, along, way in self.along([(("bord", "body"), "body"), (("bord", "fender"), "fender"), (("bord", "bumper_f"), "bumper_f"), (("bord", "bumper_r"), "bumper_r"),
                                                  (("bord", "door_f"), "door_f")], int(20 * st["herbe"]), lambda q, n: q[2] < 0.36):
            self.hank(self.node(self.slot(host, tag(way))), q - n * 0.006, (way * 0.9 if abs(n.x) > 0.5 else 0.0, 0.0 if abs(n.x) > 0.5 else (1.0 if q.y > 0 else -1.0), 0.0),
                      rng.uniform(0.06, 0.15), rng.randint(4, 9))
        # terre au bas des passages de roue
        for q, n, host, along, way in self.along([(("bord", "fender"), "fender"), (("bord", "body"), "body")], int(16 * st["herbe"]), lambda q, n: 0.30 < q[2] < 0.75):
            self.tuft(self.node(self.slot(host, tag(way))), q - n * 0.012, (n * 0.8 + UP * 0.4), rng.uniform(0.03, 0.08), 8, 0.010, 0.4)

        # mousse en plaques et feuilles sur les surfaces planes
        flat = [i for i, r in enumerate(car.shell.region) if r in ("body", "hood", "trunk", "cowl", "backlight", "windshield")]
        n_mid = np.array([car.p.n[car.shell.faces[i]].mean(axis=0) for i in flat])
        level = [i for i, n in zip(flat, n_mid) if n[2] > 0.90]
        sloped = [i for i, n in zip(flat, n_mid) if n[2] > 0.45]
        for _ in range(int(34 * st["mousse"])):
            i = rng.choice(level)
            way = self.pick_side()
            q = car.p.v[car.shell.faces[i]].mean(axis=0) * np.array([way, 1, 1])
            if car.shell.region[i] in ("windshield", "backlight") or self.patchy(q, way) < rng.random() * 1.2:
                continue
            q, n = self.surface(q)
            self.clump(self.node(self.slot(car.shell.region[i], tag(way))), q - n * 0.002, n, (rng.random() - 0.5, rng.random() - 0.5, 0), rng.uniform(0.012, 0.034))
        for _ in range(int(46 * st["feuilles"])):
            i = rng.choice(sloped)
            way = self.pick_side()
            q, n = self.surface(car.p.v[car.shell.faces[i]].mean(axis=0) * np.array([way, 1, 1]) + np.array([0, rng.uniform(-0.03, 0.03), 0]))
            self.dead(self.node(self.slot(car.shell.region[i], tag(way))), q, n)

        # plantes sauvages dans l'auvent, côté passager, et sur le bouclier
        cowl = [q for q in self.along([(("cowl", "windshield_rim"), "cowl"), (("cowl", "gap:cowl"), "cowl")], 60, up_facing(0.1)) if q[0].x > 0.12]
        for kind, scale in (("ortie", 1.5), ("pissenlit", 0.85), ("ficaire", 0.62), ("pissenlit", 0.6)):
            if cowl:
                q, n, host, _, way = cowl.pop(rng.randrange(len(cowl)))
                self.plant(self.node("body"), kind, q - UP * 0.012, lift(n, 0.8), scale * rng.uniform(0.85, 1.15))
        for slot, key in (("bumper_f", ("bumper_f", "gap:bumper_f")), ("bumper_r", ("bumper_r", "gap:bumper_r"))):
            for kind, scale in (("pissenlit", 0.62), ("ficaire", 0.45)):
                spots = self.along([(key, slot)], 1, up_facing(0.05))
                for q, n, *_ in spots:
                    self.plant(self.node(slot), kind, q - UP * 0.006, lift(n, 0.6), scale * rng.uniform(0.8, 1.2))

        # lierre : il grimpe depuis le bas de caisse arrière
        for i in range(st["lierre"]):
            way = st["cote"]
            y = b.axles[1] + (-0.44 - 0.12 * i if i % 2 == 0 else 0.42 + 0.10 * i)
            self.ivy((way * 0.9, y, 0.42 + 0.05 * i), Vector((-way * 0.42, (0.35 if i % 2 == 0 else -0.12), 0.85)), rng.uniform(1.5, 2.3))
        self.holes()

    def dead(self, node, q, n):
        rng = self.rng
        turn = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 0.3)))
        nor = (Vector(n) + Vector((rng.gauss(0, 0.16), rng.gauss(0, 0.16), 0))).normalized()
        size = rng.uniform(0.035, 0.068)
        self.leaf(node, Vector(q) + Vector(n) * rng.uniform(0.003, 0.010) - turn.normalized() * size * 0.5, nor, turn, size, rng.randint(7, 15), self.ident(), True,
                  rng.uniform(0.02, 0.22), rng.uniform(0.7, 1.0))

    def holes(self):
        """Végétation installée dans la place des pièces disparues."""
        rng, car = self.rng, self.car
        b, c, k = car.b, car.c, car.k
        half = c["track"] / 2 - c["tire_w"] / 2 - 0.045
        for tag, way in (("r", 1), ("l", -1)):
            for region, sign in (("headlight", 1), ("taillight", -1)):
                node = self.node(f"{region}_{tag}", True)
                pts = car.p.v[sorted({i for f in car.p.faces(region) for i in f})]
                lo, hi, mid = pts.min(axis=0), pts.max(axis=0), pts.mean(axis=0)
                for _ in range(9 if sign > 0 else 5):
                    x = rng.uniform(lo[0] + 0.03, hi[0] - 0.05)
                    y = b.skin_y(x, float(lo[2]) + 0.01, sign) - sign * rng.uniform(0.02, 0.07)
                    self.tuft(node, (way * x, y, lo[2] + 0.004), (way * rng.uniform(-0.1, 0.4), sign * rng.uniform(0.3, 1.0), 0.9), rng.uniform(0.06, 0.15), 11, 0.014, 0.3, ident=rng.uniform(0.02, 0.9))
                if sign > 0:
                    x = float(mid[0])
                    y = b.skin_y(x, float(lo[2]), 1) - 0.055
                    self.plant(node, "ortie" if way > 0 else "ficaire", (way * x, y, lo[2] - 0.004), (way * 0.15, 0.55, 0.85), 1.25 if way > 0 else 0.75, 0.3)
                    self.plant(node, "ficaire" if way > 0 else "pissenlit", (way * (x + 0.10), y + 0.01, lo[2] - 0.004), (way * 0.25, 0.60, 0.80), 0.55, 0.5)
                for _ in range(5):
                    x = rng.uniform(lo[0] + 0.02, hi[0] - 0.04)
                    self.clump(node, (way * x, b.skin_y(x, float(lo[2]), sign) - sign * 0.018, lo[2] + 0.002), UP, (1, 0, 0), rng.uniform(0.012, 0.024))
            # terre et herbe sur le passage de roue, quand l'aile manque
            node = self.node("fender_" + tag, True)
            r = b.arch_r + 0.012
            for _ in range(15):
                a = rng.uniform(0.75, 2.4)
                y, z = b.axles[0] - r * math.cos(a), b.arch_z + r * math.sin(a)
                x = way * rng.uniform(half + 0.03, b.skin_x(y, max(z, 0.3)) - 0.05)
                self.tuft(node, (x, y, z), (way * 0.35, math.cos(a) * -0.4, 1.0), rng.uniform(0.04, 0.11), 10, 0.016, 0.4)
                self.clump(node, (x + 0.01, y + 0.02, z), (0, -math.cos(a) * 0.6, 1.0), (1, 0, 0), rng.uniform(0.014, 0.030))
            for _ in range(8):
                a = rng.uniform(0.9, 2.2)
                y, z = b.axles[0] - r * math.cos(a), b.arch_z + r * math.sin(a)
                self.dead(node, (way * rng.uniform(half + 0.03, half + 0.14), y, z + 0.004), (0, -math.cos(a), 1.0))
        # traverses découvertes
        for slot, sign, low in (("bumper_f", 1, c["bump_f"]["z"]), ("bumper_r", -1, c["bump_r"]["z"])):
            node = self.node(slot, True)
            zb = low + 0.020 - (0.120 if sign > 0 else 0.130) + (0.050 if sign > 0 else 0.040)
            for _ in range(20):
                x = rng.uniform(-half, half)
                y = b.skin_y(abs(x), zb, sign) - sign * (0.080 if sign > 0 else 0.055)
                self.tuft(node, (x, y, zb), (rng.uniform(-0.2, 0.2), sign * 0.4, 1.0), rng.uniform(0.04, 0.12), 10, 0.014, 0.45)
            for _ in range(9):
                x = rng.uniform(-half, half)
                y = b.skin_y(abs(x), 0.26, sign) - sign * 0.10
                self.hank(node, (x, y, 0.27), (rng.uniform(-0.3, 0.3), sign, 0.0), rng.uniform(0.08, 0.18), rng.randint(5, 10))
        # baie moteur à ciel ouvert : orties, herbes et tas de feuilles
        node = self.node("hood", True)
        yc, yf = c["windshield"]["base"][0] + 0.08, b.skin_y(0.0, 0.62) - 0.16
        top = lambda x, y: min(b.skin_z(abs(x), y), b.skin_z(0, y)) - 0.055
        for x, y, kind, s in ((half - 0.10, yf - 0.05, "ortie", 2.0), (-(half - 0.16), yc + 0.22, "ortie", 1.7), (0.20, yf - 0.02, "ficaire", 0.8), (-0.25, yf - 0.03, "pissenlit", 0.8)):
            self.plant(node, kind, (x, y, top(x, y) - 0.16), (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 1.0), s, rng.uniform(0.1, 0.7))
        for _ in range(26):
            way = rng.choice((-1, 1))
            y = rng.uniform(yc, yf)
            x = way * rng.uniform(half - 0.01, half + 0.05)
            z = b.skin_z(half + 0.06, y) - 0.046
            if rng.random() < 0.5:
                self.tuft(node, (x, y, z), (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 1.0), rng.uniform(0.05, 0.13), 11, 0.014, 0.35)
            else:
                self.clump(node, (x, y, z), UP, (0, 1, 0), rng.uniform(0.014, 0.032))
        for _ in range(int(34 * self.style["feuilles"])):
            x, y = rng.uniform(-half, half), yc + (yf - yc) * rng.random() ** 1.6
            z = b.skin_z(half + 0.06, y) - 0.044 if abs(x) > half - 0.03 else top(x, y) - rng.uniform(0.02, 0.13)
            self.dead(node, (x, y, z), UP)


PLANT_MESHES = {}


def load_plants():
    """Plantes photographiées (Poly Haven), allégées et rangées dans la planche."""
    table = {"ortie": ("nettle_plant", "nettle_plant_medium_a_LOD0", 0, 0, 900), "pissenlit": ("dandelion_01", "dandelion_01_d_LOD0", 1, 0, 760),
             "ficaire": ("celandine_01", "celandine_01_a_LOD0", 0, 1, 622)}
    for kind, (folder, name, cx, cy, target) in table.items():
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=f"{PLANTS}/{folder}/{folder}.gltf")
        fresh = [o for o in bpy.data.objects if o not in before]
        ob = next(o for o in fresh if o.name.split(".")[0] == name)
        ob.parent = None
        bpy.context.view_layer.objects.active = ob
        mod = ob.modifiers.new("light", "DECIMATE")
        mod.ratio = min(1.0, target / max(1, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
        mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        layer = mesh.uv_layers.active.data
        key, verts, normals, uvs, faces = {}, [], [], [], []
        base = Vector((sum(v.co.x for v in mesh.vertices), sum(v.co.y for v in mesh.vertices), 0)) / len(mesh.vertices)
        low = min(v.co.z for v in mesh.vertices)
        near = [v.co for v in mesh.vertices if v.co.z < low + 0.02]
        base = sum(near, Vector()) / len(near)
        for poly in mesh.polygons:
            loop = []
            for li in poly.loop_indices:
                vi = mesh.loops[li].vertex_index
                u, w = layer[li].uv
                k = (vi, round(u, 4), round(w, 4))
                if k not in key:
                    key[k] = len(verts)
                    verts.append(tuple(mesh.vertices[vi].co - base))
                    normals.append(tuple(mesh.corner_normals[li].vector * 0.6 + UP * 0.4))
                    uvs.append((0.5 + (cx + min(1.0, max(0.0, u))) * 0.25, 0.5 - cy * 0.5 + min(1.0, max(0.0, w)) * 0.5))
                loop.append(key[k])
            faces.append(loop)
        PLANT_MESHES[kind] = (verts, normals, uvs, faces, max(v[2] for v in verts))
        for o in fresh:
            bpy.data.objects.remove(o, do_unlink=True)


def export(name, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not PLANT_MESHES:
        load_plants()
    g = Garden(name)
    g.grow()
    mats = [bpy.data.materials.new(n) for n in ("pousse", "mousse")]
    objects = {n: m.build(mats) for n, m in g.nodes.items() if m.f}
    for o in objects.values():
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    bpy.ops.object.material_slot_remove_unused()
    bpy.ops.export_scene.gltf(filepath=f"{out}/{name}.glb", export_format="GLB", export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    size = {n: sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in objects.items()}
    print(name, sum(v for n, v in size.items() if n.startswith("pousse")), "triangles sur la voiture ;", size)
    return g, objects


if __name__ == "__main__":
    import modeles
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else modeles.MODELS
    for n in only:
        export(n, sys.argv[2])
