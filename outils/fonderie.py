"""Fonderie : pièces moulées puis usinées, toujours fermées (on peut donc les couper en deux dans le jeu).

1. Moule : des formes arrondies fondues les unes dans les autres, posées sur une grille de distances (numpy).
2. Usinage : plans, alésages et perçages francs, par opérations entre solides (manifold3d). Chaque surface garde sa matière.
3. Piece : le tout, plus la petite quincaillerie de detail.py, rangé en sommets prêts pour le jeu.

Repère du jeu, en mètres : x vers la droite, y vers le haut, z vers l'avant du moteur (côté distribution).
"""
import ctypes
import math

import numpy as np
from manifold3d import CrossSection, Manifold, Mesh, OpType
from skimage.measure import marching_cubes

import detail
from detail import Mec, NAMES

STEP = 0.0022                             # finesse des moules (m)
MAT = {}                                  # numéro d'origine d'une surface -> matière


# --- grille de distances ---------------------------------------------------------------------------------------------
def rot(angle):
    """Rotation autour de z, en degrés : 0 = cylindre debout, 90 = couché vers la droite."""
    a = math.radians(angle)
    return math.cos(a), math.sin(a)


def box(c, size, r=0.004):
    """Pavé aux arêtes arrondies."""
    h = [max(s / 2 - r, 1e-5) for s in size]

    def f(x, y, z):
        qx, qy, qz = np.abs(x - c[0]) - h[0], np.abs(y - c[1]) - h[1], np.abs(z - c[2]) - h[2]
        out = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2 + np.maximum(qz, 0) ** 2)
        return out + np.minimum(np.maximum(np.maximum(qx, qy), qz), 0) - r
    lo = [c[i] - size[i] / 2 for i in range(3)]
    hi = [c[i] + size[i] / 2 for i in range(3)]
    return f, lo, hi


def rod(a, b, r0, r1=None, edge=0.003, flat=None):
    """Cylindre ou cône entre deux points, aux bords arrondis ; edge None : bouts en demi-boule."""
    a, b = np.array(a, float), np.array(b, float)
    r1 = r0 if r1 is None else r1
    d = b - a
    length = float(np.linalg.norm(d))
    d = d / max(length, 1e-9)

    def f(x, y, z):
        px, py, pz = x - a[0], y - a[1], z - a[2]
        t = px * d[0] + py * d[1] + pz * d[2]
        s = np.sqrt(np.maximum(px * px + py * py + pz * pz - t * t, 0))
        if edge is None:
            k = np.clip(t / max(length, 1e-9), 0, 1)
            over = np.maximum(np.maximum(-t, t - length), 0)
            return np.sqrt(s * s + over * over) - (r0 + (r1 - r0) * k)
        k = np.clip(t / max(length, 1e-9), 0, 1)
        qa = s - (r0 + (r1 - r0) * k) + edge
        qb = np.abs(t - length / 2) - length / 2 + edge
        return np.sqrt(np.maximum(qa, 0) ** 2 + np.maximum(qb, 0) ** 2) + np.minimum(np.maximum(qa, qb), 0) - edge
    m = max(r0, r1)
    if edge is None:
        lo, hi = np.minimum(a, b) - m, np.maximum(a, b) + m
    else:
        w = m * np.sqrt(np.maximum(1 - d * d, 0))
        lo, hi = np.minimum(a, b) - w - 1e-4, np.maximum(a, b) + w + 1e-4
    return f, list(lo), list(hi)


