"""Objets des petits boulots : seau, éponge, lance, cagette, pain, journal, colis, balance, benne, tableau d'annonces,
clés, bac de vidange, métaux de la casse, trouvailles à retaper. Un seul fichier, une forme par objet, à l'échelle réelle.

Usage : python3 objets_boulots.py <sortie.glb>      (l'avant de chaque objet regarde +Y ici, donc -Z dans Godot)
"""
import math
import random
import sys

import bpy  # doit être importé avant bmesh
import bmesh
from mathutils import Matrix, Vector, noise

# nom : (couleur linéaire, rugosité, métal)
MATS = {
    "bleu": ((0.02, 0.11, 0.42), 0.38, 0.0), "rouge": ((0.46, 0.025, 0.02), 0.40, 0.0), "jaune": ((0.78, 0.44, 0.02), 0.45, 0.0),
    "vert": ((0.03, 0.17, 0.07), 0.45, 0.0), "noir": ((0.012, 0.012, 0.013), 0.55, 0.0), "gris": ((0.20, 0.21, 0.22), 0.5, 0.0),
    "blanc": ((0.72, 0.71, 0.68), 0.5, 0.0), "acier": ((0.50, 0.50, 0.49), 0.34, 1.0), "chrome": ((0.78, 0.78, 0.80), 0.10, 1.0),
    "fonte": ((0.12, 0.11, 0.10), 0.62, 0.7), "alu": ((0.62, 0.63, 0.65), 0.40, 1.0), "alu_brut": ((0.50, 0.51, 0.52), 0.62, 0.85),
    "cuivre": ((0.62, 0.22, 0.09), 0.32, 1.0), "laiton": ((0.62, 0.42, 0.14), 0.30, 1.0), "rouille": ((0.16, 0.055, 0.018), 0.95, 0.15),
    "bois": ((0.27, 0.15, 0.065), 0.75, 0.0), "bois_clair": ((0.46, 0.29, 0.14), 0.72, 0.0), "osier": ((0.36, 0.20, 0.08), 0.8, 0.0),
    "liege": ((0.34, 0.19, 0.085), 0.95, 0.0), "carton": ((0.34, 0.205, 0.105), 0.88, 0.0), "ruban": ((0.42, 0.27, 0.11), 0.30, 0.0),
    "papier": ((0.74, 0.71, 0.63), 0.85, 0.0), "journal": ((0.55, 0.54, 0.50), 0.92, 0.0), "encre": ((0.03, 0.03, 0.035), 0.9, 0.0),
    "kraft": ((0.42, 0.27, 0.13), 0.9, 0.0), "croute": ((0.44, 0.19, 0.045), 0.62, 0.0), "mie": ((0.72, 0.52, 0.28), 0.9, 0.0),
    "eponge": ((0.78, 0.50, 0.12), 1.0, 0.0), "grattoir": ((0.03, 0.20, 0.06), 1.0, 0.0), "chamois": ((0.52, 0.33, 0.15), 1.0, 0.0),
    "crins": ((0.02, 0.022, 0.025), 0.9, 0.0), "eau": ((0.05, 0.10, 0.11), 0.05, 0.0), "mousse": ((0.88, 0.90, 0.92), 0.7, 0.0),
    "caoutchouc": ((0.014, 0.014, 0.014), 0.8, 0.0), "verre": ((0.75, 0.80, 0.82), 0.04, 0.0), "ecran": ((0.01, 0.035, 0.02), 0.12, 0.0),
    "plaquette": ((0.10, 0.085, 0.075), 0.95, 0.1), "huile": ((0.018, 0.010, 0.004), 0.06, 0.0), "email_bleu": ((0.012, 0.05, 0.24), 0.12, 0.0),
    "email_blanc": ((0.80, 0.79, 0.74), 0.12, 0.0), "cuir": ((0.10, 0.045, 0.02), 0.6, 0.0),
}


def mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        (r, g, b), rough, metal = MATS[name]
        s = m.node_tree.nodes["Principled BSDF"]
        s.inputs["Base Color"].default_value = (r, g, b, 1)
        s.inputs["Roughness"].default_value = rough
        s.inputs["Metallic"].default_value = metal
    return m


class Thing:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.names = []

    def _slot(self, m):
        if m not in self.names:
            self.names.append(m)
        return self.names.index(m)

    def add(self, m, other):
        """Ajoute un maillage d'une seule matière."""
        k = self._slot(m)
        for f in other.faces:
            f.material_index = k
        me = bpy.data.meshes.new("tmp")
        other.to_mesh(me)
        other.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def box(self, m, center, size, bevel=0.0, turn=None, seg=1):
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1.0)
        bmesh.ops.scale(b, vec=size, verts=b.verts)
        if bevel > 0:
            bmesh.ops.bevel(b, geom=b.edges[:], offset=min(bevel, min(size) * 0.45), segments=seg, affect="EDGES", profile=0.5)
        t = Matrix.Translation(center)
        if turn is not None:
            t = t @ turn.to_4x4()
        bmesh.ops.transform(b, matrix=t, verts=b.verts)
        self.add(m, b)

    def lathe(self, m, profile, seg=24, place=None, closed=False):
        """Révolution autour de Z : profil [(rayon, hauteur)…]."""
        b = bmesh.new()
        rings = []
        for r, z in profile:
            if r < 1e-5:
                rings.append([b.verts.new((0, 0, z))])
            else:
                rings.append([b.verts.new((math.cos(TAU * i / seg) * r, math.sin(TAU * i / seg) * r, z)) for i in range(seg)])
        pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if closed else [])
        for a, c in pairs:
            for i in range(seg):
                j = (i + 1) % seg
                if len(a) == 1 and len(c) == 1:
                    continue
                if len(a) == 1:
                    b.faces.new((a[0], c[j], c[i]))
                elif len(c) == 1:
                    b.faces.new((a[i], a[j], c[0]))
                else:
                    b.faces.new((a[i], a[j], c[j], c[i]))
        if place is not None:
            bmesh.ops.transform(b, matrix=place, verts=b.verts)
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        self.add(m, b)

    def tube(self, m, points, r, seg=8, loop=False, radii=None):
        b = bmesh.new()
        pts = [Vector(p) for p in points]
        n = len(pts)
        rings = []
        up = None
        for i, p in enumerate(pts):
            if loop:
                d = pts[(i + 1) % n] - pts[i - 1]
            else:
                d = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            d.normalize()
            if up is None:
                up = d.orthogonal().normalized()
            up = (up - d * up.dot(d)).normalized()
            side = d.cross(up)
            q = radii[i] if radii else r
            rings.append([b.verts.new(p + (up * math.cos(TAU * k / seg) + side * math.sin(TAU * k / seg)) * q) for k in range(seg)])
        for i in range(n if loop else n - 1):
            a, c = rings[i], rings[(i + 1) % n]
            for k in range(seg):
                b.faces.new((a[k], a[(k + 1) % seg], c[(k + 1) % seg], c[k]))
        if not loop:
            b.faces.new(rings[0])
            b.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        self.add(m, b)

    def rod(self, m, a, c, r, seg=12, r2=None):
        self.tube(m, [a, c], r, seg, radii=[r, r2 if r2 is not None else r])

    def sheet(self, m, w, h, nx, ny, shape, thick=0.0):
        """Feuille souple : shape(u, v) donne la place d'un point, u et v de 0 à 1."""
        b = bmesh.new()
        g = [[b.verts.new(shape(i / nx, j / ny)) for i in range(nx + 1)] for j in range(ny + 1)]
        for j in range(ny):
            for i in range(nx):
                b.faces.new((g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i]))
        if thick > 0:
            bmesh.ops.recalc_face_normals(b, faces=b.faces)
            bmesh.ops.solidify(b, geom=b.faces[:], thickness=thick)
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        self.add(m, b)

    def shake(self, amount, size, seed=0.0):
        """Petites irrégularités : rien n'est parfait dans une casse."""
        for v in self.bm.verts:
            v.co += noise.noise_vector(v.co / size + Vector((seed, seed * 1.7, seed * 0.3))) * amount

    def done(self, sharp=38.0):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        self.bm.free()
        for n in self.names:
            me.materials.append(mat(n))
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.set_sharp_from_angle(angle=math.radians(sharp))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


