"""Briques des modèles « de près » (moteurs, habitacles) : une seule matière par pièce.

Chaque sommet porte un numéro de palette (couleur, métal, grain…) lu par meca.gdshader : une pièce
entière se dessine donc en un seul appel. Rangement dans les sommets :
  UV    position dans la planche d'étiquettes, longueur le long d'un tuyau, ou centre de rotation d'une poulie
  UV2   x : numéro de palette / 64, y : part du mouvement du bloc moteur (durites souples)
  Col   r : arête usée, g : ombre de contact, b : rotation (0 = fixe, sinon 0.1 + rapport / 5 ; 1 = ventilateur)
"""
import json
import math
import os

import bpy  # doit être importé avant bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

import pieces
from pieces import Part

pieces.MATS["meca"] = ((0.3, 0.3, 0.3, 1), 0.5, 0.0)
pieces.MATS["verre"] = ((0.1, 0.1, 0.1, 0.2), 0.05, 0.0)
APART = ("mirror", "verre")               # surfaces qui gardent leur propre matière
RX = lambda a: Matrix.Rotation(a, 3, "X")
RY = lambda a: Matrix.Rotation(a, 3, "Y")
RZ = lambda a: Matrix.Rotation(a, 3, "Z")

# genre de surface : voir meca.gdshader
UNI, CAST, RUBBER, HEAT, TANK, FINS, LOOM, LABEL, BELT, QUILT, BRAID, PAINT, CRACKLE, FABRIC, LEATHER, CARPET, GLOW, WOOD = range(18)