def polygon2(points):
    """Distance signée à un contour fermé (plan x, y)."""
    p = np.array(points, np.float32)

    def f(x, y):
        best = None
        inside = None
        for i in range(len(p)):
            a, b = p[i], p[(i + 1) % len(p)]
            e = b - a
            wx, wy = x - a[0], y - a[1]
            t = np.clip((wx * e[0] + wy * e[1]) / max(float(e @ e), 1e-12), 0, 1)
            dx, dy = wx - e[0] * t, wy - e[1] * t
            q = dx * dx + dy * dy
            best = q if best is None else np.minimum(best, q)
            c = ((a[1] <= y) & (b[1] > y) & (e[0] * wy - e[1] * wx > 0)) | ((a[1] > y) & (b[1] <= y) & (e[0] * wy - e[1] * wx < 0))
            inside = c if inside is None else inside ^ c
        return np.where(inside, -1.0, 1.0) * np.sqrt(best)
    return f


def prism(points, z0, z1, r=0.004, grow=0.0, axis="z"):
    """Contour (a, b) étiré le long d'un axe. axis z : (x, y) ; x : (z, y) ; y : (x, z)."""
    g = polygon2(points)
    p = np.array(points, float)
    mid, half = (z0 + z1) / 2, abs(z1 - z0) / 2 - r

    def f(x, y, z):
        a, b, h = {"z": (x, y, z), "x": (z, y, x), "y": (x, z, y)}[axis]
        qa, qb = g(a, b) - grow + r, np.abs(h - mid) - half
        return np.sqrt(np.maximum(qa, 0) ** 2 + np.maximum(qb, 0) ** 2) + np.minimum(np.maximum(qa, qb), 0) - r
    a0, b0 = p.min(0) - max(grow, 0)
    a1, b1 = p.max(0) + max(grow, 0)
    lo = {"z": (a0, b0, min(z0, z1)), "x": (min(z0, z1), b0, a0), "y": (a0, min(z0, z1), b0)}[axis]
    hi = {"z": (a1, b1, max(z0, z1)), "x": (max(z0, z1), b1, a1), "y": (a1, max(z0, z1), b1)}[axis]
    return f, list(lo), list(hi)


def bend(points, radii, n=4):
    """Adoucit une ligne brisée et ses rayons, pour path() : un conduit coulé n'a pas d'angles."""
    p = [np.array(q, float) for q in points]
    r = [float(v) for v in (radii if hasattr(radii, "__len__") else [radii] * len(p))]
    k = [np.append(q, v) for q, v in zip(p, r)]
    out = []
    for i in range(len(k) - 1):
        a, b, c, d = k[max(i - 1, 0)], k[i], k[i + 1], k[min(i + 2, len(k) - 1)]
        for t in np.arange(n) / n:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    out.append(k[-1])
    return [q[:-1] for q in out], [q[-1] for q in out]


def path(points, radii, squash=1.0):
    """Conduit : suite de cônes à bouts ronds le long d'une ligne ; squash aplatit la section selon z."""
    p = [np.array(q, float) for q in points]
    r = [float(v) for v in (radii if hasattr(radii, "__len__") else [radii] * len(p))]
    if squash != 1.0:
        p = [q * np.array([1, 1, 1 / squash]) for q in p]

    def f(x, y, z):
        z = z / squash if squash != 1.0 else z
        best = None
        for i in range(len(p) - 1):
            a, d = p[i], p[i + 1] - p[i]
            n = max(float(d @ d), 1e-12)
            px, py, pz = x - a[0], y - a[1], z - a[2]
            t = np.clip((px * d[0] + py * d[1] + pz * d[2]) / n, 0, 1)
            q = np.sqrt((px - d[0] * t) ** 2 + (py - d[1] * t) ** 2 + (pz - d[2] * t) ** 2) - (r[i] + (r[i + 1] - r[i]) * t)
            best = q if best is None else np.minimum(best, q)
        return best * min(1.0, squash)
    m = max(r)
    q = np.array(p) * np.array([1, 1, squash])
    k = np.array([m, m, m * max(squash, 1.0)])
    return f, list(q.min(0) - k), list(q.max(0) + k)


