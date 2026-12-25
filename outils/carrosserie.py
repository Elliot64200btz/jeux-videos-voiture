"""Surface maîtresse d'une carrosserie, puis découpe en panneaux.

La forme est définie comme sur une planche de style : ligne de capot et de toit, avant,
arrière, flancs, pare-brise. Ces surfaces se rejoignent par des congés continus. La peau
obtenue est maillée, coupée le long du contour de chaque panneau, et garde partout la
normale exacte de la surface : les reflets coulent d'un panneau à l'autre.

Repère : x = droite, y = avant, z = haut (mètres). La voiture est symétrique.
"""
import math

import numpy as np


class Curve:
    """Ligne de style : des points reliés, puis adoucis sans créer de vagues."""

    def __init__(self, points, soft=0.05, h=0.002):
        p = np.array(sorted(points), float)
        lo, hi = p[0, 0], p[-1, 0]
        pad = 5 * soft + 1.2
        xs = np.arange(lo - pad, hi + pad + h, h)
        ys = np.interp(xs, p[:, 0], p[:, 1])
        s0 = (p[1, 1] - p[0, 1]) / (p[1, 0] - p[0, 0])
        s1 = (p[-1, 1] - p[-2, 1]) / (p[-1, 0] - p[-2, 0])
        ys = np.where(xs < lo, p[0, 1] + (xs - lo) * s0, ys)
        ys = np.where(xs > hi, p[-1, 1] + (xs - hi) * s1, ys)
        if soft > 0:
            n = int(4 * soft / h)
            k = np.arange(-n, n + 1) * h
            w = np.exp(-0.5 * (k / soft) ** 2)
            ys = np.convolve(ys, w / w.sum(), mode="same")
        self.x0, self.h, self.v, self.d = xs[0], h, ys, np.gradient(ys, h)

    def _cell(self, x):
        f = (np.asarray(x, float) - self.x0) / self.h
        i = np.clip(f.astype(int), 0, len(self.v) - 2)
        return i, np.clip(f - i, 0.0, 1.0)

    def __call__(self, x):
        i, t = self._cell(x)
        a, b = self.v[i], self.v[i + 1]
        da, db = self.d[i] * self.h, self.d[i + 1] * self.h
        t2, t3 = t * t, t * t * t
        return (2 * t3 - 3 * t2 + 1) * a + (t3 - 2 * t2 + t) * da + (3 * t2 - 2 * t3) * b + (t3 - t2) * db

    def slope(self, x):
        i, t = self._cell(x)
        return self.d[i] * (1 - t) + self.d[i + 1] * t


def smax(a, b, k):
    """Maximum adouci (raccord à courbure continue) : intersection avec congé."""
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.maximum(a, b) + h * h * h * k / 6.0


def smin(a, b, k):
    return -smax(-a, -b, k)


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * t * (t * (6 * t - 15) + 10)


def bump(d, w):
    return np.exp(-0.5 * (d / w) ** 2)