# nom : (couleur linéaire, rugosité, métal, genre, taille du grain, force du relief, rouille, poussière, huile, arêtes)
PALETTE = {
    "tole": ((0.30, 0.04, 0.035), 0.42, 0.10, PAINT, 1.0, 0.25, 1.0, 0.8, 0.3, 0.2),
    "fonte": ((0.105, 0.098, 0.092), 0.72, 0.55, CAST, 1.0, 1.0, 1.0, 0.6, 1.0, 0.5),
    "fonte_peinte": ((0.030, 0.034, 0.040), 0.55, 0.15, CAST, 1.0, 0.8, 0.7, 0.7, 1.0, 0.6),
    "alu": ((0.46, 0.455, 0.445), 0.50, 0.92, CAST, 1.0, 0.9, 0.0, 0.7, 0.9, 0.7),
    "alu_fin": ((0.56, 0.555, 0.545), 0.34, 0.95, UNI, 1.0, 0.2, 0.0, 0.6, 0.6, 0.5),
    "acier": ((0.42, 0.415, 0.40), 0.38, 0.95, UNI, 1.0, 0.2, 0.8, 0.5, 0.6, 0.3),
    "acier_noir": ((0.018, 0.018, 0.019), 0.42, 0.35, UNI, 1.0, 0.15, 0.6, 0.8, 0.6, 0.9),
    "zinc_jaune": ((0.50, 0.37, 0.15), 0.38, 0.85, UNI, 1.0, 0.15, 0.5, 0.5, 0.5, 0.2),
    "zinc": ((0.50, 0.51, 0.53), 0.36, 0.90, UNI, 1.0, 0.15, 0.5, 0.5, 0.5, 0.2),
    "echappement": ((0.20, 0.165, 0.145), 0.58, 0.75, HEAT, 1.0, 0.5, 0.9, 0.2, 0.2, 0.2),
    "inox": ((0.47, 0.45, 0.42), 0.30, 0.95, HEAT, 1.0, 0.1, 0.2, 0.2, 0.2, 0.2),
    "ecran": ((0.52, 0.51, 0.49), 0.44, 0.92, HEAT, 1.0, 0.3, 0.3, 0.5, 0.3, 0.2),
    "plastique": ((0.016, 0.016, 0.017), 0.56, 0.0, UNI, 1.0, 0.8, 0.0, 1.0, 0.5, 0.3),
    "plastique_lisse": ((0.012, 0.012, 0.013), 0.34, 0.0, UNI, 1.0, 0.15, 0.0, 1.0, 0.5, 0.2),
    "plastique_gris": ((0.11, 0.112, 0.115), 0.52, 0.0, UNI, 1.0, 0.6, 0.0, 1.0, 0.5, 0.3),
    "plastique_bleu": ((0.022, 0.075, 0.25), 0.45, 0.0, UNI, 1.0, 0.3, 0.0, 0.8, 0.4, 0.2),
    "plastique_vert": ((0.030, 0.17, 0.07), 0.45, 0.0, UNI, 1.0, 0.3, 0.0, 0.8, 0.4, 0.2),
    "plastique_rouge": ((0.40, 0.020, 0.016), 0.42, 0.0, UNI, 1.0, 0.3, 0.0, 0.8, 0.4, 0.2),
    "plastique_jaune": ((0.62, 0.42, 0.025), 0.42, 0.0, UNI, 1.0, 0.3, 0.0, 0.8, 0.4, 0.2),
    "durite": ((0.013, 0.013, 0.0135), 0.62, 0.0, RUBBER, 1.0, 0.5, 0.0, 1.0, 0.6, 0.1),
    "durite_rouge": ((0.25, 0.022, 0.018), 0.45, 0.0, RUBBER, 1.0, 0.3, 0.0, 0.8, 0.5, 0.1),
    "silicone_bleue": ((0.016, 0.055, 0.24), 0.42, 0.0, RUBBER, 1.0, 0.3, 0.0, 0.8, 0.5, 0.1),
    "gaine": ((0.015, 0.015, 0.016), 0.55, 0.0, LOOM, 1.0, 1.0, 0.0, 1.0, 0.5, 0.1),
    "tresse": ((0.36, 0.36, 0.35), 0.40, 0.80, BRAID, 1.0, 1.0, 0.1, 0.6, 0.5, 0.1),
    "soufflet": ((0.36, 0.35, 0.33), 0.55, 0.65, LOOM, 3.0, 1.0, 0.0, 0.7, 0.4, 0.2),
    "fil_noir": ((0.012, 0.012, 0.013), 0.40, 0.0, RUBBER, 1.0, 0.1, 0.0, 0.8, 0.4, 0.0),
    "fil_rouge": ((0.42, 0.018, 0.014), 0.40, 0.0, RUBBER, 1.0, 0.1, 0.0, 0.8, 0.4, 0.0),
    "fil_bleu": ((0.022, 0.070, 0.34), 0.40, 0.0, RUBBER, 1.0, 0.1, 0.0, 0.8, 0.4, 0.0),
    "fil_jaune": ((0.58, 0.40, 0.03), 0.40, 0.0, RUBBER, 1.0, 0.1, 0.0, 0.8, 0.4, 0.0),
    "cache": ((0.05, 0.05, 0.052), 0.42, 0.10, CRACKLE, 1.0, 1.0, 0.3, 0.8, 0.8, 1.0),
    "lettres": ((0.62, 0.61, 0.60), 0.28, 0.95, UNI, 1.0, 0.1, 0.0, 0.5, 0.4, 0.2),
    "bac": ((0.62, 0.62, 0.55), 0.32, 0.0, TANK, 1.0, 0.2, 0.0, 0.8, 0.3, 0.0),
    "ailettes": ((0.075, 0.075, 0.078), 0.50, 0.75, FINS, 1.0, 1.0, 0.0, 0.7, 0.3, 0.0),
    "etiquette": ((0.8, 0.8, 0.78), 0.40, 0.0, LABEL, 1.0, 0.0, 0.0, 0.9, 0.7, 0.0),
    "courroie": ((0.014, 0.014, 0.014), 0.66, 0.0, BELT, 1.0, 0.5, 0.0, 0.4, 0.4, 0.0),
    "poulie": ((0.040, 0.040, 0.043), 0.40, 0.60, UNI, 1.0, 0.1, 0.8, 0.4, 0.6, 1.0),
    "isolant": ((0.040, 0.039, 0.038), 0.95, 0.0, QUILT, 1.0, 1.0, 0.0, 1.0, 0.3, 0.0),
    "isolant_alu": ((0.50, 0.50, 0.49), 0.42, 0.85, QUILT, 1.0, 1.0, 0.0, 0.7, 0.3, 0.0),
    "mastic": ((0.30, 0.04, 0.035), 0.60, 0.0, PAINT, 1.0, 0.6, 0.0, 0.9, 0.3, 0.0),
    "cuivre": ((0.42, 0.17, 0.075), 0.38, 0.95, UNI, 1.0, 0.1, 0.0, 0.5, 0.4, 0.0),
    "laiton": ((0.50, 0.36, 0.13), 0.32, 0.95, UNI, 1.0, 0.1, 0.0, 0.5, 0.4, 0.0),
    "ombre": ((0.004, 0.004, 0.004), 0.95, 0.0, UNI, 1.0, 0.0, 0.0, 0.3, 0.2, 0.0),
    "chrome": ((0.72, 0.72, 0.74), 0.10, 1.0, UNI, 1.0, 0.0, 0.5, 0.5, 0.3, 0.0),
    # habitacle ; rouille = 1 : garniture de siège (teinte de la voiture, déchirures) ; arêtes = 1 : lustré par les mains
    "planche": ((0.028, 0.028, 0.030), 0.60, 0.0, LEATHER, 0.60, 1.0, 0.0, 1.0, 0.0, 0.0),
    "planche_bas": ((0.045, 0.045, 0.048), 0.64, 0.0, LEATHER, 0.60, 1.0, 0.0, 0.9, 0.0, 0.0),
    "garni": ((0.045, 0.045, 0.048), 0.58, 0.0, LEATHER, 0.95, 1.0, 0.0, 0.8, 0.0, 0.0),
    "plastique_int": ((0.019, 0.019, 0.020), 0.50, 0.0, LEATHER, 0.34, 0.6, 0.0, 1.0, 0.0, 0.1),
    "cuir_volant": ((0.017, 0.017, 0.0175), 0.52, 0.0, LEATHER, 0.80, 0.9, 0.0, 0.4, 0.0, 1.0),
    "siege": ((0.06, 0.06, 0.065), 0.90, 0.0, FABRIC, 1.0, 1.0, 1.0, 0.7, 0.0, 0.0),
    "tissu": ((0.08, 0.08, 0.085), 0.92, 0.0, FABRIC, 2.0, 1.0, 1.0, 0.7, 0.0, 0.0),
    "moquette": ((0.042, 0.041, 0.041), 0.98, 0.0, CARPET, 1.0, 1.0, 0.0, 1.2, 0.0, 0.0),
    "tapis": ((0.015, 0.015, 0.0155), 0.74, 0.0, RUBBER, 1.0, 0.6, 0.0, 1.3, 0.0, 0.0),
    "ciel": ((0.30, 0.295, 0.28), 0.95, 0.0, CARPET, 0.45, 0.35, 0.0, 0.3, 0.0, 0.0),
    "cadran": ((0.5, 0.5, 0.5), 0.36, 0.0, GLOW, 1.0, 0.0, 0.0, 0.5, 0.0, 0.0),
    "bois": ((0.15, 0.055, 0.020), 0.24, 0.0, WOOD, 1.0, 0.2, 0.0, 0.5, 0.0, 0.0),
    "etiquette_int": ((0.5, 0.5, 0.5), 0.55, 0.0, GLOW, 1.0, 0.0, 0.0, 0.8, 0.0, 0.0),
    "sangle": ((0.020, 0.020, 0.022), 0.62, 0.0, FABRIC, 1.0, 0.6, 0.0, 0.6, 0.0, 0.0),
}
NAMES = list(PALETTE)
# planche d'étiquettes : nom -> (colonne, ligne, largeur, hauteur) en cases d'un seizième (outils/etiquettes.py)
CELLS = json.load(open(os.path.join(os.path.dirname(__file__), "etiquettes.json"))) if os.path.exists(
    os.path.join(os.path.dirname(__file__), "etiquettes.json")) else {}


