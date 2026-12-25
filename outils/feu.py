"""Flammes et fumée du jeu : simulation de gaz chauds en trois dimensions, puis planches animées.

Usage : python3 feu.py simule <grand|frange|fumee> <dossier de travail> [finesse]     la simulation, gardée en .npy
        python3 feu.py planches <dossier de travail> <dossier des textures>            les images du jeu
Le solveur est feu_solveur.c, compilé au premier lancement (gcc).

Planche de flammes : R lumière, G suie, B et A mouvement à l'écran (x, haut) pour fondre une image dans la suivante.
Planches de fumée : lumière reçue de six côtés (a : droite, gauche, haut, bas ; b : devant, derrière), en racine carrée, puis épaisseur et opacité.
"""
import ctypes
import os
import subprocess
import sys
import time

import numpy as np
from PIL import Image
from scipy.fft import dct, dstn, idct, idstn
from scipy.ndimage import gaussian_filter, map_coordinates, zoom

HERE = os.path.dirname(os.path.abspath(__file__))
F = ctypes.POINTER(ctypes.c_float)


def ptr(a):
    assert a.dtype == np.float32 and a.flags["C_CONTIGUOUS"]
    return a.ctypes.data_as(F)


class Gas:
    """Air, combustible, chaleur et suie dans une boîte ouverte, posée sur un sol. Axes : [haut, profondeur, largeur]."""

    def __init__(self, work, shape, dx, ground=True):
        lib = os.path.join(work, "solveur.so")
        source = os.path.join(HERE, "feu_solveur.c")
        if not os.path.exists(lib) or os.path.getmtime(lib) < os.path.getmtime(source):
            subprocess.check_call(["gcc", "-O3", "-march=native", "-fopenmp", "-ffast-math", "-shared", "-fPIC", source, "-o", lib, "-lm"])
        self.c = ctypes.CDLL(lib)
        self.nz, self.ny, self.nx = shape
        self.dx = dx
        self.c.taille(self.nx, self.ny, self.nz, int(ground))
        self.ground = ground
        new = lambda *s: np.zeros(s, np.float32)
        nz, ny, nx = shape
        self.u, self.v, self.w = new(nz, ny, nx + 1), new(nz, ny + 1, nx), new(nz + 1, ny, nx)
        self.fuel, self.react, self.heat, self.soot = (new(*shape) for _ in range(4))
        # pression : ouverte sur les côtés et en haut (sinus), sol plein (cosinus)
        ex = 2 * np.cos(np.pi * (np.arange(nx) + 1) / nx) - 2
        ey = 2 * np.cos(np.pi * (np.arange(ny) + 1) / ny) - 2
        ez = 2 * np.cos(np.pi * (np.arange(nz) + (0.5 if ground else 1.0)) / nz) - 2
        self.lap = (ez[:, None, None] + ey[None, :, None] + ex[None, None, :]).astype(np.float32)
        # près des bords ouverts, l'air se calme : sinon il tourbillonne sur lui-même et s'emballe
        edge = lambda n: np.clip(np.minimum(np.arange(n) + 0.5, n - np.arange(n) - 0.5) / (0.09 * n), 0, 1)
        calm = edge(ny)[:, None] * edge(nx)[None, :]
        self.calm = (1.0 - (1.0 - calm) ** 2 * 0.30).astype(np.float32)

    def _carry(self, fields, shape, off, dt, sharp):
        n = len(fields)
        out = [np.empty_like(f) for f in fields]
        src = (F * n)(*[ptr(f) for f in fields])
        dst = (F * n)(*[ptr(f) for f in out])
        nz, ny, nx = shape
        f = ctypes.c_float
        self.c.transporte(ptr(self.u), ptr(self.v), ptr(self.w), src, dst, n, nx, ny, nz, f(off[0]), f(off[1]), f(off[2]), f(dt / self.dx), f(sharp))
        return out

    def step(self, dt, lift=11.0, heavy=0.0, curl=5.0, curl_hot=14.0, rate=1.6, soot=1.0, cool=2.2, fade=0.0, swell=1.2, drag=0.15, sharp=0.9, limit=8.0):
        f = ctypes.c_float
        nz, ny, nx = self.nz, self.ny, self.nx
        self.c.brule(ptr(self.fuel), ptr(self.react), ptr(self.heat), ptr(self.soot), f(dt), f(rate), f(soot), f(cool), f(fade))
        self.c.forces(ptr(self.u), ptr(self.v), ptr(self.w), ptr(self.heat), ptr(self.soot), f(self.dx), f(dt), f(lift), f(heavy), f(curl), f(curl_hot))
        self.project(swell)
        u = self._carry([self.u], (nz, ny, nx + 1), (0.0, 0.5, 0.5), dt, sharp)
        v = self._carry([self.v], (nz, ny + 1, nx), (0.5, 0.0, 0.5), dt, sharp)
        w = self._carry([self.w], (nz + 1, ny, nx), (0.5, 0.5, 0.0), dt, sharp)
        self.fuel, self.react, self.heat, self.soot = self._carry([self.fuel, self.react, self.heat, self.soot], (nz, ny, nx), (0.5, 0.5, 0.5), dt, sharp)
        self.u, self.v, self.w = u[0], v[0], w[0]
        for a in (self.fuel, self.react, self.heat, self.soot):           # rien n'entre par les bords
            a[:, :2] = 0; a[:, -2:] = 0; a[:, :, :2] = 0; a[:, :, -2:] = 0; a[-2:] = 0
        self.w[1:] *= self.calm[None]
        self.u[:, :, 1:] *= self.calm[None]
        self.v[:, 1:] *= self.calm[None]
        for a in (self.u, self.v, self.w):
            a *= 1.0 - drag * dt
            np.clip(a, -limit, limit, out=a)

    def project(self, swell):
        div = np.empty((self.nz, self.ny, self.nx), np.float32)
        self.c.divergence(ptr(self.u), ptr(self.v), ptr(self.w), ptr(self.react), ptr(div), ctypes.c_float(swell * self.dx))
        if self.ground:
            h = dct(dstn(div, type=2, axes=(1, 2), workers=4), type=4, axis=0, workers=4)
            h /= self.lap
            h = dct(h, type=4, axis=0, workers=4) / (2 * self.nz)
            p = idstn(h, type=2, axes=(1, 2), workers=4).astype(np.float32)
        else:
            h = dstn(div, type=2, workers=4)
            h /= self.lap
            p = idstn(h, type=2, workers=4).astype(np.float32)
        self.c.corrige(ptr(self.u), ptr(self.v), ptr(self.w), ptr(np.ascontiguousarray(p)))

    def photo(self, shine, ember, dark, r0=0.10, r1=0.55):
        out = np.zeros((self.nz, self.nx, 6), np.float32)
        f = ctypes.c_float
        self.c.photo(ptr(self.u), ptr(self.v), ptr(self.w), ptr(self.react), ptr(self.fuel), ptr(self.heat), ptr(self.soot), ptr(out),
                     f(shine * self.dx), f(ember * self.dx), f(dark * self.dx), f(r0), f(r1))
        return out