def arc(cx, cy, r, a0, a1, n=12):
    """Points d'un arc, angles en degrés comptés depuis le haut vers la droite."""
    return [(cx + r * math.sin(math.radians(a0 + (a1 - a0) * i / (n - 1))), cy + r * math.cos(math.radians(a0 + (a1 - a0) * i / (n - 1)))) for i in range(n)]


def both(a, b):
    """Partie commune de deux formes."""
    return (lambda x, y, z: np.maximum(a[0](x, y, z), b[0](x, y, z)),
            [max(p, q) for p, q in zip(a[1], b[1])], [min(p, q) for p, q in zip(a[2], b[2])])


def minus(a, b):
    return (lambda x, y, z: np.maximum(a[0](x, y, z), -b[0](x, y, z)), a[1], a[2])


def any_of(shapes):
    def f(x, y, z):
        best = None
        for s in shapes:
            g = s[0](x, y, z)
            best = g if best is None else np.minimum(best, g)
        return best
    return f, [min(s[1][i] for s in shapes) for i in range(3)], [max(s[2][i] for s in shapes) for i in range(3)]


def grown(shape, r):
    return (lambda x, y, z: shape[0](x, y, z) - r, [v - r for v in shape[1]], [v + r for v in shape[2]])


class Moule:
    """Grille de distances : on y ajoute (add) ou creuse (cut) des formes, avec un congé de rayon k."""

    def __init__(self, lo, hi, step=0.003, turn=0.0):
        self.step = step
        lo, hi = np.array(lo, float) - 3 * step, np.array(hi, float) + 3 * step
        self.lo = lo
        # décalage irrégulier : aucune face plane ne tombe pile sur un nœud
        self.lo = self.lo + step * np.array([0.137, 0.271, 0.193])
        n = np.ceil((hi - lo) / step).astype(int) + 1
        self.axes = [(self.lo[i] + np.arange(n[i]) * step).astype(np.float32) for i in range(3)]
        self.d = np.full(n, 0.05, np.float32)
        self.frame = (1.0, 0.0)
        self.move = (0.0, 0.0, 0.0)

    def bank(self, angle=0.0, move=(0.0, 0.0, 0.0)):
        """Repère d'une rangée : les formes suivantes sont données en (u, v, z), v le long des cylindres."""
        self.frame = rot(angle)
        self.move = move
        return self

    def _window(self, lo, hi, margin):
        c, s = self.frame
        corners = np.array([[a, b, q] for a in (lo[0], hi[0]) for b in (lo[1], hi[1]) for q in (lo[2], hi[2])])
        x = c * corners[:, 0] + s * corners[:, 1] + self.move[0]
        y = -s * corners[:, 0] + c * corners[:, 1] + self.move[1]
        w = np.stack([x, y, corners[:, 2] + self.move[2]], 1)
        a, b = w.min(0) - margin, w.max(0) + margin
        out = []
        for i in range(3):
            i0 = max(int(np.floor((a[i] - self.lo[i]) / self.step)), 0)
            i1 = min(int(np.ceil((b[i] - self.lo[i]) / self.step)) + 1, len(self.axes[i]))
            if i1 <= i0:
                return None
            out.append(slice(i0, i1))
        return tuple(out)

    def _eval(self, shape, margin):
        f, lo, hi = shape
        w = self._window(lo, hi, margin)
        if w is None:
            return None, None
        c, s = self.frame
        x = self.axes[0][w[0]][:, None, None] - self.move[0]
        y = self.axes[1][w[1]][None, :, None] - self.move[1]
        z = self.axes[2][w[2]][None, None, :] - self.move[2]
        if s != 0.0 or c != 1.0:
            x, y = c * x - s * y, s * x + c * y
        return w, np.broadcast_to(f(x, y, z), self.d[w].shape).astype(np.float32)

    def add(self, shape, k=0.004):
        w, g = self._eval(shape, 0.012 + k)
        if w is None:
            return self
        d = self.d[w]
        if k > 0:
            h = np.maximum(k - np.abs(d - g), 0) / k
            self.d[w] = np.minimum(d, g) - h * h * k * 0.25
        else:
            self.d[w] = np.minimum(d, g)
        return self

    def cut(self, shape, k=0.003):
        w, g = self._eval(shape, 0.012 + k)
        if w is None:
            return self
        g = -g
        d = self.d[w]
        if k > 0:
            h = np.maximum(k - np.abs(d - g), 0) / k
            self.d[w] = np.maximum(d, g) + h * h * k * 0.25
        else:
            self.d[w] = np.maximum(d, g)
        return self

    def hollow(self, region, voids, k=0.002):
        """Creuse une région en contournant ce que contient un autre moule de même grille (chambres d'eau)."""
        w, g = self._eval(region, 0.012)
        inside = np.maximum(g, -voids.d[w])
        d, g = self.d[w], -inside
        h = np.maximum(k - np.abs(d - g), 0) / k
        self.d[w] = np.maximum(d, g) + h * h * k * 0.25
        return self

    def keep(self, shape, k=0.0):
        """Ne garde que ce qui est dans la forme."""
        f, lo, hi = shape
        c, s = self.frame
        x = self.axes[0][:, None, None] - self.move[0]
        y = self.axes[1][None, :, None] - self.move[1]
        z = self.axes[2][None, None, :] - self.move[2]
        if s != 0.0 or c != 1.0:
            x, y = c * x - s * y, s * x + c * y
        self.d = np.maximum(self.d, f(x, y, z)).astype(np.float32)
        return self

    def solid(self, mat, tolerance=0.00035):
        """Tire la pièce du moule : maillage fermé, allégé là où c'est plat."""
        d = self.d
        d[0], d[-1], d[:, 0], d[:, -1], d[:, :, 0], d[:, :, -1] = 0.05, 0.05, 0.05, 0.05, 0.05, 0.05
        d[np.abs(d) < 1e-7] = 1e-7
        v, f, _, _ = marching_cubes(d, 0.0, spacing=(self.step,) * 3)
        v = v + self.lo.astype(np.float32)
        m = Manifold(Mesh(vert_properties=v.astype(np.float32), tri_verts=f.astype(np.uint32)))
        if m.volume() < 0:
            m = Manifold(Mesh(vert_properties=v.astype(np.float32), tri_verts=f[:, ::-1].astype(np.uint32)))
        assert not m.is_empty(), "moule vide ou ouvert : %s" % m.status()
        return mark(m.simplify(tolerance), mat)