def smooth(points, n=7):
    """Arrondit une ligne brisée (durites, câbles)."""
    p = [Vector(q) for q in points]
    if len(p) < 3:
        return p
    out = []
    for i in range(len(p) - 1):
        a, b, c, d = p[max(i - 1, 0)], p[i], p[i + 1], p[min(i + 2, len(p) - 1)]
        for q in range(n):
            t = q / n
            out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(p[-1])
    return out


class Mec(Part):
    """Pièce dont chaque sommet connaît sa matière, son mouvement et son dépliage."""

    def __init__(self, name, origin=(0, 0, 0), rotation=(0, 0, 0)):
        super().__init__(name, origin, rotation)
        self.pal, self.uvs, self.move, self.edge = [], [], [], []
        self.shake = 0.0          # 1 : suit le bloc moteur, 0 : tenu par la caisse
        self.turn = None          # (code, a, b) : tourne autour du point (a, b)
        self.heat = 0.5           # température des pièces d'échappement (0 à 1)
        self.alias = {}           # noms de matière de l'habitacle simple -> palette

    # --- sommets --------------------------------------------------------------------
    def add(self, verts, faces, mat, weld=False, uv=None, shake=None, edge=None):
        first = len(self.verts)
        mat = self.alias.get(mat, mat)
        super().add(verts, faces, mat if mat in APART else "meca", weld=False)
        k = len(self.verts) - first
        number = 0 if mat in APART else NAMES.index(mat)
        code = 0.0
        if uv is None:
            uv = [(self.heat, 0.0)] * k
        if self.turn is not None:
            code = self.turn[0]
            uv = [(self.turn[1], self.turn[2])] * k
        shake = [self.shake] * k if shake is None else shake
        self.pal.extend([number] * k)
        self.uvs.extend(uv)
        self.move.extend(zip(shake, [code] * k))
        self.edge.extend([0.0] * k if edge is None else edge)

    def build(self, sharp_angle=40):
        ob = super().build(sharp_angle=sharp_angle)
        if ob is None:
            return None
        mesh = ob.data
        loops = np.empty(len(mesh.loops), np.int32)
        mesh.loops.foreach_get("vertex_index", loops)
        uv = np.array(self.uvs, np.float32)
        uv[:, 1] = 1.0 - uv[:, 1]
        two = np.stack([(np.array(self.pal, np.float32) + 0.5) / 64.0, 1.0 - np.array([m[0] for m in self.move], np.float32)], -1)
        for name, table in (("UVMap", uv), ("Deux", two)):
            mesh.uv_layers.new(name=name).data.foreach_set("uv", table[loops].ravel())
        n = len(mesh.vertices)
        col = np.ones((n, 4), np.float32)
        col[:, 0] = np.array(self.edge, np.float32)
        col[:, 2] = np.array([m[1] for m in self.move], np.float32)
        mesh.color_attributes["Col"].data.foreach_set("color", col.ravel())
        return ob

    # --- formes ---------------------------------------------------------------------
    def grid(self, points, mat, flip=False, uv=None, shake=None):
        """Nappe : points[i][j] -> (x, y, z)."""
        n, m = len(points), len(points[0])
        faces = []
        for i in range(n - 1):
            for j in range(m - 1):
                f = [i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1]
                faces.append(f[::-1] if flip else f)
        self.add([tuple(p) for row in points for p in row], faces, mat, uv=uv, shake=shake)

    def lathe(self, center, profile, mat, axis="z", seg=28, rot=None, caps=True):
        """Pièce tournée : profile = [(rayon, hauteur)] du bas vers le haut ; une arête vive double le point."""
        base = {"z": Matrix.Identity(3), "x": RY(math.pi / 2), "y": RX(-math.pi / 2)}[axis]
        if rot is not None:
            base = rot @ base
        c = Vector(center)
        verts, faces = [], []
        m = len(profile)
        for r, h in profile:
            for s in range(seg):
                a = 2 * math.pi * s / seg
                verts.append(tuple(base @ Vector((r * math.cos(a), r * math.sin(a), h)) + c))
        for i in range(m - 1):
            if abs(profile[i][0] - profile[i + 1][0]) + abs(profile[i][1] - profile[i + 1][1]) < 1e-6:
                continue
            for s in range(seg):
                t = (s + 1) % seg
                faces.append([i * seg + s, i * seg + t, (i + 1) * seg + t, (i + 1) * seg + s])
        if caps:
            if profile[0][0] > 1e-4:
                faces.append([seg - 1 - s for s in range(seg)])
            if profile[-1][0] > 1e-4:
                faces.append([(m - 1) * seg + s for s in range(seg)])
        self.add(verts, faces, mat)

    def slab(self, outline, h0, h1, mat, place, bevel=0.0, seg=2):
        """Plaque découpée : contour 2D (a, b) étiré de h0 à h1 ; place(a, b, h) -> point du monde."""
        bm = bmesh.new()
        vs = [bm.verts.new((a, b, h0)) for a, b in outline]
        face = bm.faces.new(vs)
        bm.normal_update()
        if face.normal.z > 0:
            face.normal_flip()
        out = bmesh.ops.extrude_face_region(bm, geom=[face])
        top = [g for g in out["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=top, vec=(0, 0, h1 - h0))
        bm.normal_update()
        if bevel > 0:
            z = max(h0, h1)
            ring = [e for e in bm.edges if all(abs(v.co.z - z) < 1e-6 for v in e.verts)]
            bmesh.ops.bevel(bm, geom=ring, offset=bevel, segments=seg, profile=0.5, affect="EDGES")
        bm.verts.ensure_lookup_table()
        index = {v: i for i, v in enumerate(bm.verts)}
        verts = [tuple(place(*v.co)) for v in bm.verts]
        faces = [[index[v] for v in f.verts] for f in bm.faces]
        # le repère d'arrivée peut inverser le sens des faces
        o = Vector(place(0, 0, 0))
        side = (Vector(place(1, 0, 0)) - o).cross(Vector(place(0, 1, 0)) - o).dot(Vector(place(0, 0, 1)) - o)
        if side < 0:
            faces = [f[::-1] for f in faces]
        bm.free()
        self.add(verts, faces, mat)

    def sweep(self, points, radii, mat, sides=14, flat=1.0, up=None, caps=True, shake=None, n=7, closed=False):
        """Conduit de section variable le long d'une ligne ; flat aplatit la section."""
        pts = smooth(points, n)
        count = len(pts)
        lengths = [0.0]
        for a, b in zip(pts, pts[1:]):
            lengths.append(lengths[-1] + (b - a).length)
        total = max(lengths[-1], 1e-6)
        keys = np.linspace(0, 1, len(radii)) if not np.isscalar(radii) else None
        verts, uv, moves = [], [], []
        ref = Vector(up) if up is not None else None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, count - 1)] - pts[max(i - 1, 0)]).normalized()
            u = d.orthogonal().normalized() if ref is None else (ref - d * ref.dot(d))
            u = d.orthogonal().normalized() if u.length < 1e-5 else u.normalized()
            ref = u
            v = d.cross(u)
            r = radii if keys is None else float(np.interp(lengths[i] / total, keys, radii))
            for k in range(sides):
                a = 2 * math.pi * k / sides
                verts.append(tuple(p + (u * math.cos(a) * flat + v * math.sin(a)) * r))
                uv.append((lengths[i], k / sides))
                if shake is not None:
                    t = lengths[i] / total
                    moves.append(shake[0] + (shake[1] - shake[0]) * t * t * (3 - 2 * t))
        faces = []
        for i in range(count - 1):
            for k in range(sides):
                m = (k + 1) % sides
                faces.append([i * sides + k, i * sides + m, (i + 1) * sides + m, (i + 1) * sides + k])
        if caps:
            faces.append([sides - 1 - k for k in range(sides)])
            faces.append([(count - 1) * sides + k for k in range(sides)])
        self.add(verts, faces, mat, uv=uv if mat not in ("echappement", "inox", "ecran") else None, shake=moves if shake is not None else None)
        return pts

    def tube(self, points, radius, mat, sides=8, closed=False):
        self.sweep(points, radius, mat, sides=sides, n=1)

    # --- petite quincaillerie -----------------------------------------------------------
    def bolt(self, at, axis, radius=0.0062, height=0.005, mat="zinc_jaune", washer=True):
        """Tête de vis à six pans, avec sa rondelle ; axis = direction de la tête."""
        rot = Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized()).to_matrix()
        if washer:
            self.lathe(at, [(radius * 1.75, 0.0), (radius * 1.75, 0.0012), (radius * 1.60, 0.0016)], mat, seg=14, rot=rot)
        self.lathe(at, [(radius * 1.12, 0.001), (radius * 1.12, height * 0.8), (radius * 0.95, height)], mat, seg=6, rot=rot)

    def clamp(self, at, way, radius, mat="zinc", screw=(0, 0, 1)):
        """Collier à vis autour d'une durite."""
        d = Vector(way).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix()
        r = radius + 0.0012
        self.lathe(at, [(r - 0.001, -0.0045), (r + 0.0008, -0.0045), (r + 0.0008, 0.0045), (r - 0.001, 0.0045)], mat, seg=22, rot=rot, caps=False)
        s = Vector(screw) - d * Vector(screw).dot(d)
        s = d.orthogonal().normalized() if s.length < 1e-4 else s.normalized()
        t = d.cross(s)
        m = Matrix((t, d, s)).transposed()
        p = Vector(at) + s * (r + 0.003)
        self.box(p, (0.013, 0.010, 0.006), mat, bevel=0.0015, rot=m, segments=1)
        self.cylinder(p + t * 0.009, 0.0032, 0.007, mat, axis="x", segments=6, rot=m)

    def hose(self, points, radius, mat="durite", clamps=(True, True), shake=None, sides=16, bulge=1.07, n=9, metal="zinc"):
        """Durite : gonflée aux deux bouts, serrée par des colliers."""
        r = [radius * bulge, radius * bulge, radius, radius, radius, radius, radius, radius, radius * bulge, radius * bulge]
        pts = self.sweep(points, r, mat, sides=sides, shake=shake, n=n)
        keep = self.shake
        for on, i, j, value in ((clamps[0], 1, 0, 0), (clamps[1], -2, -1, 1)):
            if on and len(pts) > 3:
                d = pts[1] - pts[0] if i == 1 else pts[-1] - pts[-2]
                at = pts[0] + d.normalized() * 0.012 if i == 1 else pts[-1] - d.normalized() * 0.012
                if shake is not None:
                    self.shake = shake[value]
                self.clamp(at, d, radius * bulge, metal)
        self.shake = keep
        return pts

    def plug(self, at, way, size=(0.018, 0.014, 0.022), mat="plastique_gris", up=(0, 0, 1)):
        """Prise électrique : boîtier, languette et sortie de fils ; way = sens de branchement."""
        d = Vector(way).normalized()
        s = Vector(up) - d * Vector(up).dot(d)
        s = d.orthogonal().normalized() if s.length < 1e-4 else s.normalized()
        t = s.cross(d)
        m = Matrix((t, s, d)).transposed()
        p = Vector(at)
        self.box(p, (size[0], size[1], size[2]), mat, bevel=0.0018, rot=m, segments=1)
        self.box(p + s * (size[1] * 0.5 + 0.0015), (size[0] * 0.45, 0.003, size[2] * 0.7), mat, bevel=0.0008, rot=m, segments=1)
        self.box(p + d * size[2] * 0.55, (size[0] * 0.8, size[1] * 0.75, size[2] * 0.3), "durite", bevel=0.001, rot=m, segments=1)

    def loom(self, points, radius=0.0075, mat="gaine", shake=None, clips=0, sides=9, n=7):
        """Faisceau électrique sous gaine annelée, tenu par des colliers en plastique."""
        pts = self.sweep(points, radius, mat, sides=sides, shake=shake, n=n)
        for i in range(clips):
            k = int((i + 0.5) / clips * (len(pts) - 1))
            d = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
            rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix()
            self.lathe(pts[k], [(radius + 0.0005, -0.003), (radius + 0.0016, -0.003), (radius + 0.0016, 0.003), (radius + 0.0005, 0.003)], "plastique_lisse", seg=12, rot=rot, caps=False)
        return pts

    def label(self, center, normal, up, width, cell, mat="etiquette", height=None):
        """Étiquette imprimée, prise dans la planche."""
        n = Vector(normal).normalized()
        s = Vector(up) - n * Vector(up).dot(n)
        s = s.normalized()
        t = s.cross(n)
        x, y, w, h = CELLS[cell]
        height = height or width * h / w
        c = Vector(center) + n * 0.0008
        corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
        e = 0.0015
        self.add([tuple(c + t * a * width / 2 + s * b * height / 2) for a, b in corners], [[0, 1, 2, 3]], mat,
                 uv=[(x + e if a < 0 else x + w - e, y + h - e if b < 0 else y + e) for a, b in corners])

    def text(self, body, at, size, right, up, mat="lettres", depth=0.0022, font=None, space=1.0):
        """Lettres en relief ; right et up donnent le plan d'écriture."""
        curve = bpy.data.curves.new("txt", "FONT")
        curve.body = body
        curve.size = size
        curve.align_x, curve.align_y = "CENTER", "CENTER"
        curve.extrude = depth
        curve.resolution_u = 3
        curve.space_character = space
        curve.font = letters(font or "large")
        ob = bpy.data.objects.new("txt", curve)
        bpy.context.collection.objects.link(ob)
        bpy.context.view_layer.update()
        mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        r, u = Vector(right).normalized(), Vector(up).normalized()
        m = Matrix((r, u, r.cross(u))).transposed()
        self.add([tuple(m @ v.co + Vector(at)) for v in mesh.vertices], [list(p.vertices) for p in mesh.polygons], mat)
        bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.meshes.remove(mesh)
        bpy.data.curves.remove(curve)