def flicker(rng, shape, cells, frames, smooth):
    """Bruit qui bouge dans le temps, entre 0 et 1 environ : [image, profondeur, largeur]."""
    base = rng.standard_normal((frames, *shape)).astype(np.float32)
    base = gaussian_filter(base, (smooth, *cells), mode="wrap")
    return base / base.std()


def burn(name, work, size, dx, disc, grain, warm, count, sub, fps, seed, look, gusts=0.35, **gas):
    """Un feu continu : la source « disc » (0 à 1) crache du gaz par bouffées ; on garde « count » photos."""
    start = time.time()
    rng = np.random.default_rng(seed)
    nz, ny, nx = size
    g = Gas(work, size, dx)
    noise = flicker(rng, (ny, nx), (grain / dx, grain / dx), (warm + count) * sub, 5)
    gust = flicker(rng, (1, 1), (0, 0), (warm + count) * sub, 26)[:, 0, 0]
    top = max(2, int(round(gas.pop("depth", 0.05) / dx)))
    out_speed = gas.pop("out_speed", 0.7)
    shots = []
    for n in range((warm + count) * sub):
        dt = 1.0 / fps / sub
        mask = (np.clip((disc * 2.2 + noise[n] * 0.55 - 0.75) * 2.0, 0, 1) * np.clip(disc * 8.0, 0, 1)).astype(np.float32)
        on = mask > 0.02
        for k in range(1, 1 + top):
            g.fuel[k][on] = np.maximum(g.fuel[k][on], mask[on])
            g.react[k][on] = np.maximum(g.react[k][on], mask[on])
            g.heat[k][on] = np.maximum(g.heat[k][on], 0.75 * mask[on])
            g.w[k][on] = np.maximum(g.w[k][on], out_speed)
        g.u += gust[n] * gusts * dt * np.linspace(0, 1, nz, dtype=np.float32)[:, None, None]
        g.step(dt, **gas)
        if n % sub == sub - 1 and n // sub >= warm:
            shots.append(g.photo(**look))
        if n % (sub * 10) == 0:
            print(name, n // sub, "vitesse max %.2f" % g.w.max(), "%.0f s" % (time.time() - start), flush=True)
    np.save(os.path.join(work, name + ".npy"), np.stack(shots))


def grid(nx, ny, dx):
    x = (np.arange(nx) + 0.5) * dx - nx * dx / 2
    y = (np.arange(ny) + 0.5) * dx - ny * dx / 2
    return np.meshgrid(y, x, indexing="ij")


def puff(work, fine):
    """Une bouffée de fumée noire, suivie dans sa montée : elle roule et s'étale en trois secondes."""
    start = time.time()
    rng = np.random.default_rng(23)
    n = int(round(128 * fine / 4)) * 4
    dx = 3.6 / n
    g = Gas(work, (n, n, n), dx, ground=False)
    z, y, x = np.meshgrid(*[(np.arange(n) + 0.5) * dx - 1.8] * 3, indexing="ij")
    r = np.sqrt(x * x + y * y + (z * 1.1) ** 2)
    lump = sum(a * gaussian_filter(rng.standard_normal((n, n, n)).astype(np.float32), s / dx) / 1.0 * (s / dx) ** 1.5 for s, a in ((0.20, 1.6), (0.10, 1.0), (0.05, 0.6)))
    lump /= lump.std()
    ball = np.clip((0.50 + 0.13 * lump - r) / 0.10, 0, 1).astype(np.float32)
    g.soot[:] = ball
    g.heat[:] = ball * np.clip(1.0 + 0.25 * lump, 0.4, 1.6)
    fps, sub, count = 21, 2, 66
    shots = []
    for k in range(count * sub):
        dt = 1.0 / fps / sub
        g.step(dt, lift=4.2, curl=2.6, curl_hot=1.0, rate=0.0, soot=0.0, cool=0.30, swell=0.0, drag=0.10)
        mean = float((g.soot * 0.5 * (g.w[1:] + g.w[:-1])).sum() / g.soot.sum())
        mid = float((g.soot * z).sum() / g.soot.sum())
        g.w -= mean + mid * 0.8                                # la caméra monte avec elle
        if k % sub == 0:
            shots.append(g.soot.copy())
        if k % (sub * 10) == 0:
            print("fumee", k // sub, "vitesse max %.2f" % g.w.max(), "%.0f s" % (time.time() - start), flush=True)
    np.save(os.path.join(work, "fumee.npy"), np.stack(shots).astype(np.float16))


def simulate(kind, work, fine):
    if kind == "grand":
        # compartiment moteur en feu : 1,1 m x 0,7 m de base, flammes de 2 m
        nx, ny, nz = int(144 * fine), int(96 * fine), int(192 * fine)
        dx = 3.2 / nz
        yy, xx = grid(nx, ny, dx)
        disc = np.clip(1.15 - np.sqrt((xx / 0.55) ** 2 + (yy / 0.34) ** 2), 0, 1)
        burn("grand", work, (nz, ny, nx), dx, disc, 0.07, 40, 80, 3, 25, 5, dict(shine=9.0, ember=1.6, dark=7.0),
             lift=14.0, curl=1.5, curl_hot=4.0, rate=1.25, soot=0.9, cool=2.6, swell=0.7, fade=0.9)
    elif kind == "frange":
        # flammes qui lèchent le bord d'une tôle : 1,3 m de large, 40 cm de haut
        nx, ny, nz = int(192 * fine), int(48 * fine), int(96 * fine)
        dx = 1.8 / nx
        yy, xx = grid(nx, ny, dx)
        disc = np.clip(1.05 - np.sqrt((xx / 0.66) ** 6 + (yy / 0.055) ** 2), 0, 1) * 0.72
        burn("frange", work, (nz, ny, nx), dx, disc, 0.045, 34, 80, 3, 30, 11, dict(shine=22.0, ember=3.0, dark=8.0),
             lift=11.0, curl=1.0, curl_hot=2.0, rate=2.6, soot=0.5, cool=4.0, swell=0.4, fade=2.0, depth=0.03, out_speed=0.3)
    else:
        puff(work, fine)


# ---------------------------------------------------------------------------
# Planches
# ---------------------------------------------------------------------------

GRID = 8                    # 8 x 8 images par planche


def loop(shots, count, mix):
    """Raccorde la fin au début : les dernières images fondent dans les premières."""
    out = shots[:count].copy()
    for i in range(mix):
        k = (i + 0.5) / mix
        out[i] = shots[count + i] * (1 - k) + shots[i] * k
    return out


def window(nz, nx, side, top, foot=0.045):
    """Efface doucement les bords : on ne doit jamais deviner le carré qui porte l'image."""
    x = (np.arange(nx) + 0.5) / nx
    z = (np.arange(nz) + 0.5) / nz
    s = np.clip(np.minimum(x, 1 - x) / side, 0, 1)
    t = np.clip((1 - z) / top, 0, 1)
    s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
    return t[:, None] * s[None, :] * np.clip((z / foot - 0.25) / 0.75, 0.0, 1.0)[:, None]


def tiles(frames):
    n, h, w, c = frames.shape
    sheet = np.zeros((GRID * h, GRID * w, c), np.float32)
    for k in range(GRID * GRID):
        i, j = divmod(k, GRID)
        sheet[i * h:(i + 1) * h, j * w:(j + 1) * w] = frames[k]
    return sheet


def flame_sheet(source, target, tile, metres, fps, side, top, bright, reach):
    """metres : taille réelle de la photo (largeur, hauteur). reach : plus grand mouvement gardé, en part de l'image."""
    shots = loop(np.load(source), GRID * GRID, 14)
    n, nz, nx, _ = shots.shape
    edge = window(nz, nx, side, top)
    light = shots[..., 0] * edge
    soot = (1 - shots[..., 2]) * edge ** 1.5
    move_x = shots[..., 3] / fps / metres[0]
    move_y = -shots[..., 4] / fps / metres[1]
    seen = np.clip(shots[..., 5] / 0.15, 0, 1)
    out = np.empty((n, tile[1], tile[0], 4), np.float32)
    for i in range(n):
        k = (tile[1] / nz, tile[0] / nx)
        size = lambda a, order=1: zoom(a, k, order=order)[::-1]
        # un rien de flou efface les mailles du calcul
        out[i, ..., 0] = np.sqrt(np.clip(size(gaussian_filter(1 - np.exp(-light[i] * bright), 0.6), 3), 0, 1))
        out[i, ..., 1] = np.clip(size(gaussian_filter(soot[i], 0.6), 3), 0, 1)
        # le mouvement déborde un peu de la flamme, pour que ses bords suivent aussi
        w = gaussian_filter(seen[i], 2) + 1e-4
        out[i, ..., 2] = np.clip(size(gaussian_filter(move_x[i] * seen[i], 2) / w) / reach, -1, 1) * 0.5 + 0.5
        out[i, ..., 3] = np.clip(size(gaussian_filter(move_y[i] * seen[i], 2) / w) / reach, -1, 1) * 0.5 + 0.5
    Image.fromarray((tiles(out) * 255 + 0.5).clip(0, 255).astype(np.uint8), "RGBA").save(target, optimize=True)
    print(os.path.basename(target), "mouvement :", float(np.abs(move_x * seen).max()), float(np.abs(move_y * seen).max()))


def smoke_sheets(source, target_a, target_b, tile, thick):
    """Fumée éclairée de six côtés : le jeu la mélange selon la place du soleil et des flammes."""
    vol = np.load(source, mmap_mode="r")
    n = vol.shape[1]
    axis = (np.arange(n) + 0.5) / n - 0.5
    # cadrage : la bouffée remplit toujours l'image, même quand elle grossit
    size = []
    for v in vol:
        v = v.astype(np.float32)
        m = v.sum()
        px, pz = v.sum((0, 1)) / m, v.sum((1, 2)) / m
        cx, cz = (px * axis).sum(), (pz * axis).sum()
        size.append((cx, cz, np.sqrt((px * (axis - cx) ** 2).sum()), np.sqrt((pz * (axis - cz) ** 2).sum())))
    size = np.array(size)
    t = np.arange(len(size))
    fit = np.stack([np.polyval(np.polyfit(t, size[:, i], 4), t) for i in range(4)], 1)
    a_all, b_all = [], []
    for i in range(GRID * GRID):
        v = np.asarray(vol[i], np.float32)
        half = min(0.5, max(fit[i, 2], fit[i, 3]) * 2.55)
        step = 1.0 / n
        s = v * thick * (3.6 / n)
        shade = lambda axis_, flip: np.exp(-0.62 * (np.flip(np.cumsum(np.flip(s, axis_), axis_), axis_) if flip else np.cumsum(s, axis_)))
        eye = np.cumsum(s, 1)
        seen = np.exp(-(eye - s * 0.5)) * (1 - np.exp(-s))
        alpha = 1 - np.exp(-eye[:, -1])
        view = [(seen * shade(2, True)).sum(1), (seen * shade(2, False)).sum(1), (seen * shade(0, True)).sum(1), (seen * shade(0, False)).sum(1),
                (seen * shade(1, False)).sum(1), (seen * shade(1, True)).sum(1)]
        # droite, gauche, haut, bas, devant (vers l'œil), derrière
        g = (np.arange(tile) + 0.5) / tile * 2 - 1
        zz, xx = np.meshgrid(((fit[i, 1] - g * half) + 0.5) / step - 0.5, ((fit[i, 0] + g * half) + 0.5) / step - 0.5, indexing="ij")
        pick = lambda m: map_coordinates(m, [zz, xx], order=1, mode="constant")
        al = pick(alpha)
        r = np.hypot(*np.meshgrid(g, g))
        al = al * np.clip((1.0 - r) / 0.16, 0, 1)
        parts = [np.clip(pick(m) / np.maximum(pick(alpha), 1e-3), 0, 1) for m in view]
        far = 1 - np.clip(al * 6, 0, 1)                     # hors de la fumée, une teinte moyenne : pas de liseré au bord
        parts = [np.sqrt(p * (1 - far) + far * (p * (1 - far)).sum() / max(1e-3, (1 - far).sum())) for p in parts]
        a_all.append(np.stack(parts[:4], -1))
        b_all.append(np.stack([parts[4], parts[5], np.clip(1 - np.exp(-pick(eye[:, -1]) * 0.25), 0, 1), al], -1))
    for data, target in ((a_all, target_a), (b_all, target_b)):
        Image.fromarray((np.clip(tiles(np.stack(data)), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(target, optimize=True)
        print(os.path.basename(target))


if __name__ == "__main__":
    if sys.argv[1] == "simule":
        simulate(sys.argv[2], sys.argv[3], float(sys.argv[4]) if len(sys.argv) > 4 else 1.0)
    else:
        work, target = sys.argv[2], sys.argv[3]
        which = sys.argv[4:] or ["grand", "frange", "fumee"]
        if "grand" in which:
            flame_sheet(f"{work}/grand.npy", f"{target}/feu_grand.png", (192, 256), (2.4, 3.2), 25, 0.16, 0.22, 0.42, 0.14)
        if "frange" in which:
            flame_sheet(f"{work}/frange.npy", f"{target}/feu_frange.png", (256, 128), (1.8, 0.9), 30, 0.10, 0.20, 0.42, 0.14)
        if "fumee" in which:
            smoke_sheets(f"{work}/fumee.npy", f"{target}/feu_fumee_a.png", f"{target}/feu_fumee_b.png", 160, 9.0)