TAU = math.tau


def rot(axis, deg):
    return Matrix.Rotation(math.radians(deg), 3, axis)


def arc(center, r, a0, a1, n, plane="xz"):
    out = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        c, s = math.cos(a) * r, math.sin(a) * r
        x, y, z = center
        out.append((x + c, y, z + s) if plane == "xz" else ((x + c, y + s, z) if plane == "xy" else (x, y + c, z + s)))
    return out


# --- Lavage ----------------------------------------------------------------------------------------------

def seau(name, color, foam):
    t = Thing(name)
    t.lathe(color, [(0.0, 0.004), (0.108, 0.004), (0.112, 0.0), (0.118, 0.010), (0.148, 0.262), (0.158, 0.264), (0.158, 0.276),
                    (0.143, 0.276), (0.136, 0.20), (0.112, 0.02), (0.0, 0.018)], 28)
    t.lathe("mousse" if foam else "eau", [(0.0, 0.215), (0.137, 0.212)], 28)
    if foam:
        r = random.Random(4)
        for _ in range(26):
            a, d, s = r.uniform(0, TAU), r.uniform(0, 0.12), r.uniform(0.012, 0.030)
            ball(t, "mousse", (math.cos(a) * d, math.sin(a) * d, 0.214), s, 6)
    t.tube("acier", arc((0, 0, 0.262), 0.153, 12, 168, 14), 0.0035, 6)
    t.rod("noir", (-0.045, 0, 0.413), (0.045, 0, 0.413), 0.010, 8)
    t.done()


def ball(t, m, c, r, seg=10, squash=1.0):
    prof = [(math.sin(math.pi * k / 6) * r, -math.cos(math.pi * k / 6) * r * squash) for k in range(7)]
    prof[0] = (0.0, prof[0][1])
    prof[-1] = (0.0, prof[-1][1])
    t.lathe(m, prof, seg, Matrix.Translation(c))


def eponge():
    t = Thing("eponge")
    t.box("eponge", (0, 0, 0.026), (0.150, 0.095, 0.040), 0.010, seg=2)
    t.box("grattoir", (0, 0, 0.004), (0.148, 0.093, 0.009), 0.003)
    t.shake(0.0025, 0.012)
    t.done(60)


def lance():
    """Pistolet haute pression : la poignée est à l'origine, la buse regarde +Y."""
    t = Thing("lance")
    t.box("noir", (0, 0.02, 0.0), (0.045, 0.20, 0.060), 0.014, seg=2)
    t.box("noir", (0, -0.055, -0.075), (0.036, 0.050, 0.130), 0.012, rot("X", -14), 2)
    t.box("jaune", (0, 0.045, 0.032), (0.030, 0.105, 0.014), 0.005)
    t.tube("rouge", [(0, 0.005, -0.030), (0, 0.012, -0.060), (0, -0.006, -0.088)], 0.006, 6)
    t.tube("acier", [(0, 0.12, 0.004), (0, 0.55, 0.004), (0, 0.66, -0.012)], 0.0085, 10)
    t.rod("noir", (0, 0.66, -0.012), (0, 0.715, -0.022), 0.017, 12, 0.014)
    t.rod("jaune", (0, 0.13, 0.004), (0, 0.30, 0.004), 0.017, 12)
    t.tube("noir", [(0, -0.075, -0.135), (0, -0.10, -0.22), (0.02, -0.16, -0.34), (0.05, -0.26, -0.46)], 0.011, 8)
    t.done()