class Body:
    """Forme complète d'une voiture : field(p) < 0 à l'intérieur."""

    def __init__(self, c):
        self.c = c
        soft = c.get("soft", 0.06)
        self.top = Curve(c["top"], soft)
        self.crown = Curve(c["crown"], 0.12)
        self.front = Curve(c["front"], 0.016)
        self.rear = Curve(c["rear"], 0.016)
        self.bow_f = Curve([(-x, y) for x, y in c["bow_f"][1:]] + c["bow_f"], 0.045)
        self.bow_r = Curve([(-x, y) for x, y in c["bow_r"][1:]] + c["bow_r"], 0.045)
        self.width = Curve(c["width"], 0.12)
        self.flank = Curve(c["flank"], c.get("flank_soft", 0.022))
        self.belt = Curve(c["belt"], 0.10)
        self.ledge = Curve(c["ledge"], 0.10)
        self.pinch = Curve(c["pinch"], 0.12)
        self.roof = Curve(c["roof"], 0.10)
        self.edge_low = Curve(c["edge_low"], 0.10)
        self.edge_up = Curve(c["edge_up"], 0.10)
        self.sill = Curve(c["sill"], 0.03)
        self.axles = (c["front_axle"], c["front_axle"] - c["wheelbase"])
        self.arch_r = c["wheel_r"] + c.get("arch_gap", 0.052)
        self.arch_z = c["wheel_r"] + c.get("arch_lift", 0.006)

    # --- surfaces ---------------------------------------------------------------
    def pane(self, ax, y, z, spec, way):
        """Vitre bombée inclinée (pare-brise : way=1, lunette : way=-1)."""
        (yb, zb), (yt, zt) = spec["base"], spec["top"]
        length = math.hypot(yt - yb, zt - zb)
        dy, dz = (yt - yb) / length, (zt - zb) / length
        ye = y + way * spec["bow"] * (ax / 0.65) ** 2
        t = ((ye - yb) * dy + (z - zb) * dz) / length
        t = np.clip(t, -0.6, 1.6)
        return way * ((ye - yb) * dz - (z - zb) * dy) - spec["sag"] * (1 - (2 * t - 1) ** 2)

    def half(self, y, z):
        """Demi-largeur du flanc à la hauteur z."""
        c = self.c
        zb = self.belt(y)
        u = z - zb
        low = np.minimum(z, zb + 0.02)
        w = self.width(y) + self.flank(low)
        up = np.where(u > -0.03, 0.5 * (u + np.sqrt(u * u + 0.0004)), 0.0)
        w = w - self.ledge(y) * step(u, -0.022, 0.016)
        w = w - math.tan(math.radians(c["tumble"])) * up - c["tumble_curve"] * up * up
        w = w - self.pinch(y) * step(u, -0.12, 0.25)
        # élargissement discret autour des roues, puis lèvre d'arche
        for ay in self.axles:
            r = np.hypot(y - ay, z - self.arch_z)
            w = w + c.get("flare", 0.010) * bump(r - self.arch_r, 0.085) * step(z, 0.95, 0.60)
            w = w + c.get("lip", 0.006) * bump(r - self.arch_r - 0.012, 0.013)
        # pare-chocs : débordement vers les flancs
        for way, start, b in ((1, self.axles[0], c["bump_f"]), (-1, -self.axles[1], c["bump_r"])):
            on = step(way * y, start + self.arch_r * 0.55, start + self.arch_r + 0.10)
            w = w + b["side"] * on * step(z, b["z"] + 0.016, b["z"] - 0.014)
        return w

    def field(self, p):
        c = self.c
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        ax = np.abs(x)
        top = self.top(y) - self.crown(y) * (ax / 0.7) ** 2.0
        low = (z - top) / np.sqrt(1 + self.top.slope(y) ** 2)
        ws, bl = c["windshield"], c["backlight"]
        roof = z - (self.roof(y) - c["roof_crown"] * (ax / 0.6) ** 2)
        cab = smax(self.pane(ax, y, z, ws, 1), roof, c["k_header"])
        cab = smax(cab, self.pane(ax, y, z, bl, -1), c["k_rear"])
        s = smin(low, cab, c["k_cowl"])
        bf, br = c["bump_f"], c["bump_r"]
        yf = self.front(z) - self.bow_f(ax) + bf["out"] * step(z, bf["z"] + 0.016, bf["z"] - 0.014)
        front = (y - yf) / np.sqrt(1 + self.front.slope(z) ** 2 + self.bow_f.slope(ax) ** 2)
        yr = self.rear(z) + self.bow_r(ax) - br["out"] * step(z, br["z"] + 0.016, br["z"] - 0.014)
        rear = (yr - y) / np.sqrt(1 + self.rear.slope(z) ** 2 + self.bow_r.slope(ax) ** 2)
        s = smax(s, front, c["k_nose"])
        s = smax(s, rear, c["k_tail"])
        side = ax - self.half(y, z)
        high = step(z - self.belt(y), -0.04, 0.06)
        k = self.edge_low(y) * (1 - high) + self.edge_up(y) * high
        return smax(s, side, k)

    # distances signées aux surfaces de style (négatives à l'intérieur)
    def ws(self, p):
        return self.pane(np.abs(p[..., 0]), p[..., 1], p[..., 2], self.c["windshield"], 1)

    def bl(self, p):
        return self.pane(np.abs(p[..., 0]), p[..., 1], p[..., 2], self.c["backlight"], -1)

    def rf(self, p):
        return p[..., 2] - (self.roof(p[..., 1]) - self.c["roof_crown"] * (np.abs(p[..., 0]) / 0.6) ** 2)

    def lo(self, p):
        y = p[..., 1]
        top = self.top(y) - self.crown(y) * (np.abs(p[..., 0]) / 0.7) ** 2.0
        return (p[..., 2] - top) / np.sqrt(1 + self.top.slope(y) ** 2)

    def sd(self, p):
        return np.abs(p[..., 0]) - self.half(p[..., 1], p[..., 2])

    def fr(self, p):
        x, z = np.abs(p[..., 0]), p[..., 2]
        return (p[..., 1] - self.front(z) + self.bow_f(x)) / np.sqrt(
            1 + self.front.slope(z) ** 2 + self.bow_f.slope(x) ** 2)

    def re(self, p):
        x, z = np.abs(p[..., 0]), p[..., 2]
        return (self.rear(z) + self.bow_r(x) - p[..., 1]) / np.sqrt(
            1 + self.rear.slope(z) ** 2 + self.bow_r.slope(x) ** 2)

    def over(self, p):
        """Hauteur au-dessus de la ceinture de caisse."""
        return p[..., 2] - self.belt(p[..., 1])

    def arch(self, p, k):
        return np.hypot(p[..., 1] - self.axles[k], p[..., 2] - self.arch_z) - self.arch_r

    # points de la peau
    def skin_x(self, y, z):
        """Demi-largeur extérieure à (y, z)."""
        o = np.array([[0.0, y, z]])
        return float(self.cast(o, np.array([[1.0, 0.0, 0.0]]))[0, 0])

    def skin_z(self, x, y):
        o = np.array([[x, y, self.c["core_z"]]])
        return float(self.cast(o, np.array([[0.0, 0.0, 1.0]]))[0, 2])

    def skin_y(self, x, z, way=1):
        o = np.array([[x, 0.0, z]])
        return float(self.cast(o, np.array([[0.0, float(way), 0.0]]))[0, 1])

    def normal(self, p, e=0.0015):
        g = np.stack([self.field(p + np.eye(3)[i] * e) - self.field(p - np.eye(3)[i] * e) for i in range(3)], -1)
        # sur l'axe de symétrie la normale n'a pas de composante latérale
        g[..., 0] = np.where(np.abs(p[..., 0]) < 1e-6, 0.0, g[..., 0])
        return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)

    def project(self, p, rounds=3):
        p = np.array(p, float)
        center = np.abs(p[..., 0]) < 1e-7
        for _ in range(rounds):
            p = p - self.normal(p) * self.field(p)[..., None]
            p[..., 0] = np.where(center, 0.0, p[..., 0])
        return p

    def cast(self, origin, direction):
        """Avance de l'intérieur vers la peau."""
        t = np.zeros(origin.shape[:-1])
        for _ in range(90):
            f = self.field(origin + direction * t[..., None])
            t = np.clip(t - f, 0.0, 3.0)
        for _ in range(6):
            p = origin + direction * t[..., None]
            f = self.field(p)
            d = (self.field(p + direction * 1e-4) - f) / 1e-4
            t = np.clip(t - np.where(np.abs(d) > 0.05, f / np.where(np.abs(d) > 0.05, d, 1.0), f), 0.0, 3.0)
        return origin + direction * t[..., None]

    # --- maillage -----------------------------------------------------------------
    def grid(self, rows=52, spacing=0.031, fan=20):
        """Grille de la demi-voiture (x >= 0) : lignes du bas de caisse au toit."""
        c = self.c
        z0 = c["core_z"]
        y1, y0 = c["nose"] - c["core_f"], c["tail"] + c["core_r"]
        # colonnes : plus serrées là où la silhouette tourne
        ys = np.linspace(y0, y1, 900)
        turn = np.zeros_like(ys)
        for x in (0.0, 0.35, 0.55):
            o = np.stack([np.zeros_like(ys), ys, np.full_like(ys, z0)], -1)
            ang = math.atan2(0.75, max(x, 1e-6))
            d = np.broadcast_to(np.array([math.cos(ang), 0.0, math.sin(ang)]), o.shape)
            n = self.normal(self.cast(o, d))
            turn = np.maximum(turn, np.linalg.norm(np.gradient(n, ys, axis=0), axis=-1))
        density = 1.0 / spacing + turn * 4.0
        kernel = np.ones(25) / 25
        density = np.convolve(np.pad(density, 12, mode="edge"), kernel, mode="valid")
        cum = np.concatenate([[0], np.cumsum((density[1:] + density[:-1]) / 2 * np.diff(ys))])
        count = int(round(cum[-1]))
        mid = np.interp(np.linspace(0, cum[-1], count + 1), cum, ys)
        cols = [(y0, -math.pi / 2 * (1 - k / fan)) for k in range(fan)]
        cols += [(y, 0.0) for y in mid]
        cols += [(y1, math.pi / 2 * (k + 1) / fan) for k in range(fan)]

        dense = np.radians(np.linspace(-90, 90, 361))
        yo = np.array([q[0] for q in cols])[:, None]
        phi = np.array([q[1] for q in cols])[:, None]
        o = np.stack(np.broadcast_arrays(0.0, yo, z0), -1) + np.zeros((len(cols), len(dense), 1))
        d = np.stack([np.cos(phi) * np.cos(dense), np.sin(phi) * np.ones_like(dense), np.cos(phi) * np.sin(dense)], -1)
        pts = self.cast(o, d)
        nor = self.normal(pts)
        out = []
        for j in range(len(cols)):
            p, n = pts[j], nor[j]
            level = self.sill(p[:, 1]) - 0.045 - 0.16 * min(1.0, abs(float(phi[j, 0])) * 2.0)
            low = p[:, 2] < level
            start = 0
            if low.any():
                start = int(np.nonzero(low)[0].max())
            a = dense[start:].copy()
            if low.any() and start + 1 < len(dense):
                za, zb = p[start, 2] - level[start], p[start + 1, 2] - level[start + 1]
                if zb > za:
                    a[0] += (a[1] - a[0]) * min(1.0, max(0.0, -za / (zb - za)))
            ds = np.linalg.norm(np.diff(p[start:], axis=0), axis=1)
            dn = np.linalg.norm(np.diff(n[start:], axis=0), axis=1)
            if low.any():
                ds[0] = min(ds[0], 0.01)
            w = ds / 0.030 + np.minimum(dn, 0.6) * 2.6 + 1e-4
            cum = np.concatenate([[0], np.cumsum(w)])
            out.append(np.interp(np.linspace(0, cum[-1], rows + 1), cum, a))
        ang = np.array(out)
        # adoucit la répartition d'une colonne à l'autre
        for _ in range(3):
            ang[1:-1] = (ang[:-2] + 2 * ang[1:-1] + ang[2:]) / 4
        o = np.stack(np.broadcast_arrays(0.0, yo, z0), -1) + np.zeros((len(cols), rows + 1, 1))
        d = np.stack([np.cos(phi) * np.cos(ang), np.sin(phi) * np.ones_like(ang), np.cos(phi) * np.sin(ang)], -1)
        pts = self.cast(o, d)
        pts[:, -1, 0] = 0.0
        return pts