# --- usinage ----------------------------------------------------------------------------------------------------------
def mark(m, mat):
    m = m.as_original()
    MAT[m.original_id()] = mat
    return m


def carve(solid, cutters):
    """Enlève tous les outils d'un coup : bien plus rapide qu'un par un."""
    return Manifold.batch_boolean([solid] + list(cutters), OpType.Subtract)


def join(solids):
    return Manifold.batch_boolean(list(solids), OpType.Add)


def aim(a, b):
    """Matrice qui couche l'axe z sur le segment a -> b."""
    a, b = np.array(a, float), np.array(b, float)
    w = (b - a) / np.linalg.norm(b - a)
    h = np.array([0, 1, 0]) if abs(w[1]) < 0.9 else np.array([1, 0, 0])
    u = np.cross(h, w)
    u /= np.linalg.norm(u)
    v = np.cross(w, u)
    return np.stack([u, v, w, a], 1)


def drill(a, b, r0, mat="alu_fin", r1=None, seg=0):
    """Cylindre (ou cône) franc entre deux points."""
    length = float(np.linalg.norm(np.array(b, float) - np.array(a, float)))
    seg = seg or int(np.clip(round(r0 * 900), 10, 72))
    return mark(Manifold.cylinder(length, r0, r0 if r1 is None else r1, seg), mat).transform(aim(a, b))