_fonts = {}


def letters(name):
    try:
        alive = _fonts[name].name in bpy.data.fonts
    except (KeyError, ReferenceError):       # scène vidée entre deux voitures
        alive = False
    if not alive:
        path = os.path.join(os.path.dirname(__file__), "..", "projet", "assets", "polices", name + ".ttf")
        _fonts[name] = bpy.data.fonts.load(path)
    return _fonts[name]


def rounded(w, h, r, n=5, cx=0.0, cy=0.0):
    """Contour d'un rectangle aux coins arrondis."""
    r = min(r, w / 2 - 1e-4, h / 2 - 1e-4)
    out = []
    for qx, qy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(n):
            a = math.radians(a0 + 90 * i / (n - 1))
            out.append((cx + qx * (w / 2 - r) + r * math.cos(a), cy + qy * (h / 2 - r) + r * math.sin(a)))
    return out


def hull(circles, n=40):
    """Contour qui enveloppe des disques (a, b, rayon) : carters de distribution, supports."""
    pts = []
    for a, b, r in circles:
        for i in range(n):
            t = 2 * math.pi * i / n
            pts.append((a + r * math.cos(t), b + r * math.sin(t)))
    pts = sorted(set((round(x, 5), round(y, 5)) for x, y in pts))
    cross = lambda o, p, q: (p[0] - o[0]) * (q[1] - o[1]) - (p[1] - o[1]) * (q[0] - o[0])
    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    ring = lower[:-1] + upper[:-1]
    out = []
    for p in ring:                       # points trop serrés : inutiles
        if not out or math.dist(out[-1], p) > 0.004:
            out.append(p)
    return out


