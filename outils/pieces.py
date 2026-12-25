"""Briques de base pour fabriquer les pièces en 3D : matières, formes simples, soudures."""
import math

import bpy  # doit être importé avant bmesh
import bmesh
from mathutils import Matrix, Vector

# ---------------------------------------------------------------------------
# Matériaux (noms repris par Godot, qui les remplace par ses propres shaders)
# ---------------------------------------------------------------------------
MATS = {
    "paint": ((0.55, 0.06, 0.05, 1), 0.3, 0.35),
    "glass": ((0.05, 0.08, 0.10, 0.35), 0.05, 0.0),
    "black_plastic": ((0.015, 0.015, 0.016, 1), 0.6, 0.0),
    "trim": ((0.006, 0.006, 0.007, 1), 0.45, 0.0),
    "liner": ((0.003, 0.003, 0.003, 1), 0.95, 0.0),
    "chrome": ((0.75, 0.75, 0.78, 1), 0.12, 1.0),
    "headlight": ((0.85, 0.88, 0.9, 1), 0.05, 0.6),
    "taillight": ((0.45, 0.01, 0.01, 1), 0.12, 0.0),
    "indicator": ((0.85, 0.36, 0.02, 1), 0.15, 0.0),
    "lamp_white": ((0.7, 0.72, 0.75, 1), 0.12, 0.3),
    "accent": ((0.42, 0.015, 0.02, 1), 0.45, 0.0),
    "lens": ((0.9, 0.93, 0.95, 0.18), 0.03, 0.0),
    "reflector": ((0.82, 0.84, 0.86, 1), 0.10, 1.0),
    "bulb": ((1.0, 0.97, 0.88, 1), 0.3, 0.0),
    "frit": ((0.004, 0.004, 0.005, 1), 0.10, 0.0),
    "mirror": ((0.80, 0.84, 0.88, 1), 0.02, 1.0),
    "tire_letters": ((0.030, 0.030, 0.030, 1), 0.7, 0.0),
    "seat_fabric": ((0.13, 0.12, 0.12, 1), 1.0, 0.0),
    "rubber": ((0.010, 0.010, 0.010, 1), 0.75, 0.0),
    "aluminium": ((0.55, 0.55, 0.56, 1), 0.38, 1.0),
    "cast_iron": ((0.13, 0.115, 0.105, 1), 0.7, 0.7),
    "white_tank": ((0.62, 0.62, 0.56, 1), 0.4, 0.0),
    "tag_yellow": ((0.75, 0.52, 0.03, 1), 0.5, 0.0),
    "headliner": ((0.42, 0.41, 0.39, 1), 0.95, 0.0),
    "carpet": ((0.03, 0.03, 0.034, 1), 1.0, 0.0),
    "door_card": ((0.05, 0.05, 0.055, 1), 0.85, 0.0),
    "plate": ((0.82, 0.82, 0.80, 1), 0.35, 0.0),
    "plate_band": ((0.01, 0.045, 0.30, 1), 0.35, 0.0),
    "tire": ((0.012, 0.012, 0.012, 1), 0.8, 0.0),
    "rim": ((0.6, 0.61, 0.64, 1), 0.28, 0.95),
    "rim_dark": ((0.05, 0.05, 0.056, 1), 0.45, 0.7),
    "brake_disc": ((0.33, 0.31, 0.30, 1), 0.4, 1.0),
    "caliper": ((0.55, 0.02, 0.02, 1), 0.35, 0.2),
    "interior": ((0.035, 0.035, 0.04, 1), 0.85, 0.0),
    "dash": ((0.022, 0.022, 0.025, 1), 0.7, 0.0),
    "dial": ((0.004, 0.004, 0.005, 1), 0.25, 0.0),
    "screen": ((0.02, 0.10, 0.07, 1), 0.1, 0.2),
    "needle": ((0.95, 0.14, 0.03, 1), 0.4, 0.0),
    "seat": ((0.10, 0.09, 0.09, 1), 0.95, 0.0),
    "engine_metal": ((0.28, 0.27, 0.26, 1), 0.45, 0.9),
    "engine_cover": ((0.12, 0.12, 0.13, 1), 0.35, 0.5),
    "battery_case": ((0.02, 0.02, 0.02, 1), 0.5, 0.0),
    "radiator_metal": ((0.06, 0.06, 0.06, 1), 0.5, 0.8),
    "turbo_metal": ((0.4, 0.38, 0.35, 1), 0.35, 1.0),
    "cable_red": ((0.6, 0.02, 0.02, 1), 0.5, 0.0),
    "bay": ((0.02, 0.02, 0.022, 1), 0.8, 0.2),
    "bay_paint": ((0.30, 0.04, 0.035, 1), 0.45, 0.1),
    "lamp_shell": ((0.50, 0.48, 0.42, 1), 0.55, 0.0),
}