def block(lo, hi, mat="alu_fin"):
    lo, hi = np.minimum(lo, hi).astype(float), np.maximum(lo, hi).astype(float)
    return mark(Manifold.cube(tuple(hi - lo)), mat).translate(tuple(lo))


def plate(points, z0, z1, mat, chamfer=0.0, axis="z"):
    """Tôle ou bride découpée : contour (a, b) étiré, aux bords cassés."""
    q = np.array(points, float)
    if (q[:, 0] * np.roll(q[:, 1], -1) - np.roll(q[:, 0], -1) * q[:, 1]).sum() < 0:      # sens horaire : la surface serait vide
        q = q[::-1]
    c = CrossSection([[tuple(p) for p in q.tolist()]])
    assert c.area() > 0, "contour vide"
    z0, z1 = min(z0, z1), max(z0, z1)
    if chamfer <= 0:
        m = c.extrude(z1 - z0)
    else:
        small = c.offset(-chamfer)
        m = Manifold.batch_hull([small.extrude(1e-4), c.extrude(1e-4).translate((0, 0, chamfer))]) if convex(points) else c.extrude(z1 - z0)
        if convex(points):
            m = Manifold.batch_hull([small.extrude(1e-5), c.extrude(max(z1 - z0 - 2 * chamfer, 1e-5)).translate((0, 0, chamfer)), small.extrude(1e-5).translate((0, 0, z1 - z0 - 1e-5))])
    m = mark(m, mat).translate((0, 0, z0))
    if axis == "x":                       # (a, b, h) -> (h, b, a), sens gardé
        m = m.transform(np.array([[0, 0, 1.0, 0], [0, 1.0, 0, 0], [1.0, 0, 0, 0]]))
    elif axis == "y":                     # (a, b, h) -> (a, h, b)
        m = m.transform(np.array([[1.0, 0, 0, 0], [0, 0, 1.0, 0], [0, 1.0, 0, 0]]))
    return m


def convex(points):
    p = np.array(points, float)
    e = np.roll(p, -1, 0) - p
    n = np.roll(e, -1, 0)
    c = e[:, 0] * n[:, 1] - e[:, 1] * n[:, 0]
    return bool((c >= -1e-12).all() or (c <= 1e-12).all())


def turned(profile, mat, a=(0, 0, 0), b=(0, 0, 1), seg=32):
    """Pièce tournée fermée : profil [(rayon, hauteur)] autour de l'axe a -> b."""
    pts = [(max(float(r), 0.0), float(h)) for r, h in profile]
    if pts[0][0] > 1e-9:
        pts = [(0.0, pts[0][1])] + pts
    if pts[-1][0] > 1e-9:
        pts = pts + [(0.0, pts[-1][1])]
    c = CrossSection([pts])
    if c.area() <= 0:
        c = CrossSection([pts[::-1]])
    m = c.revolve(seg)
    w = np.array(b, float) - np.array(a, float)
    return mark(m, mat).transform(aim(a, np.array(a, float) + w / np.linalg.norm(w)))


def spin(m, angle, move=(0, 0, 0)):
    """Passe un solide du repère d'une rangée (u, v, z) au repère du moteur."""
    c, s = rot(angle)
    return m.transform(np.array([[c, s, 0, move[0]], [-s, c, 0, move[1]], [0, 0, 1, move[2]]], float))