def nettoyeur():
    """Nettoyeur haute pression sur roulettes."""
    t = Thing("nettoyeur")
    t.box("jaune", (0, 0, 0.36), (0.30, 0.28, 0.42), 0.05, seg=3)
    t.box("noir", (0, 0, 0.12), (0.34, 0.32, 0.12), 0.03, seg=2)
    t.box("noir", (0, 0.145, 0.40), (0.20, 0.02, 0.16), 0.008)
    t.lathe("rouge", [(0, 0.014), (0.028, 0.014), (0.030, 0)], 14, Matrix.Translation((0.05, 0.155, 0.40)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    for x in (-0.18, 0.18):
        t.lathe("caoutchouc", [(0, 0.022), (0.095, 0.022), (0.105, 0.012), (0.105, -0.012), (0.095, -0.022), (0, -0.022)], 20,
                Matrix.Translation((x, -0.10, 0.105)) @ Matrix.Rotation(math.radians(90), 4, "Y"))
    t.tube("acier", [(-0.13, -0.13, 0.30), (-0.13, -0.15, 0.80), (-0.09, -0.16, 0.86), (0.09, -0.16, 0.86), (0.13, -0.15, 0.80), (0.13, -0.13, 0.30)], 0.011, 8)
    coil = []
    for i in range(61):
        a = TAU * i / 15
        coil.append((math.cos(a) * 0.115, 0.02 + math.sin(a) * 0.085, 0.585 + i * 0.0012))
    t.tube("noir", coil, 0.011, 6)
    t.done()


def brosse():
    t = Thing("brosse")
    t.tube("bleu", [(0, -0.17, 0.045), (0, -0.05, 0.040), (0, 0.0, 0.034)], 0.012, 8, radii=[0.014, 0.011, 0.013])
    t.box("bleu", (0, 0.06, 0.036), (0.055, 0.14, 0.018), 0.006)
    r = random.Random(2)
    for i in range(7):
        for j in range(3):
            x, y = -0.018 + j * 0.018, 0.002 + i * 0.019
            t.rod("crins", (x, y, 0.030), (x + r.uniform(-0.004, 0.004), y + r.uniform(-0.004, 0.004), 0.0), 0.0075, 5, 0.0095)
    t.done()


def chamois():
    t = Thing("chamois")

    def shape(u, v):
        x, y = (u - 0.5) * 0.24, (v - 0.5) * 0.20
        d = noise.noise(Vector((u * 3.1, v * 2.7, 4.0)))
        return (x * (1 - 0.1 * abs(d)), y * (1 - 0.12 * abs(d)), 0.022 + 0.022 * d + 0.008 * math.sin(u * 17 + v * 9))
    t.sheet("chamois", 1, 1, 18, 14, shape, 0.004)
    t.done(70)


# --- Livraisons --------------------------------------------------------------------------------------------

def cagette():
    """Panier d'osier à fond plein, deux anses."""
    t = Thing("cagette")
    w, d, h = 0.56, 0.36, 0.20
    t.box("osier", (0, 0, 0.010), (w - 0.03, d - 0.03, 0.016), 0.004)
    for k in range(7):
        z = 0.022 + k * (h - 0.03) / 6
        grow = 1.0 + 0.10 * k / 6
        pts = []
        n = 44
        for i in range(n):
            a = TAU * i / n
            c, s = math.cos(a), math.sin(a)
            q = (abs(c) ** 5 + abs(s) ** 5) ** (-1 / 5.0)
            wave = 0.004 * (1 if (i + k) % 2 else -1)
            pts.append((c * q * (w / 2 - 0.02 + wave) * grow, s * q * (d / 2 - 0.02 + wave) * grow, z))
        t.tube("osier", pts, 0.0105 if k < 6 else 0.014, 6, loop=True)
    for i in range(22):
        a = TAU * i / 22
        c, s = math.cos(a), math.sin(a)
        q = (abs(c) ** 5 + abs(s) ** 5) ** (-1 / 5.0)
        t.rod("bois", (c * q * (w / 2 - 0.02), s * q * (d / 2 - 0.02), 0.01), (c * q * (w / 2 - 0.02) * 1.10, s * q * (d / 2 - 0.02) * 1.10, h), 0.005, 5)
    for x in (-1, 1):
        t.tube("osier", [(x * 0.30, -0.075, h - 0.01), (x * 0.325, -0.055, h + 0.055), (x * 0.330, 0.0, h + 0.075), (x * 0.325, 0.055, h + 0.055), (x * 0.30, 0.075, h - 0.01)], 0.010, 6)
    t.done(60)


def baguette():
    t = Thing("baguette")
    n = 22
    pts, rad = [], []
    for i in range(n + 1):
        u = i / n
        pts.append(((u - 0.5) * 0.58, 0.004 * math.sin(u * 9), 0.030))
        rad.append(0.031 * min(1.0, math.sin(math.pi * min(max(u, 0.015), 0.985)) * 2.4) ** 0.6)
    t.tube("croute", pts, 0.03, 12, radii=rad)
    for v in t.bm.verts:
        v.co.z = 0.030 + (v.co.z - 0.030) * 0.82
    for k in range(5):                         # grignes
        x = -0.20 + k * 0.10
        t.tube("mie", [(x - 0.045, -0.010, 0.0535), (x, 0.0, 0.0565), (x + 0.045, 0.010, 0.0535)], 0.004, 6, radii=[0.001, 0.0065, 0.001])
    t.done(60)


def boule():
    t = Thing("boule")
    prof = [(0, 0), (0.085, 0.0), (0.112, 0.018), (0.118, 0.045), (0.100, 0.078), (0.060, 0.098), (0, 0.104)]
    t.lathe("croute", prof, 22)
    t.shake(0.004, 0.05)
    for a in (35, -35):
        d = rot("Z", a) @ Vector((1, 0, 0))
        t.tube("mie", [tuple(-d * 0.07 + Vector((0, 0, 0.088))), (0, 0, 0.105), tuple(d * 0.07 + Vector((0, 0, 0.088)))], 0.004, 6, radii=[0.001, 0.007, 0.001])
    t.done(60)


def sachet():
    """Sachet de croissants en papier kraft."""
    t = Thing("sachet")

    def side(sign):
        def shape(u, v):
            puff = 0.045 * math.sin(math.pi * min(u, 1)) * (1 - 0.75 * v) + 0.004
            c = 0.004 * noise.noise(Vector((u * 7, v * 7, sign)))
            return ((u - 0.5) * 0.19 * (1 - 0.06 * v), sign * puff + c, v * 0.235)
        return shape
    t.sheet("kraft", 1, 1, 12, 10, side(1))
    t.sheet("kraft", 1, 1, 12, 10, side(-1))
    t.box("kraft", (0, 0, 0.238), (0.178, 0.014, 0.028), 0.003)
    t.box("vert", (0, 0.042, 0.105), (0.080, 0.004, 0.060), 0.001)
    t.done(60)


def journal():
    t = Thing("journal")
    pts = []
    for i in range(42):
        a = i / 41 * TAU * 2.6
        pts.append((math.cos(a) * (0.012 + 0.0062 * a / TAU * 2), math.sin(a) * (0.012 + 0.0062 * a / TAU * 2)))
    b = bmesh.new()
    rows = [[b.verts.new((x, p[0], p[1] + 0.040)) for p in pts] for x in (-0.145, 0.145)]
    for i in range(len(pts) - 1):
        b.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
    bmesh.ops.solidify(b, geom=b.faces[:], thickness=0.0022)
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    t.add("journal", b)
    for k, (x, w) in enumerate([(-0.095, 0.060), (-0.02, 0.070), (0.065, 0.085)]):      # colonnes imprimées
        for j in range(4):
            a = math.radians(35 + j * 24)
            t.box("encre", (x, math.cos(a) * 0.0455, 0.040 + math.sin(a) * 0.0455), (w, 0.0010, 0.0080 if j else 0.013), 0, rot("X", math.degrees(a) - 90))
    t.lathe("rouge", [(0.0475, -0.006), (0.0475, 0.006)], 24, Matrix.Translation((0.0, 0, 0.040)) @ Matrix.Rotation(math.radians(90), 4, "Y"))
    t.done(60)


def colis(name, w, d, h, tape):
    t = Thing(name)
    t.box("carton", (0, 0, h / 2), (w, d, h), 0.004)
    t.box("ruban", (0, 0, h + 0.0004), (w + 0.0015, 0.050, 0.0012), 0)
    for s in (-1, 1):
        t.box("ruban", (s * (w / 2 + 0.0004), 0, h - 0.045), (0.0012, 0.050, 0.09), 0)
    t.box("papier", (w * 0.18, d * 0.24, h + 0.0010), (w * 0.40, d * 0.30, 0.0010), 0)
    for k in range(3):
        t.box("encre", (w * 0.16, d * 0.30 - k * d * 0.065, h + 0.0018), (w * (0.28 - 0.05 * k), d * 0.022, 0.0006), 0)
    if tape:
        t.box("rouge", (0, d / 2 + 0.0004, h * 0.55), (w * 0.52, 0.0010, h * 0.20), 0)
    for s in (-1, 1):                                       # rabats
        t.box("noir", (s * w * 0.0, s * 0.0, h + 0.0002), (0.0015, d * 0.99, 0.0006), 0)
    t.done()


# --- Casse ----------------------------------------------------------------------------------------------------

def balance():
    """Bascule de ferrailleur : plateau, colonne, afficheur."""
    t = Thing("balance")
    t.box("jaune", (0, 0, 0.055), (1.30, 1.00, 0.070), 0.015)
    t.box("acier", (0, 0, 0.097), (1.24, 0.94, 0.012), 0.004)
    for i in range(9):
        t.box("alu_brut", (-0.52 + i * 0.13, 0, 0.105), (0.030, 0.86, 0.004), 0.001)
    for x in (-0.58, 0.58):
        for y in (-0.42, 0.42):
            t.rod("noir", (x, y, 0.0), (x, y, 0.03), 0.045, 12)
    t.rod("gris", (0, -0.60, 0.0), (0, -0.60, 1.18), 0.035, 14)
    t.box("gris", (0, -0.60, 0.03), (0.30, 0.22, 0.05), 0.012)
    t.box("noir", (0, -0.585, 1.27), (0.46, 0.11, 0.24), 0.022, rot("X", 14), 2)
    t.box("ecran", (0, -0.527, 1.300), (0.38, 0.006, 0.12), 0.002, rot("X", 14))
    t.done()


def benne():
    """Petite benne de tri, ouverte dessus."""
    t = Thing("benne")
    w, d, h, k = 1.9, 1.15, 0.95, 0.05
    t.box("vert", (0, 0, 0.12), (w - 0.10, d - 0.10, 0.05), 0.005)
    for s in (-1, 1):
        t.box("vert", (0, s * (d / 2 - k / 2), 0.10 + h / 2), (w, k * 0.8, h - 0.02), 0.006, rot("X", -s * 5))
        t.box("vert", (s * (w / 2 - k / 2), 0, 0.10 + h / 2), (k * 0.8, d + 0.05, h - 0.02), 0.006, rot("Y", s * 5))
    for x in (-0.72, -0.36, 0.0, 0.36, 0.72):
        for s in (-1, 1):
            t.box("vert", (x, s * (d / 2 + 0.028), 0.52), (0.06, 0.05, 0.80), 0.008, rot("X", -s * 5))
    rim = [(-w / 2 - 0.04, -d / 2 - 0.07), (w / 2 + 0.04, -d / 2 - 0.07), (w / 2 + 0.04, d / 2 + 0.07), (-w / 2 - 0.04, d / 2 + 0.07)]
    for i in range(4):
        a, b = rim[i], rim[(i + 1) % 4]
        t.rod("fonte", (a[0], a[1], 1.06), (b[0], b[1], 1.06), 0.033, 8)
    for x in (-0.7, 0.7):
        t.box("fonte", (x, 0, 0.05), (0.12, d - 0.1, 0.10), 0.01)
    t.box("rouille", (0, 0, 0.150), (w - 0.14, d - 0.14, 0.012), 0)
    t.shake(0.006, 0.4)
    t.done()


def culasse():
    t = Thing("culasse")
    t.box("alu_brut", (0, 0, 0.065), (0.42, 0.20, 0.11), 0.010, seg=2)
    for i in range(4):
        x = -0.15 + i * 0.10
        t.lathe("noir", [(0, 0.0), (0.034, 0.0), (0.034, 0.004)], 16, Matrix.Translation((x, 0, 0.1185)))
        t.lathe("alu", [(0.034, 0.0), (0.040, 0.004), (0.044, 0.0)], 16, Matrix.Translation((x, 0, 0.119)))
        t.rod("noir", (x, 0.099, 0.060), (x, 0.103, 0.060), 0.021, 12)
        t.rod("fonte", (x + 0.05, 0.06, 0.10), (x + 0.05, 0.06, 0.135), 0.008, 8)
    t.box("alu_brut", (0.225, 0, 0.055), (0.05, 0.13, 0.08), 0.012)
    t.done()


def carter():
    t = Thing("carter")
    t.lathe("alu_brut", [(0, 0.16), (0.055, 0.16), (0.075, 0.13), (0.16, 0.035), (0.185, 0.03), (0.185, 0.0), (0.165, 0.0), (0.150, 0.02), (0, 0.10)], 26)
    for i in range(8):
        a = TAU * i / 8
        d = Vector((math.cos(a), math.sin(a), 0))
        t.box("alu_brut", tuple(d * 0.115 + Vector((0, 0, 0.075))), (0.012, 0.10, 0.075), 0.003, rot("Z", math.degrees(a) - 90) @ rot("X", -40))
        t.rod("fonte", tuple(d * 0.176 + Vector((0, 0, 0.03))), tuple(d * 0.176 + Vector((0, 0, 0.042))), 0.008, 6)
    t.done()


def radiateur(name, metal):
    t = Thing(name)
    t.box("noir" if metal == "alu" else metal, (0, 0, 0.030), (0.46, 0.30, 0.030), 0.002)
    for i in range(24):
        t.box(metal, (-0.215 + i * 0.0187, 0, 0.030), (0.005, 0.292, 0.038), 0)
    for s in (-1, 1):
        t.box(metal if metal == "alu" else "laiton", (s * 0.250, 0, 0.032), (0.050, 0.32, 0.054), 0.012, seg=2)
    t.rod(metal if metal == "alu" else "laiton", (0.25, 0.12, 0.06), (0.25, 0.12, 0.10), 0.018, 12)
    t.rod(metal if metal == "alu" else "laiton", (-0.25, -0.12, 0.06), (-0.25, -0.12, 0.10), 0.018, 12)
    t.done()


def cables():
    """Faisceau électrique : gaines de couleur, bouts dénudés en cuivre."""
    t = Thing("cables")
    r = random.Random(7)
    for k, m in enumerate(["noir", "rouge", "bleu", "noir", "jaune", "vert"]):
        pts = []
        ph = r.uniform(0, TAU)
        for i in range(34):
            a = TAU * i / 13 + ph * 0.1
            q = 0.115 + 0.018 * math.sin(i * 0.9 + k) + k * 0.004
            pts.append((math.cos(a) * q * 1.25, math.sin(a) * q, 0.022 + 0.018 * (i / 13) + 0.012 * math.sin(i * 1.3 + ph)))
        t.tube(m, pts, 0.008, 6)
        end, prev = Vector(pts[-1]), Vector(pts[-2])
        t.rod("cuivre", tuple(end), tuple(end + (end - prev).normalized() * 0.055), 0.006, 6)
    t.done(60)


def tuyau():
    t = Thing("tuyau")
    pts = []
    for i in range(72):
        a = TAU * i / 20
        pts.append((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.014 + 0.024 * i / 20))
    pts += [(0.15, -0.10 + 0.04 * k, 0.10 + 0.01 * k) for k in range(4)]
    t.tube("cuivre", pts, 0.0115, 8)
    t.done(60)


def disque():
    t = Thing("disque")
    t.lathe("acier", [(0.058, 0.022), (0.128, 0.022), (0.130, 0.020), (0.130, 0.002), (0.128, 0.0), (0.058, 0.0)], 36)
    t.lathe("rouille", [(0.034, 0.052), (0.066, 0.052), (0.071, 0.046), (0.071, 0.010), (0.062, 0.010), (0.062, 0.044), (0.034, 0.044)], 30, closed=True)
    for i in range(5):
        a = TAU * i / 5
        t.rod("noir", (math.cos(a) * 0.050, math.sin(a) * 0.050, 0.050), (math.cos(a) * 0.050, math.sin(a) * 0.050, 0.0526), 0.0065, 10)
    t.done()


def ressort():
    t = Thing("ressort")
    pts = []
    for i in range(121):
        a = TAU * i / 18
        pts.append((math.cos(a) * 0.062, math.sin(a) * 0.062, 0.010 + 0.30 * i / 120))
    t.tube("rouille", [(p[2] - 0.16, p[0], p[1] + 0.07) for p in pts], 0.0075, 8)
    t.done(60)


def cornieres():
    """Bouts de cornière et de tube attachés par un fil de fer."""
    t = Thing("cornieres")
    r = random.Random(3)
    for i in range(5):
        y = -0.05 + i * 0.024
        z = 0.02 + (i % 2) * 0.032
        l = r.uniform(0.55, 0.72)
        t.box("rouille", (r.uniform(-0.03, 0.03), y, z), (l, 0.036, 0.006), 0.001, rot("Z", r.uniform(-3, 3)))
        t.box("rouille", (r.uniform(-0.03, 0.03), y - 0.016, z + 0.016), (l, 0.006, 0.036), 0.001, rot("Z", r.uniform(-3, 3)))
    t.rod("rouille", (-0.36, 0.02, 0.085), (0.33, -0.01, 0.085), 0.018, 10)
    for x in (-0.17, 0.19):
        t.tube("acier", [(x, -0.085, 0.0), (x, -0.085, 0.09), (x, 0.0, 0.112), (x, 0.075, 0.09), (x, 0.075, 0.0), (x, 0.0, -0.002)], 0.003, 5, loop=True)
    t.done()


def bidon_plastique():
    t = Thing("bidon_plastique")
    t.box("blanc", (0, 0, 0.14), (0.20, 0.13, 0.28), 0.028, seg=3)
    t.rod("bleu", (0.05, 0, 0.28), (0.05, 0, 0.315), 0.022, 14)
    t.tube("blanc", [(-0.07, 0, 0.27), (-0.055, 0, 0.315), (0.0, 0, 0.318), (0.02, 0, 0.28)], 0.013, 8)
    t.box("bleu", (0, 0.0655, 0.13), (0.13, 0.002, 0.13), 0)
    t.done()


def tole_pare_choc():
    """Pare-chocs en plastique peint façon chrome : ce n'est pas du métal."""
    t = Thing("pare_chocs")

    def shape(u, v):
        x = (u - 0.5) * 1.25
        bend = 0.16 * (abs(u - 0.5) * 2) ** 4
        a = math.radians(-70 + 140 * v)
        return (x, 0.06 * math.cos(a) - bend, 0.085 + 0.075 * math.sin(a))
    t.sheet("gris", 1, 1, 26, 8, shape, 0.004)
    t.box("noir", (0, 0.056, 0.085), (1.02, 0.014, 0.022), 0.003)
    t.done(60)


def canettes():
    """Sac de canettes écrasées : de l'alu, léger mais bon à prendre."""
    t = Thing("canettes")
    r = random.Random(11)
    for i in range(22):
        a, q = r.uniform(0, TAU), 0.17 * math.sqrt(r.random())
        c = Vector((math.cos(a) * q, math.sin(a) * q * 0.8, 0.03 + r.random() * 0.17 * (1 - q / 0.25)))
        m = Matrix.Translation(c) @ Matrix.Rotation(r.uniform(0, 3), 4, "X") @ Matrix.Rotation(r.uniform(0, 3), 4, "Y")
        body = ["rouge", "alu", "bleu", "alu", "vert"][i % 5]
        t.lathe(body, [(0.026, -0.030), (0.032, -0.024), (0.028, 0.0), (0.032, 0.024), (0.026, 0.030)], 10, m)
        t.lathe("alu", [(0, -0.028), (0.026, -0.030)], 10, m)
        t.lathe("alu", [(0.026, 0.030), (0, 0.028)], 10, m)
    t.done(60)


# --- Garage --------------------------------------------------------------------------------------------------------

def cle():
    """Clé dynamométrique : la douille est à l'origine, l'axe de la vis suit Z, le manche part vers +X."""
    t = Thing("cle")
    t.rod("chrome", (0, 0, 0.0), (0, 0, 0.046), 0.0145, 16)
    t.lathe("chrome", [(0, 0.074), (0.021, 0.074), (0.024, 0.070), (0.024, 0.050), (0.021, 0.046), (0, 0.046)], 20)
    t.rod("chrome", (0.018, 0, 0.060), (0.27, 0, 0.060), 0.0085, 10)
    t.rod("noir", (0.27, 0, 0.060), (0.41, 0, 0.060), 0.0145, 14)
    t.rod("rouge", (0.405, 0, 0.060), (0.425, 0, 0.060), 0.0155, 14)
    t.box("ecran", (0.225, 0, 0.069), (0.05, 0.012, 0.004), 0.001)
    t.done()


def cle_plate():
    t = Thing("cle_plate")
    t.box("chrome", (0.085, 0, 0.004), (0.13, 0.014, 0.006), 0.002)
    t.lathe("chrome", [(0.0075, 0.0), (0.014, 0.0), (0.014, 0.008), (0.0075, 0.008)], 6, closed=True)
    t.lathe("chrome", [(0.008, 0.0), (0.015, 0.0), (0.015, 0.008), (0.008, 0.008)], 6, Matrix.Translation((0.165, 0, 0)), closed=True)
    t.done()


def bac():
    """Bac de vidange, large et bas."""
    t = Thing("bac")
    t.lathe("noir", [(0, 0.008), (0.19, 0.008), (0.205, 0.0), (0.215, 0.01), (0.245, 0.105), (0.262, 0.107), (0.262, 0.115), (0.238, 0.115), (0.205, 0.02), (0, 0.018)], 30)
    t.done()


def bidon_huile():
    t = Thing("bidon_huile")
    t.box("bleu", (0, 0, 0.13), (0.20, 0.105, 0.25), 0.022, seg=2)
    t.rod("noir", (0.055, 0, 0.255), (0.055, 0, 0.295), 0.021, 14)
    t.box("jaune", (0, 0.0535, 0.125), (0.15, 0.002, 0.11), 0)
    t.box("noir", (0, 0.0548, 0.130), (0.10, 0.001, 0.028), 0)
    t.tube("bleu", [(-0.075, 0, 0.245), (-0.065, 0, 0.290), (-0.005, 0, 0.292), (0.015, 0, 0.250)], 0.012, 8)
    t.done()


def filtre():
    t = Thing("filtre")
    t.lathe("jaune", [(0, 0.0), (0.030, 0.0), (0.038, 0.008), (0.038, 0.078), (0.036, 0.082)], 14)
    t.lathe("noir", [(0.036, 0.082), (0.034, 0.088), (0.026, 0.088), (0.024, 0.082), (0, 0.080)], 14)
    t.done(30)


def bouchon():
    """Bouchon de vidange et son joint : axe Z."""
    t = Thing("bouchon")
    t.lathe("acier", [(0, 0.0), (0.0125, 0.0), (0.0125, 0.012), (0, 0.012)], 6)
    t.lathe("cuivre", [(0.008, 0.012), (0.0165, 0.012), (0.0165, 0.0145), (0.008, 0.0145)], 18, closed=True)
    t.lathe("acier", [(0.008, 0.0145), (0.008, 0.030), (0, 0.030)], 12)
    t.done(30)


def plaquettes():
    """Une plaquette de frein : plaque d'acier et garniture, posée debout. La garniture regarde +Y."""
    for name, lining in (("plaquette_neuve", 0.012), ("plaquette_usee", 0.0025)):
        t = Thing(name)
        t.box("acier" if lining > 0.01 else "rouille", (0, 0, 0.0), (0.125, 0.0055, 0.050), 0.002)
        t.box("acier" if lining > 0.01 else "rouille", (0, 0, 0.0), (0.150, 0.0050, 0.016), 0.001)
        t.box("plaquette", (0, 0.0028 + lining / 2, 0.0), (0.105, lining, 0.046), 0.001)
        if lining > 0.01:
            t.box("noir", (0, 0.0030 + lining, 0.0), (0.003, 0.001, 0.046), 0)
        t.done()


def cosse():
    t = Thing("cosse")
    t.lathe("laiton", [(0.0095, 0.0), (0.0165, 0.0), (0.0165, 0.016), (0.0095, 0.016)], 16, closed=True)
    t.box("laiton", (0.022, 0, 0.008), (0.018, 0.012, 0.014), 0.002)
    t.rod("acier", (0.024, -0.012, 0.008), (0.024, 0.012, 0.008), 0.0045, 6)
    t.done()


def entonnoir():
    t = Thing("entonnoir")
    t.lathe("rouge", [(0.075, 0.15), (0.078, 0.152), (0.078, 0.140), (0.016, 0.070), (0.012, 0.0), (0.010, 0.0), (0.013, 0.070), (0.072, 0.140)], 24, closed=True)
    t.done()


# --- Chine : trouvailles à retaper ----------------------------------------------------------------------------------
# Toutes regardent +Y (leur beau côté), debout, base à zéro.

def face(m4=None):
    return Matrix.Rotation(math.radians(-90), 4, "X") if m4 is None else m4 @ Matrix.Rotation(math.radians(-90), 4, "X")


def trouvailles():
    # enjoliveur à rayons
    t = Thing("enjoliveur")
    m = Matrix.Translation((0, 0, 0.19)) @ Matrix.Rotation(math.radians(-90), 4, "X")
    t.lathe("chrome", [(0, 0.045), (0.030, 0.043), (0.048, 0.030), (0.075, 0.022), (0.135, 0.030), (0.150, 0.026), (0.178, 0.018), (0.186, 0.004), (0.182, -0.004), (0, -0.004)], 44, m)
    for i in range(20):
        a = TAU * i / 20
        d = Vector((math.cos(a), 0, math.sin(a)))
        t.rod("chrome", tuple(d * 0.055 + Vector((0, 0.030, 0.19))), tuple(d * 0.132 + Vector((0, 0.031, 0.19))), 0.0045, 6, 0.0065)
    t.done(35)
    # phare additionnel
    t = Thing("phare_ancien")
    m = Matrix.Translation((0, 0, 0.15)) @ Matrix.Rotation(math.radians(-90), 4, "X")
    t.lathe("chrome", [(0, -0.10), (0.05, -0.095), (0.09, -0.06), (0.108, -0.01), (0.112, 0.012), (0.118, 0.016), (0.118, 0.030), (0.108, 0.034), (0.100, 0.026)], 36, m)
    t.lathe("verre", [(0.102, 0.026), (0.080, 0.038), (0.040, 0.045), (0, 0.047)], 30, m)
    t.rod("noir", (0, -0.02, 0.0), (0, -0.02, 0.045), 0.012, 10)
    t.box("noir", (0, -0.02, 0.006), (0.09, 0.06, 0.012), 0.004)
    t.done(35)
    # plaque émaillée
    t = Thing("plaque_email")
    t.box("email_bleu", (0, 0, 0.16), (0.46, 0.010, 0.30), 0.006)
    t.box("email_blanc", (0, 0.0052, 0.16), (0.43, 0.004, 0.27), 0.004)
    t.box("email_bleu", (0, 0.0075, 0.16), (0.41, 0.003, 0.25), 0.003)
    for i, w in enumerate((0.30, 0.24)):
        t.box("email_blanc", (0, 0.0095, 0.205 - i * 0.075), (w, 0.002, 0.038), 0.002)
    for x in (-0.205, 0.205):
        t.rod("laiton", (x, 0.004, 0.285), (x, 0.011, 0.285), 0.007, 10)
    t.done()
    # autoradio
    t = Thing("autoradio")
    t.box("gris", (0, -0.05, 0.075), (0.185, 0.12, 0.058), 0.003)
    t.box("noir", (0, 0.014, 0.075), (0.195, 0.012, 0.066), 0.004)
    t.box("ecran", (0, 0.0215, 0.088), (0.092, 0.003, 0.020), 0.001)
    for x in (-0.078, 0.078):
        t.lathe("chrome", [(0, 0.022), (0.012, 0.022), (0.014, 0.019), (0.0145, 0.0)], 18, Matrix.Translation((x, 0.020, 0.077)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    for i in range(5):
        t.box("chrome", (-0.044 + i * 0.022, 0.022, 0.058), (0.017, 0.006, 0.010), 0.001)
    t.box("bois", (0, -0.03, 0.021), (0.24, 0.16, 0.042), 0.004)
    t.done()
    # cric en fonte
    t = Thing("cric")
    t.lathe("rouge", [(0, 0.0), (0.085, 0.0), (0.085, 0.015), (0.050, 0.035), (0.038, 0.16), (0.045, 0.19), (0.040, 0.20), (0, 0.20)], 22)
    t.rod("acier", (0, 0, 0.20), (0, 0, 0.27), 0.017, 14)
    t.lathe("rouge", [(0, 0.27), (0.034, 0.27), (0.034, 0.285), (0, 0.290)], 18)
    t.rod("acier", (-0.13, 0.03, 0.115), (0.13, 0.03, 0.115), 0.008, 8)
    for x in (-0.13, 0.13):
        ball(t, "acier", (x, 0.03, 0.115), 0.014, 8)
    t.done()
    # boîte à outils
    t = Thing("caisse_outils")
    t.box("bleu", (0, 0, 0.085), (0.42, 0.19, 0.17), 0.008)
    t.box("bleu", (0, 0, 0.180), (0.43, 0.20, 0.024), 0.008)
    t.tube("chrome", [(-0.09, 0, 0.19), (-0.085, 0, 0.235), (0.085, 0, 0.235), (0.09, 0, 0.19)], 0.008, 8)
    for x in (-0.12, 0.12):
        t.box("chrome", (x, 0.099, 0.162), (0.035, 0.008, 0.045), 0.002)
    t.box("blanc", (0, 0.0965, 0.085), (0.16, 0.002, 0.045), 0)
    t.done()
    # volant bois
    t = Thing("volant_bois")
    t.tube("bois", [(math.cos(TAU * i / 40) * 0.175, 0, 0.19 + math.sin(TAU * i / 40) * 0.175) for i in range(40)], 0.0135, 10, loop=True)
    for a in (0, 180, 270):
        d = Vector((math.cos(math.radians(a)), 0, math.sin(math.radians(a))))
        t.box("alu", tuple(d * 0.10 + Vector((0, 0.006, 0.19))), (0.15, 0.004, 0.030), 0.002, rot("Y", -a))
    t.lathe("noir", [(0, 0.030), (0.030, 0.028), (0.040, 0.016), (0.042, 0.0)], 24, Matrix.Translation((0, 0.006, 0.19)) @ Matrix.Rotation(math.radians(-90), 4, "X"))
    t.done(35)
    # pompe à pied : corps rouge et manomètre
    t = Thing("bidon_vintage")
    t.lathe("vert", [(0, 0.0), (0.085, 0.0), (0.088, 0.006), (0.088, 0.225), (0.080, 0.235), (0.030, 0.262), (0.022, 0.265), (0.022, 0.285), (0, 0.285)], 28)
    t.lathe("jaune", [(0.0886, 0.075), (0.0892, 0.078), (0.0892, 0.165), (0.0886, 0.168)], 28)
    t.tube("vert", [(-0.05, 0, 0.245), (-0.052, 0, 0.300), (0.0, 0, 0.315), (0.052, 0, 0.300), (0.05, 0, 0.245)], 0.006, 8)
    t.done(35)


def bombe():
    """Bombe de peinture : la buse regarde +Y."""
    t = Thing("bombe")
    t.lathe("blanc", [(0, 0.0), (0.030, 0.0), (0.033, 0.004), (0.033, 0.150), (0.029, 0.162), (0.012, 0.170), (0, 0.170)], 22)
    t.rod("noir", (0, 0, 0.170), (0, 0, 0.188), 0.009, 12)
    t.rod("rouge", (0, 0, 0.022), (0, 0, 0.115), 0.0336, 22)
    t.done(35)


def cale():
    """Papier de verre sur sa cale."""
    t = Thing("cale")
    t.box("bois_clair", (0, 0, 0.022), (0.115, 0.065, 0.032), 0.006, seg=2)
    t.box("cuir", (0, 0, 0.003), (0.120, 0.070, 0.006), 0.002)
    t.done()


def brosse_metal():
    t = Thing("brosse_metal")
    t.box("bois_clair", (0, -0.05, 0.030), (0.032, 0.25, 0.018), 0.007, seg=2)
    r = random.Random(5)
    for i in range(8):
        for j in range(3):
            x, y = -0.010 + j * 0.010, -0.005 + i * 0.010
            t.rod("laiton", (x, y, 0.024), (x + r.uniform(-0.003, 0.003), y + r.uniform(-0.003, 0.003), 0.0), 0.0030, 4)
    t.done()


# --- Devant le garage --------------------------------------------------------------------------------------------------

def panneau():
    """Tableau d'annonces : deux poteaux, un fond de liège, un petit toit. La face regarde +Y."""
    t = Thing("panneau")
    for x in (-0.80, 0.80):
        t.box("bois", (x, 0, 1.05), (0.085, 0.085, 2.10), 0.008)
    t.box("bois", (0, 0, 1.46), (1.56, 0.05, 1.02), 0.006)
    t.box("liege", (0, 0.027, 1.46), (1.44, 0.012, 0.90), 0.002)
    for z in (0.96, 1.96):
        t.box("bois_clair", (0, 0.034, z), (1.60, 0.03, 0.07), 0.006)
    for x in (-0.755, 0.755):
        t.box("bois_clair", (x, 0.034, 1.46), (0.07, 0.03, 0.96), 0.006)
    for s in (-1, 1):
        t.box("vert", (0, s * 0.155, 2.20), (1.96, 0.37, 0.028), 0.004, rot("X", -s * 26))
    r = random.Random(9)
    for i in range(9):
        x = -0.54 + (i % 5) * 0.27 + r.uniform(-0.03, 0.03)
        z = 1.66 if i < 5 else 1.24
        if i >= 5:
            x = -0.50 + (i - 5) * 0.32 + r.uniform(-0.03, 0.03)
        w, h = r.uniform(0.16, 0.21), r.uniform(0.21, 0.28)
        turn = rot("Y", r.uniform(-6, 6))
        t.box(["papier", "jaune", "papier", "papier", "papier"][i % 5] if i != 6 else "papier", (x, 0.0355, z), (w, 0.0022, h), 0, turn)
        for k in range(4):
            t.box("encre", tuple(Vector((x, 0.0372, z)) + turn @ Vector((-0.01 * (k % 2), 0, h * (0.30 - 0.18 * k)))), (w * (0.66 if k else 0.78), 0.0008, 0.018 if k == 0 else 0.008), 0, turn)
        ball(t, ["rouge", "bleu", "vert"][i % 3], (x, 0.040, z + h * 0.42), 0.009, 8)
    t.done()


def porte():
    """Porte d'entrée entrouverte : le battant est à part, sa charnière à l'origine."""
    t = Thing("battant")
    t.box("bois", (0.50, 0, 1.10), (1.00, 0.045, 2.20), 0.006)
    for x in (0.27, 0.73):
        for z, h in ((0.55, 0.72), (1.55, 0.95)):
            t.box("bois_clair", (x, 0.024, z), (0.32, 0.008, h), 0.006)
            t.box("bois", (x, 0.028, z), (0.24, 0.008, h - 0.08), 0.004)
    ball(t, "laiton", (0.92, 0.055, 1.05), 0.028, 12)
    t.done()


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    seau("seau_mousse", "bleu", True)
    seau("seau_eau", "rouge", False)
    eponge(); lance(); nettoyeur(); brosse(); chamois()
    cagette(); baguette(); boule(); sachet(); journal()
    colis("colis_petit", 0.24, 0.18, 0.12, False)
    colis("colis_moyen", 0.34, 0.26, 0.22, True)
    colis("colis_long", 0.62, 0.15, 0.13, True)
    balance(); benne(); culasse(); carter(); radiateur("radiateur_alu", "alu"); radiateur("radiateur_cuivre", "cuivre")
    cables(); tuyau(); disque(); ressort(); cornieres(); bidon_plastique(); tole_pare_choc(); canettes()
    cle(); cle_plate(); bac(); bidon_huile(); filtre(); bouchon(); plaquettes(); cosse(); entonnoir()
    trouvailles(); bombe(); cale(); brosse_metal()
    panneau(); porte()
    total = 0
    for o in sorted(bpy.data.objects, key=lambda o: o.name):
        n = sum(len(p.vertices) - 2 for p in o.data.polygons)
        total += n
        print("%-18s %6d triangles, %d matières" % (o.name, n, len(o.data.materials)))
    bpy.ops.export_scene.gltf(filepath=sys.argv[1], export_format="GLB", export_apply=True, export_yup=True, export_vertex_color="NONE")
    print(total, "triangles en tout")


if __name__ == "__main__":
    main()