def material(name):
    m = bpy.data.materials.get(name)
    if m:
        return m
    color, rough, metal = MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if color[3] < 1.0:
        bsdf.inputs["Alpha"].default_value = color[3]
        m.surface_render_method = "BLENDED"
    return m


def newell(points):
    n = Vector((0, 0, 0))
    for i, a in enumerate(points):
        b = points[(i + 1) % len(points)]
        n.x += (a[1] - b[1]) * (a[2] + b[2])
        n.y += (a[2] - b[2]) * (a[0] + b[0])
        n.z += (a[0] - b[0]) * (a[1] + b[1])
    return n * 0.5


class Part:
    """Accumule de la géométrie pour un seul objet (une pièce)."""

    def __init__(self, name, origin=(0, 0, 0), rotation=(0, 0, 0)):
        self.name = name
        self.origin = origin
        self.rotation = rotation
        self.verts = []
        self.faces = []
        self.mats = []
        self.index = {}
        self.seen = set()
        self.normals = {}
        self.wear = {}       # usure par sommet : proximité du bord de tôle ou de vitre
        self.tag = {}        # numéro de vitre (sur 8), pour la casser séparément

    def surface(self, verts, normals, faces, mat):
        """Ajoute une surface dont les normales sont connues exactement."""
        n = len(self.verts)
        for i, (v, m) in enumerate(zip(verts, normals)):
            self.verts.append(tuple(float(c) for c in v))
            self.normals[n + i] = tuple(float(c) for c in m)
        for f in faces:
            self.faces.append([n + int(i) for i in f])
            self.mats.append(mat)

    def add(self, verts, faces, mat, weld=False):
        if not weld:
            n = len(self.verts)
            self.verts.extend(tuple(v) for v in verts)
            for f in faces:
                self.faces.append([n + i for i in f])
                self.mats.append(mat)
            return
        # surfaces continues : les sommets communs sont partagés pour un lissage propre
        ids = []
        for v in verts:
            key = (round(v[0], 4), round(v[1], 4), round(v[2], 4))
            i = self.index.get(key)
            if i is None:
                i = len(self.verts)
                self.verts.append(tuple(v))
                self.index[key] = i
            ids.append(i)
        for f in faces:
            loop = []
            for i in f:
                if ids[i] not in loop:
                    loop.append(ids[i])
            if len(loop) < 3 or newell([self.verts[i] for i in loop]).length < 2e-7:
                continue
            key = frozenset(loop)
            if key in self.seen:
                continue
            self.seen.add(key)
            self.faces.append(loop)
            self.mats.append(mat)

    def quad(self, points, mat, toward=None, away=None, weld=False):
        """Ajoute un polygone en orientant sa face vers « toward » ou à l'opposé de « away »."""
        pts = [Vector(p) for p in points]
        n = newell(pts)
        c = sum(pts, Vector((0, 0, 0))) / len(pts)
        flip = False
        if toward is not None:
            flip = n.dot(Vector(toward) - c) < 0
        elif away is not None:
            flip = n.dot(Vector(away) - c) > 0
        if flip:
            pts.reverse()
        self.add([tuple(p) for p in pts], [list(range(len(pts)))], mat, weld)

    def box(self, center, size, mat, bevel=0.0, rot=None, segments=2):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments,
                            profile=0.5, affect="EDGES")
        if rot is not None:
            bmesh.ops.rotate(bm, verts=bm.verts, matrix=rot, cent=(0, 0, 0))
        bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
        self.bmesh(bm, mat)

    def bmesh(self, bm, mat):
        bm.verts.ensure_lookup_table()
        verts = [tuple(v.co) for v in bm.verts]
        index = {v: i for i, v in enumerate(bm.verts)}
        faces = [[index[v] for v in f.verts] for f in bm.faces]
        bm.free()
        self.add(verts, faces, mat)

    def cylinder(self, center, radius, depth, mat, axis="z", segments=24, radius2=None, rot=None):
        r2 = radius if radius2 is None else radius2
        verts, faces = [], []
        for h, r in ((-depth / 2, radius), (depth / 2, r2)):
            for s in range(segments):
                a = 2 * math.pi * s / segments
                verts.append((r * math.cos(a), r * math.sin(a), h))
        for s in range(segments):
            t = (s + 1) % segments
            faces.append([s, t, segments + t, segments + s])
        faces.append([segments - 1 - i for i in range(segments)])
        faces.append([segments + i for i in range(segments)])
        base = {"z": Matrix.Identity(3),
                "x": Matrix.Rotation(math.pi / 2, 3, "Y"),
                "y": Matrix.Rotation(-math.pi / 2, 3, "X")}[axis]
        if rot is not None:
            base = rot @ base
        self.add([tuple(base @ Vector(v) + Vector(center)) for v in verts], faces, mat)

    def torus(self, center, major, minor, mat, axis="z", seg=32, sub=10, rot=None):
        verts, faces = [], []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            for j in range(sub):
                b = 2 * math.pi * j / sub
                r = major + minor * math.cos(b)
                verts.append((r * math.cos(a), r * math.sin(a), minor * math.sin(b)))
        for i in range(seg):
            for j in range(sub):
                a0 = i * sub + j
                a1 = ((i + 1) % seg) * sub + j
                a2 = ((i + 1) % seg) * sub + (j + 1) % sub
                a3 = i * sub + (j + 1) % sub
                faces.append([a0, a1, a2, a3])
        base = {"z": Matrix.Identity(3),
                "x": Matrix.Rotation(math.pi / 2, 3, "Y"),
                "y": Matrix.Rotation(-math.pi / 2, 3, "X")}[axis]
        if rot is not None:
            base = rot @ base
        self.add([tuple(base @ Vector(v) + Vector(center)) for v in verts], faces, mat)

    def segment(self, a, b, radius, mat, sides=5):
        a, b = Vector(a), Vector(b)
        d = b - a
        if d.length < 1e-5:
            return
        d.normalize()
        u = d.orthogonal().normalized()
        v = d.cross(u)
        verts = []
        for p in (a - d * radius * 0.6, b + d * radius * 0.6):
            for s in range(sides):
                ang = 2 * math.pi * s / sides
                verts.append(tuple(p + (u * math.cos(ang) + v * math.sin(ang)) * radius))
        faces = [[s, (s + 1) % sides, sides + (s + 1) % sides, sides + s] for s in range(sides)]
        self.add(verts, faces, mat)

    def tube(self, points, radius, mat, sides=5, closed=False):
        """Tuyau continu le long d'une ligne."""
        pts = [Vector(points[0])]
        for p in points[1:]:
            if (Vector(p) - pts[-1]).length > 1e-4:
                pts.append(Vector(p))
        n = len(pts)
        if n < 2:
            return
        if closed and (pts[0] - pts[-1]).length < 1e-3:
            pts.pop()
            n -= 1
        else:
            closed = False
        verts, up = [], None
        for i, p in enumerate(pts):
            a = pts[(i - 1) % n] if (closed or i > 0) else p
            b = pts[(i + 1) % n] if (closed or i < n - 1) else p
            d = (b - a).normalized()
            u = d.orthogonal().normalized() if up is None else (up - d * up.dot(d)).normalized()
            up = u
            v = d.cross(u)
            for k in range(sides):
                ang = 2 * math.pi * k / sides
                verts.append(tuple(p + (u * math.cos(ang) + v * math.sin(ang)) * radius))
        faces = []
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            for k in range(sides):
                m = (k + 1) % sides
                faces.append([i * sides + k, i * sides + m, j * sides + m, j * sides + k])
        if not closed:
            faces.append([sides - 1 - k for k in range(sides)])
            faces.append([(n - 1) * sides + k for k in range(sides)])
        self.add(verts, faces, mat)

    def seal(self, edges, radius, mat, offset):
        """Relie des arêtes isolées en lignes continues puis les habille d'un joint."""
        points, links = {}, {}
        for a, b, n in edges:
            ka, kb = tuple(round(c, 4) for c in a), tuple(round(c, 4) for c in b)
            for k, p in ((ka, a), (kb, b)):
                points.setdefault(k, []).append(p + n * offset)
            links.setdefault(ka, []).append(kb)
            links.setdefault(kb, []).append(ka)
        done = set()
        starts = sorted(links, key=lambda k: len(links[k]) == 2)
        for start in starts:
            for nxt in links[start]:
                if (start, nxt) in done:
                    continue
                path, prev, cur = [start], start, nxt
                while True:
                    done.add((prev, cur))
                    done.add((cur, prev))
                    path.append(cur)
                    if len(links[cur]) != 2 or cur == start:
                        break
                    other = links[cur][0] if links[cur][0] != prev else links[cur][1]
                    if (cur, other) in done:
                        break
                    prev, cur = cur, other
                line = [sum(points[k], Vector((0, 0, 0))) / len(points[k]) for k in path]
                self.tube(line, radius, mat, sides=4, closed=path[0] == path[-1])

    def edges(self, keep):
        """Arêtes (points, normale) où la règle « keep(matières des faces voisines) » est vraie."""
        table = {}
        for face, mat in zip(self.faces, self.mats):
            n = newell([self.verts[i] for i in face])
            for k in range(len(face)):
                key = tuple(sorted((face[k], face[(k + 1) % len(face)])))
                table.setdefault(key, []).append((mat, n))
        out = []
        for (i, j), users in table.items():
            if keep([u[0] for u in users]):
                n = sum((u[1].normalized() for u in users), Vector((0, 0, 0)))
                out.append((Vector(self.verts[i]), Vector(self.verts[j]), n.normalized()))
        return out

    def build(self, smooth=True, sharp_angle=38):
        if not self.faces:
            return None
        mesh = bpy.data.meshes.new(self.name)
        rot = Matrix.Rotation(self.rotation[2], 3, "Z") @ Matrix.Rotation(self.rotation[1], 3, "Y") @ \
            Matrix.Rotation(self.rotation[0], 3, "X")
        o = Vector(self.origin)
        inverse = rot.inverted()
        mesh.from_pydata([tuple(inverse @ (Vector(v) - o)) for v in self.verts], [], self.faces)
        used = []
        for mn in self.mats:
            if mn not in used:
                used.append(mn)
        for mn in used:
            mesh.materials.append(material(mn))
        for poly, mn in zip(mesh.polygons, self.mats):
            poly.material_index = used.index(mn)
            poly.use_smooth = smooth
        mesh.update()
        if smooth:
            mesh.set_sharp_from_angle(angle=math.radians(sharp_angle))
        if self.normals:
            table = [tuple(n.vector) for n in mesh.corner_normals]
            for loop in mesh.loops:
                known = self.normals.get(loop.vertex_index)
                if known is not None:
                    table[loop.index] = tuple(inverse @ Vector(known))
            mesh.normals_split_custom_set(table)
        # couleur de sommet : rouge = bord de tôle, vert = ombre de contact (calculée plus tard), bleu = vitre
        col = mesh.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        flat = []
        for i in range(len(mesh.vertices)):
            flat.extend((self.wear.get(i, 0.0), 1.0, self.tag.get(i, 0.0), 1.0))
        col.data.foreach_set("color", flat)
        ob = bpy.data.objects.new(self.name, mesh)
        ob.location = o
        ob.rotation_euler = self.rotation
        bpy.context.collection.objects.link(ob)
        return ob