# --- pièces finies ------------------------------------------------------------------------------------------------------
class Piece(Mec):
    """Solides usinés et quincaillerie de detail.py, réunis en un seul maillage."""

    def __init__(self, name, origin=(0, 0, 0)):
        super().__init__(name, origin)
        self.sheets = []                  # (sommets, triangles, matière par triangle, chaleur)
        self.crease = 48.0

    def put(self, solid, heat=None, refine=0.030):
        if solid.is_empty():
            return self
        m = solid.refine_to_length(refine) if refine else solid
        mesh = m.to_mesh()
        v = np.array(mesh.vert_properties[:, :3], np.float64)
        f = np.array(mesh.tri_verts, np.int64)
        mats = np.zeros(len(f), np.int32)
        index, ids = np.array(mesh.run_index) // 3, np.array(mesh.run_original_id)
        for i, k in enumerate(ids):
            mats[index[i]:index[i + 1]] = NAMES.index(MAT[int(k)])
        self.sheets.append((v, f, mats, self.heat if heat is None else heat))
        return self

    def slab(self, *args, **kw):
        """Plaque de detail.py, faces vers l'extérieur (ici, rien ne les remet à l'endroit ensuite)."""
        first = len(self.faces)
        super().slab(*args, **kw)
        v = np.array([tuple(p) for p in self.verts], np.float64)
        volume = sum(np.dot(v[q[0]], np.cross(v[q[i]], v[q[i + 1]])) for q in self.faces[first:] for i in range(1, len(q) - 1))
        if volume < 0:
            self.faces[first:] = [q[::-1] for q in self.faces[first:]]

    def arrays(self):
        """Tous les triangles : positions, matière, dépliage, mouvement, chaleur."""
        out = []
        for v, f, mats, heat in self.sheets:
            uv = np.zeros((len(v), 2))
            uv[:, 0] = heat
            out.append((v, f, mats, uv, np.zeros(len(v)), np.zeros(len(v))))
        if self.verts:
            v = np.array([tuple(p) for p in self.verts], np.float64)
            pal = np.array(self.pal, np.int32)
            uv = np.array(self.uvs, np.float64)
            code = np.array([m[1] for m in self.move])
            edge = np.array(self.edge, np.float64)
            tri = []
            for q in self.faces:
                for i in range(1, len(q) - 1):
                    tri.append((q[0], q[i], q[i + 1]))
            f = np.array(tri, np.int64)
            out.append((v, f, pal[f[:, 0]], uv, code, edge))
        return out


def weld(v, tolerance=2e-6):
    """Réunit les sommets confondus : (numéro unique de chaque sommet, combien)."""
    key = np.round(v / tolerance).astype(np.int64)
    _, inverse = np.unique(key, axis=0, return_inverse=True)
    return inverse.ravel()


def shade(v, f, crease):
    """Normales de coin : moyenne des faces voisines pesée par leur aire, sauf au-delà d'une arête vive."""
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    n = np.cross(b - a, c - a)
    area = np.linalg.norm(n, axis=1)
    ok = area > 1e-13
    n[ok] /= area[ok, None]
    w = weld(v)
    corner_vertex = w[f].ravel()                     # sommet réuni de chaque coin
    corner_face = np.repeat(np.arange(len(f)), 3)
    order = np.argsort(corner_vertex, kind="stable")
    cv, cf = corner_vertex[order], corner_face[order]
    start = np.flatnonzero(np.r_[True, cv[1:] != cv[:-1]])
    size = np.diff(np.r_[start, len(cv)])
    out = np.zeros((len(cv), 3))
    limit = math.cos(math.radians(crease))
    for k in np.unique(size):
        s = start[size == k]
        idx = s[:, None] + np.arange(k)[None]
        faces = cf[idx]                              # (g, k)
        nn = n[faces]
        ww = area[faces]
        dot = np.einsum("gik,gjk->gij", nn, nn)
        weight = np.where(dot > limit, ww[:, None, :], 0.0)
        total = np.einsum("gij,gjk->gik", weight, nn)
        length = np.linalg.norm(total, axis=2, keepdims=True)
        total = np.where(length > 1e-14, total / np.maximum(length, 1e-14), nn)
        out[idx.ravel()] = gather(total, ww).reshape(-1, 3)
    corners = np.empty_like(out)
    corners[order] = out
    return corners.reshape(-1, 3, 3), ok