class Shell:
    """Peau de la demi-voiture : sommets, faces, puis découpes successives."""

    def __init__(self, body, pts):
        self.body = body
        n, m = pts.shape[0], pts.shape[1]
        index, verts, faces = {}, [], []
        ids = np.zeros((n, m), int)
        for i in range(n):
            for j in range(m):
                key = tuple(np.round(pts[i, j], 5))
                if key not in index:
                    index[key] = len(verts)
                    verts.append(pts[i, j])
                ids[i, j] = index[key]
        for i in range(n - 1):
            for j in range(m - 1):
                loop = []
                for k in (ids[i, j], ids[i + 1, j], ids[i + 1, j + 1], ids[i, j + 1]):
                    if k not in loop:
                        loop.append(int(k))
                if len(loop) >= 3:
                    faces.append(loop)
        self.v = np.array(verts)
        self.faces = faces
        self.region = [""] * len(faces)
        self.mat = ["paint"] * len(faces)

    def drop(self, test):
        """Supprime les faces dont le centre vérifie test."""
        keep = ~test(self.centers())
        self.faces = [f for f, k in zip(self.faces, keep) if k]
        self.region = [f for f, k in zip(self.region, keep) if k]
        self.mat = [f for f, k in zip(self.mat, keep) if k]

    def free(self, where=None):
        """Zone encore non attribuée (et dans where)."""
        def test(p):
            ok = np.array([r == "" for r in self.region])
            return ok if where is None else ok & where(p)
        return test

    def inside(self, *names):
        return lambda p: np.array([r in names for r in self.region])

    def claim(self, name, f, where=None, gap=0.005, mat="paint", rim=None, fine=None):
        """Attribue au panneau name la zone f < 0, bordée d'un jeu (ou d'un joint rim)."""
        test = self.free(where)
        if fine:
            self.refine(lambda p: test(p) & (np.abs(f(p)) < fine * 0.85), fine)
        half = gap / 2
        if gap > 0:
            self.cut(lambda p: f(p) + half, test)
            self.cut(lambda p: f(p) - half, test)
        else:
            self.cut(f, test)
        if rim:
            self.cut(lambda p: f(p) - rim[1], test)
        c = self.centers()
        ok, d = test(c), f(c)
        for i in range(len(self.faces)):
            if not ok[i]:
                continue
            if d[i] < -half:
                self.region[i], self.mat[i] = name, mat
            elif d[i] < half:
                self.region[i], self.mat[i] = "gap:" + name, "liner"
            elif rim and d[i] < rim[1]:
                self.region[i], self.mat[i] = name + "_rim", rim[0]

    def paint(self, f, mat, names, where=None):
        """Change la matière de la zone f < 0 dans les panneaux names (f : fonction ou liste)."""
        inside = self.inside(*names)
        test = inside if where is None else (lambda p: inside(p) & where(p))
        lines = f if isinstance(f, (list, tuple)) else [f]
        for line in lines:
            self.cut(line, test)
        c = self.centers()
        ok, d = test(c), np.max([line(c) for line in lines], axis=0)
        for i in range(len(self.faces)):
            if ok[i] and d[i] < 0:
                self.mat[i] = mat

    def centers(self):
        return np.array([self.v[f].mean(axis=0) for f in self.faces])

    def refine(self, near, size, rounds=4):
        """Divise les faces de la zone near jusqu'à des arêtes plus courtes que size."""
        for _ in range(rounds):
            c = self.centers()
            pick = near(c)
            split = {}
            chosen = []
            for k, face in enumerate(self.faces):
                if not pick[k]:
                    continue
                pts = self.v[face]
                if np.linalg.norm(pts - np.roll(pts, -1, axis=0), axis=1).max() <= size:
                    continue
                chosen.append(k)
                for a, b in zip(face, face[1:] + face[:1]):
                    split.setdefault((min(a, b), max(a, b)), len(split))
            if not chosen:
                return
            pair = np.array(list(split.keys()))
            base = len(self.v)
            mid = (self.v[pair[:, 0]] + self.v[pair[:, 1]]) / 2
            heart = np.array([self.v[self.faces[k]].mean(axis=0) for k in chosen])
            self.v = np.vstack([self.v, self.body.project(mid, 2), self.body.project(heart, 2)])
            middle = {key: base + i for key, i in split.items()}
            center = {k: base + len(pair) + i for i, k in enumerate(chosen)}
            out, region, mats = [], [], []
            for k, face in enumerate(self.faces):
                if k in center:
                    n = len(face)
                    for i in range(n):
                        a, b, z = face[i], face[(i + 1) % n], face[i - 1]
                        out.append([a, middle[(min(a, b), max(a, b))], center[k], middle[(min(z, a), max(z, a))]])
                        region.append(self.region[k])
                        mats.append(self.mat[k])
                    continue
                loop = []
                for a, b in zip(face, face[1:] + face[:1]):
                    loop.append(a)
                    m = middle.get((min(a, b), max(a, b)))
                    if m is not None:
                        loop.append(m)
                out.append(loop)
                region.append(self.region[k])
                mats.append(self.mat[k])
            self.faces, self.region, self.mat = out, region, mats

    def cut(self, f, where=None):
        """Coupe les faces le long de la ligne f(p) = 0 (dans la zone where)."""
        val = f(self.v)
        val = np.where(np.abs(val) < 4e-5, 0.0, val)
        sign = np.sign(val).astype(int)
        active = np.ones(len(self.faces), bool) if where is None else where(self.centers())
        edges = {}
        for k, face in enumerate(self.faces):
            if not active[k]:
                continue
            for a, b in zip(face, face[1:] + face[:1]):
                if sign[a] * sign[b] < 0:
                    edges.setdefault((min(a, b), max(a, b)), len(edges))
        if edges:
            pair = np.array(list(edges.keys()))
            a, b = self.v[pair[:, 0]], self.v[pair[:, 1]]
            lo, hi = np.zeros(len(pair)), np.ones(len(pair))
            slo = sign[pair[:, 0]]
            t = val[pair[:, 0]] / (val[pair[:, 0]] - val[pair[:, 1]])
            for _ in range(14):
                p = a + (b - a) * t[:, None]
                q = self.body.project(p, 1)
                s = np.sign(f(q))
                same = s == slo
                lo = np.where(same, t, lo)
                hi = np.where(same, hi, t)
                t = (lo + hi) / 2
            p = self.body.project(a + (b - a) * t[:, None], 2)
            on_axis = (np.abs(a[:, 0]) < 1e-7) & (np.abs(b[:, 0]) < 1e-7)
            p[on_axis, 0] = 0.0
            base = len(self.v)
            self.v = np.vstack([self.v, p])
            extra = {key: base + i for key, i in edges.items()}
            sign = np.concatenate([sign, np.zeros(len(p), int)])
        else:
            extra = {}
        out, region, mats = [], [], []
        for k, face in enumerate(self.faces):
            loop = []
            for a, b in zip(face, face[1:] + face[:1]):
                loop.append(a)
                m = extra.get((min(a, b), max(a, b)))
                if m is not None:
                    loop.append(m)
            pieces = self._split(loop, sign) if active[k] else [loop]
            out.extend(pieces)
            region.extend([self.region[k]] * len(pieces))
            mats.extend([self.mat[k]] * len(pieces))
        self.faces, self.region, self.mat = out, region, mats

    def _split(self, loop, sign):
        """Sépare une face en morceaux situés d'un seul côté de la ligne."""
        out, rest = [], list(loop)
        for _ in range(12):
            s = [sign[i] for i in rest]
            if not (1 in s and -1 in s):
                break
            n = len(rest)
            # passages d'un côté à l'autre (un seul point par passage)
            marks = [i for i in range(n) if s[i] == 0 and s[i - 1] != 0
                     and s[i - 1] * self._side(s, i, 1) < 0]
            if len(marks) < 2:
                break
            best = None
            for q, i in enumerate(marks):
                j = marks[(q + 1) % len(marks)]
                size = (j - i) % n or n
                if best is None or size < best[0]:
                    best = (size, i, j)
            _, i, j = best
            piece = rest[i:j + 1] if i < j else rest[i:] + rest[:j + 1]
            other = rest[j:] + rest[:i + 1] if i < j else rest[j:i + 1]
            if len(piece) >= 3:
                out.append(piece)
            if len(other) < 3:
                return out
            rest = other
        out.append(rest)
        return out

    @staticmethod
    def _side(s, i, way):
        n = len(s)
        for k in range(1, n):
            q = s[(i + way * k) % n]
            if q != 0:
                return q
        return 0