def coarse(part, build, ratio):
    """Ajoute à une pièce une surface secondaire allégée (doublures, fonds, revers)."""
    draft = Part("draft")
    build(draft)
    if not draft.faces:
        return
    draft.normals = {}
    ob = draft.build()
    mod = ob.modifiers.new("light", "DECIMATE")
    mod.ratio = ratio
    mod.use_collapse_triangulate = False
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    names = [m.name for m in mesh.materials]
    groups = {}
    for poly in mesh.polygons:
        groups.setdefault(names[poly.material_index], []).append(list(poly.vertices))
    for name, faces in groups.items():
        used = sorted({i for f in faces for i in f})
        local = {g: k for k, g in enumerate(used)}
        part.add([tuple(mesh.vertices[i].co) for i in used], [[local[i] for i in f] for f in faces], name)
    old = ob.data
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(old)
    bpy.data.meshes.remove(mesh)


def add_text(part, text, location, size, mat):
    """Ajoute des lettres en relief (face tournée vers l'arrière)."""
    curve = bpy.data.curves.new("txt", "FONT")
    curve.body = text
    curve.size = size
    curve.space_character = 1.15
    curve.align_x = "CENTER"
    curve.align_y = "CENTER"
    curve.extrude = 0.003
    ob = bpy.data.objects.new("txt", curve)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    rot = Matrix.Rotation(math.pi / 2, 3, "X")
    verts = [tuple(rot @ v.co + Vector(location)) for v in mesh.vertices]
    part.add(verts, [list(p.vertices) for p in mesh.polygons], mat)
    bpy.data.objects.remove(ob, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    bpy.data.curves.remove(curve)


def extrude_x(part, outline, x0, x1, mat):
    """Prisme : contour [(y, z)] étiré de x0 à x1."""
    n = len(outline)
    center = Vector(((x0 + x1) / 2, sum(p[0] for p in outline) / n, sum(p[1] for p in outline) / n))
    for i in range(n):
        (ya, za), (yb, zb) = outline[i], outline[(i + 1) % n]
        part.quad([(x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)], mat, away=center)
    for x in (x0, x1):
        part.quad([(x, y, z) for y, z in outline], mat, away=center)