def gather(normals, areas, limit=0.88):
    """Autour d'un même sommet, les normales presque pareilles deviennent la même : celle de la plus grande face."""
    g, k = areas.shape
    order = np.argsort(-areas, axis=1, kind="stable")
    rows = np.arange(g)[:, None]
    n = normals[rows, order]
    lead = np.zeros((g, k), np.int64)
    for j in range(1, k):
        dot = np.einsum("gik,gk->gi", n[:, :j], n[:, j])
        dot = np.where(lead[:, :j] == np.arange(j)[None], dot, -2.0)      # seulement les meneuses
        best = dot.argmax(1)
        lead[:, j] = np.where(dot[np.arange(g), best] > limit, best, j)
    out = np.empty_like(normals)
    out[rows, order] = n[rows, lead]
    return out


def _simplifier():
    """La bibliothèque d'allègement, appelée directement : sa liaison Python oublie d'annoncer ses types et plante."""
    from meshoptimizer import _loader
    call = _loader.lib.meshopt_simplifyWithAttributes
    size, ptr = ctypes.c_size_t, ctypes.c_void_p
    call.argtypes = [ptr, ptr, size, ptr, size, size, ptr, size, ptr, size, ptr, size, ctypes.c_float, ctypes.c_uint, ptr]
    call.restype = size
    return call


def hidden(mesh, rays=40, seed=5):
    """Sommets qu'on ne peut pas voir du dehors (chambres d'eau, conduits) : aucun rayon ne s'échappe."""
    from embreex import rtcore_scene
    from embreex.mesh_construction import TriangleMesh
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, mesh["v"].astype(np.float32)[mesh["f"]])
    rng = np.random.default_rng(seed)
    n = mesh["n"].astype(np.float32)
    origin = mesh["v"].astype(np.float32) + n * 0.0008
    shut = np.ones(len(n), bool)
    for _ in range(rays):
        at = np.flatnonzero(shut)
        if not len(at):
            break
        d = rng.normal(size=(len(at), 3)).astype(np.float32)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        d *= np.where((d * n[at]).sum(1) < 0, -1.0, 1.0)[:, None].astype(np.float32)
        shut[at[scene.run(origin[at], d, query="INTERSECT") < 0]] = False
    return shut


def lighten(mesh, ao, error=0.0005, crease=48.0):
    """Enlève les triangles qui ne changent ni la forme, ni la lumière, ni l'ombre de contact ; puis refait les normales."""
    import meshoptimizer as mo
    f = np.ascontiguousarray(mesh["f"].ravel(), np.uint32)
    v = np.ascontiguousarray(mesh["v"], np.float32)
    attr = np.ascontiguousarray(np.concatenate([mesh["n"], ao[:, None], mesh["a"][:, 1:3]], 1), np.float32)
    call = _simplifier()

    def cut(f, error, weights, lock=None):
        weights = np.array(weights, np.float32)
        out = np.empty_like(f)
        k = call(out.ctypes.data, f.ctypes.data, len(f), v.ctypes.data, len(v), v.strides[0], attr.ctypes.data, attr.strides[0], weights.ctypes.data,
                 len(weights), None if lock is None else lock.ctypes.data, 0, error, mo.SIMPLIFY_ERROR_ABSOLUTE, None)
        return np.ascontiguousarray(out[:k])
    if len(v) > 4000:
        inside = hidden(mesh)
        if inside.mean() > 0.05:           # visibles seulement en coupe : le contour suffit
            f = cut(f, 0.0024, [0.0006, 0.0006, 0.0006, 0.0, 0.0, 0.0], np.ascontiguousarray(~inside, np.uint8))
    out = cut(f, error, [0.0012, 0.0012, 0.0012, 0.0020, 0.004, 0.004])
    k = len(out)
    # sur la pièce allégée, une grande face plane impose sa normale à ses bords : plus d'ombre qui bave
    tri = out[:k].reshape(-1, 3).astype(np.int64)
    normals, ok = shade(mesh["v"].astype(np.float64), tri, crease)
    flat, normals = tri[ok].ravel(), normals[ok].reshape(-1, 3)
    key = np.concatenate([flat[:, None], np.round(normals * 200).astype(np.int64)], 1)
    _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
    at = flat[first]
    f = np.ascontiguousarray(inverse.ravel(), np.uint32)
    best = np.empty_like(f)
    mo.optimize_vertex_cache(best, f, len(f), len(at))
    return {"v": mesh["v"][at], "n": normals[first].astype(np.float32), "a": mesh["a"][at], "f": best.reshape(-1, 3)}, ao[at]