def bake(objects, samples=16, distance=0.30):
    """Ombres de contact (Cycles), rangées dans le vert des sommets."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = samples
    if scene.world is None:
        scene.world = bpy.data.worlds.new("w")
    scene.world.light_settings.distance = distance
    keep = {}
    for o in bpy.data.objects:
        o.select_set(False)
    for o in objects:
        data = o.data
        table = np.empty(len(data.vertices) * 4, np.float32)
        data.color_attributes["Col"].data.foreach_get("color", table)
        keep[o.name] = table
        data.color_attributes.active_color = data.color_attributes.new("ao", "FLOAT_COLOR", "POINT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    for o in objects:
        data = o.data
        ao = np.empty(len(data.vertices) * 4, np.float32)
        data.color_attributes["ao"].data.foreach_get("color", ao)
        table = keep[o.name]
        table[1::4] = np.clip(ao[0::4], 0.0, 1.0)
        data.color_attributes["Col"].data.foreach_set("color", table)
        data.color_attributes.remove(data.color_attributes["ao"])
        data.color_attributes.active_color = data.color_attributes["Col"]


def export(objects, path):
    for o in bpy.data.objects:
        o.select_set(o in objects)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True, use_selection=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def write_palette(path):
    """Palette lue par le jeu : couleur et rugosité, forme, usure."""
    data = {"noms": NAMES, "couleur": [], "forme": [], "usure": []}
    for name in NAMES:
        c, rough, metal, kind, size, bump, rust, dust, oil, edge = PALETTE[name]
        data["couleur"].append([*c, rough])
        data["forme"].append([metal, kind, size, bump])
        data["usure"].append([rust, dust, oil, edge])
    json.dump(data, open(path, "w"), separators=(",", ":"))


class Gabarit:
    """Mesures d'une voiture (cotes et peau), sans découper sa carrosserie."""

    def __init__(self, name):
        import modeles
        from carrosserie import Body
        self.name = name
        self.c = modeles.fit(name)
        self.k = self.c["cuts"]
        self.b = Body(self.c)
        self.hatch = self.k["lid_top"] is not None
        self.sedan = bool(self.k.get("door2_rear"))
        self.info = {}

    def belt(self, y):
        return float(self.b.belt(y))

    def half(self, y, z=0.60):
        return self.b.skin_x(y, z)