# --- contours ----------------------------------------------------------------------

def inset(points, r):
    """Rentre un polygone de r (pour arrondir ses coins ensuite)."""
    pts = [np.array(p, float) for p in points]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
    way = 1.0 if area > 0 else -1.0
    out = []
    n = len(pts)
    for i in range(n):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        d1, d2 = (b - a) / np.linalg.norm(b - a), (c - b) / np.linalg.norm(c - b)
        n1, n2 = np.array([-d1[1], d1[0]]) * way, np.array([-d2[1], d2[0]]) * way
        m = n1 + n2
        out.append(b + m * (r / max(0.35, 0.5 * float(m @ m))))
    return out


def polygon_sdf(u, v, points):
    """Distance signée à un polygone (négative à l'intérieur)."""
    pts = np.array(points, float)
    best = np.full(np.shape(u), 1e9)
    inside = np.zeros(np.shape(u), bool)
    for a, b in zip(pts, np.roll(pts, -1, axis=0)):
        e = b - a
        wu, wv = u - a[0], v - a[1]
        t = np.clip((wu * e[0] + wv * e[1]) / max(float(e @ e), 1e-12), 0.0, 1.0)
        best = np.minimum(best, (wu - e[0] * t) ** 2 + (wv - e[1] * t) ** 2)
        c1 = (a[1] <= v) != (b[1] <= v)
        with np.errstate(divide="ignore", invalid="ignore"):
            cross = (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]) + a[0]
        inside ^= c1 & (u < cross)
    d = np.sqrt(best)
    return np.where(inside, -d, d)