def finish(piece):
    """Sommets définitifs : un par position, normale, matière et dépliage différents."""
    vs, ns, cols, faces = [], [], [], []
    base = 0
    for v, f, mats, uv, code, edge in piece.arrays():
        normals, ok = shade(v, f, piece.crease)
        f, mats, normals = f[ok], mats[ok], normals[ok]
        flat = f.ravel()
        key = np.concatenate([weld(v)[flat][:, None], np.round(normals.reshape(-1, 3) * 400).astype(np.int64),
                              np.repeat(mats, 3)[:, None], np.round(uv[flat] * 20000).astype(np.int64)], 1)
        _, first, inverse = np.unique(key, axis=0, return_index=True, return_inverse=True)
        at = flat[first]
        vs.append(v[at])
        ns.append(normals.reshape(-1, 3)[first])
        cols.append(np.concatenate([np.repeat(mats, 3)[first][:, None], uv[at], code[at][:, None], edge[at][:, None]], 1))
        faces.append(inverse.reshape(-1, 3) + base)
        base += len(first)
    v, n = np.concatenate(vs), np.concatenate(ns)
    t = np.concatenate(faces)
    keep = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    return {"v": v.astype(np.float32), "n": n.astype(np.float32), "a": np.concatenate(cols).astype(np.float32), "f": t[keep].astype(np.uint32)}


def occlusion(mesh, others=(), rays=48, reach=0.09, seed=3):
    """Ombre de contact de chaque sommet : part de ciel cachée par la pièce elle-même (et par others)."""
    from embreex import rtcore_scene
    from embreex.mesh_construction import TriangleMesh
    scene = rtcore_scene.EmbreeScene()
    TriangleMesh(scene, mesh["v"].astype(np.float32)[mesh["f"]])
    for o in others:
        TriangleMesh(scene, o["v"].astype(np.float32)[o["f"]])
    rng = np.random.default_rng(seed)
    # directions en cosinus, les mêmes pour tous mais tournées au hasard
    i = np.arange(rays) + 0.5
    r = np.sqrt(i / rays)
    a = i * math.pi * (3 - math.sqrt(5))
    local = np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - r * r)], 1)
    n = mesh["n"].astype(np.float64)
    h = np.where(np.abs(n[:, 1:2]) < 0.9, np.array([[0, 1, 0]]), np.array([[1, 0, 0]]))
    u = np.cross(h, n)
    u /= np.maximum(np.linalg.norm(u, axis=1, keepdims=True), 1e-9)
    w = np.cross(n, u)
    turn = rng.random(len(n)) * 2 * math.pi
    ct, st = np.cos(turn)[:, None], np.sin(turn)[:, None]
    dark = np.zeros(len(n))
    origin = (mesh["v"] + n * 0.0006).astype(np.float32)
    for q in local:
        d = u * (q[0] * ct - q[1] * st) + w * (q[0] * st + q[1] * ct) + n * q[2]
        hit = scene.run(origin, d.astype(np.float32), dists=np.full(len(n), reach, np.float32), query="DISTANCE")
        dark += np.clip(1.0 - hit / reach, 0, 1)
    return np.clip(1.0 - dark / rays * 1.25, 0, 1).astype(np.float32)