def outline(points, radius):
    """Contour aux coins arrondis : renvoie f(u, v), négative à l'intérieur."""
    core = inset(points, radius)
    return lambda u, v: polygon_sdf(u, v, core) - radius


class Panels:
    """Transforme les zones découpées en pièces : peau, arête arrondie et retour de tôle."""

    def __init__(self, shell):
        self.shell = shell
        self.v = shell.v
        self.n = shell.body.normal(shell.v)
        self.axis = np.abs(self.v[:, 0]) < 1e-6
        count = {}
        for face, region, mat in zip(shell.faces, shell.region, shell.mat):
            for a, b in zip(face, face[1:] + face[:1]):
                count.setdefault((min(a, b), max(a, b)), []).append((region, mat))
        self.users = count

    def faces(self, region, mat=None):
        sh = self.shell
        return [f for f, r, m in zip(sh.faces, sh.region, sh.mat) if r == region and (mat is None or m == mat)]

    def mats(self, region):
        sh = self.shell
        return sorted({m for r, m in zip(sh.region, sh.mat) if r == region})

    def emit(self, part, faces, mat, side="both", lift=0.0, flange=0.0, flange_mat=None, push=None, flip=False,
             round_edge=0.0022):
        """Ajoute des faces à une pièce, avec leur retour de tôle.

        side : "right", "left" ou "both" (moitiés soudées sur l'axe). lift : décalage le long de la
        normale. push : déplacement libre f(p, n). flange : profondeur du retour, ou fonction des
        voisins [(zone, matière)] de l'arête (0 = pas de retour).
        """
        used = sorted({i for f in faces for i in f})
        if not used:
            return
        local = {g: k for k, g in enumerate(used)}
        p, n = self.v[used], self.n[used]
        q = p + n * lift if push is None else push(p, n)
        mesh = [[local[i] for i in f] for f in faces]
        border = self._border(mesh, used, side, flange)
        worn = self._wear(mesh, used, side) if mat in ("paint", "glass") else None
        sign = -1.0 if flip else 1.0
        base = None
        for way in ((1, -1) if side == "both" else (1,) if side == "right" else (-1,)):
            m = np.array([way, 1.0, 1.0])
            turn = (way < 0) != flip
            if side == "both" and way < 0:
                remap = {}
                for k in range(len(used)):
                    if self.axis[used[k]]:
                        remap[k] = base + k
                        continue
                    remap[k] = len(part.verts)
                    if worn is not None:
                        part.wear[len(part.verts)] = float(worn[k])
                    part.normals[len(part.verts)] = tuple(float(v) for v in n[k] * sign * m)
                    part.verts.append(tuple(float(v) for v in q[k] * m))
                for f in mesh:
                    loop = [remap[i] for i in f]
                    part.faces.append(loop[::-1] if turn else loop)
                    part.mats.append(mat)
            else:
                base = len(part.verts)
                if worn is not None:
                    for k in range(len(used)):
                        part.wear[base + k] = float(worn[k])
                part.surface(q * m, n * sign * m, [f[::-1] if turn else f for f in mesh], mat)
            if border:
                self._flange(part, q, n, border, m, turn, flange_mat or mat, sign, round_edge)

    def _wear(self, mesh, used, side):
        """Proximité du bord de la tôle : 1 sur le bord, 0 au milieu (la rouille part des bords)."""
        rim = {}
        for f in mesh:
            for a, b in zip(f, f[1:] + f[:1]):
                key = (min(a, b), max(a, b))
                rim[key] = rim.get(key, 0) + 1
        ids = sorted({i for (a, b), c in rim.items() if c == 1
                      and not (side == "both" and self.axis[used[a]] and self.axis[used[b]]) for i in (a, b)})
        if not ids:
            return np.zeros(len(used))
        p = self.v[used]
        edge = p[ids]
        out = np.zeros(len(used))
        for k in range(0, len(used), 512):
            d = np.linalg.norm(p[k:k + 512, None, :] - edge[None, :, :], axis=2).min(axis=1)
            out[k:k + 512] = np.exp(-d / 0.040)
        return out

    def _border(self, mesh, used, side, flange):
        if not flange:
            return []
        edges = {}
        for f in mesh:
            for a, b in zip(f, f[1:] + f[:1]):
                edges[(a, b)] = True
        own = None
        out = []
        for (a, b) in edges:
            if (b, a) in edges:
                continue
            ga, gb = used[a], used[b]
            if self.axis[ga] and self.axis[gb] and side == "both":
                continue
            if callable(flange):
                around = self.users.get((min(ga, gb), max(ga, gb)), [])
                depth = flange(around)
            else:
                depth = flange
            if depth > 0:
                out.append((a, b, depth))
        return out

    def _flange(self, part, q, n, border, m, turn, mat, sign, r):
        out, deep = {}, {}
        for a, b, depth in border:
            e = q[b] - q[a]
            for k in (a, b):
                w = np.cross(e, n[k])
                out[k] = out.get(k, 0) + w / max(np.linalg.norm(w), 1e-9)
                deep[k] = max(deep.get(k, 0), depth)
        ids = sorted(out)
        pos = {k: i for i, k in enumerate(ids)}
        w = np.array([out[k] / max(np.linalg.norm(out[k]), 1e-9) for k in ids])
        d = np.array([deep[k] for k in ids])[:, None]
        a, na = q[ids], n[ids]
        rings = [(a, na * sign), (a - na * sign * np.minimum(r, d * 0.4), w), (a - na * sign * d, w)]
        verts = np.vstack([v * m for v, _ in rings])
        normals = np.vstack([u * m for _, u in rings])
        c = len(ids)
        if mat == "paint":
            for k in range(3 * c):
                part.wear[len(part.verts) + k] = 1.0
        faces = []
        for x, y, _ in border:
            i, j = pos[x], pos[y]
            for k in range(2):
                f = [j + k * c, i + k * c, i + (k + 1) * c, j + (k + 1) * c]
                faces.append(f[::-1] if turn else f)
        part.surface(verts, normals, faces, mat)

    def walls(self, part, faces, mat, shift, side="right"):
        """Parois d'un logement : du bord de la zone vers le fond (tournées vers l'intérieur)."""
        used = sorted({i for f in faces for i in f})
        local = {g: k for k, g in enumerate(used)}
        q = self.v[used]
        mesh = [[local[i] for i in f] for f in faces]
        border = self._border(mesh, used, side, 1.0)
        way = -1 if side == "left" else 1
        m = np.array([way, 1.0, 1.0])
        for a, b, _ in border:
            quad = [q[a] * m, q[b] * m, (q[b] + shift) * m, (q[a] + shift) * m]
            center = q.mean(axis=0) * m + np.asarray(shift) * 0.5 * m
            part.quad([tuple(v) for v in quad], mat, toward=tuple(center))
