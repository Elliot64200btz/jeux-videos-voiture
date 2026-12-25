"""Peau, yeux, cheveux et tissus des personnages : ce que MakeHuman ne fournit pas.

- relief de la peau (pores, sillons, rides, plis des lèvres) calculé sur la vraie surface du visage ;
- rougeurs, taches et grains de beauté qui rompent l'uniformité du teint ;
- ombres logées sous les paupières, les narines, les oreilles ;
- sens des mèches de cheveux, pour des reflets qui suivent la coiffure ;
- trames de vrais tissus (Poly Haven, CC0).
"""
import math

import numpy as np
from PIL import Image, ImageFilter
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial import cKDTree


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def raster(points, faces, uvs, width, height, extra=None, keep=None):
    """Position dans l'espace de chaque point de la texture. « uvs » : par face, coordonnées en pixels."""
    pos = np.zeros((height, width, 3), np.float32)
    seen = np.zeros((height, width), bool)
    more = np.zeros((height, width, extra.shape[1]), np.float32) if extra is not None else None
    for face, pt in zip(faces, uvs):
        if keep is not None and not keep(face):
            continue
        for k in range(1, len(pt) - 1):
            tri = (0, k, k + 1)
            (ax, ay), (bx, by), (cx, cy) = (pt[t] for t in tri)
            det = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(det) < 1e-9:
                continue
            x0, x1 = int(max(0, min(ax, bx, cx) - 1)), int(min(width - 1, max(ax, bx, cx) + 1))
            y0, y1 = int(max(0, min(ay, by, cy) - 1)), int(min(height - 1, max(ay, by, cy) + 1))
            if x1 < x0 or y1 < y0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            w0 = ((by - cy) * (gx - cx) + (cx - bx) * (gy - cy)) / det
            w1 = ((cy - ay) * (gx - cx) + (ax - cx) * (gy - cy)) / det
            w2 = 1.0 - w0 - w1
            inside = (w0 > -0.03) & (w1 > -0.03) & (w2 > -0.03)
            ids = [face[t] for t in tri]
            p3 = w0[..., None] * points[ids[0]] + w1[..., None] * points[ids[1]] + w2[..., None] * points[ids[2]]
            pos[y0:y1 + 1, x0:x1 + 1][inside] = p3[inside]
            if more is not None:
                e = w0[..., None] * extra[ids[0]] + w1[..., None] * extra[ids[1]] + w2[..., None] * extra[ids[2]]
                more[y0:y1 + 1, x0:x1 + 1][inside] = e[inside]
            seen[y0:y1 + 1, x0:x1 + 1] |= inside
    return pos, seen, more


def lattice(p, scale, seed):
    """Bruit régulier en volume, entre 0 et 1 (pas de couture entre deux morceaux de texture)."""
    n = 48
    grid = np.random.default_rng(seed).random((n, n, n)).astype(np.float32)
    q = (p / scale) % n
    return map_coordinates(grid, [q[..., 0].ravel(), q[..., 1].ravel(), q[..., 2].ravel()], order=1, mode="grid-wrap").reshape(p.shape[:-1])


def fractal(p, scale, seed, octaves=4):
    out, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * lattice(p, scale / 2 ** o, seed + o)
        total += amp
        amp *= 0.55
    return out / total


def lip_mask(pos, marks, grow=0.0004):
    """Contour des lèvres suivi point par point : 1 dedans, 0 dehors."""
    X, Y, Z = np.abs(pos[..., 0]), pos[..., 1], pos[..., 2]
    lip = marks["lips"]
    ax = np.abs(lip[:, 0])
    half = float(ax.max())
    at = np.linspace(0, half, 10)
    near = [np.abs(ax - a) <= max(half / 9, np.abs(ax - a).min() + 1e-6) for a in at]
    top = np.interp(X, at, [lip[n, 2].max() for n in near]) + grow
    low = np.interp(X, at, [lip[n, 2].min() for n in near]) - grow
    return smooth(-0.0007, 0.0007, np.minimum(top - Z, Z - low)) * (1 - smooth(half, half + 0.0016, X)) * (Y < lip[:, 1].min() + 0.030)


def face_zones(pos, marks):
    """Zones du visage : nez, joues, front, lèvres, oreilles, contour des yeux, menton, cou."""
    X, Y, Z = np.abs(pos[..., 0]), pos[..., 1], pos[..., 2]
    eye, nose, chin, lip = marks["eye_l"], marks["nose"], marks["chin"], marks["lips"]
    blob = lambda c, r: np.exp(-(((X - abs(c[0])) / r[0]) ** 2 + ((Y - c[1]) / r[1]) ** 2 + ((Z - c[2]) / r[2]) ** 2))
    lo, hi, mid = lip.min(0), lip.max(0), lip.mean(0)
    half, tall = (hi[0] - lo[0]) / 2, (hi[2] - lo[2]) / 2
    z = {}
    z["nez"] = np.maximum(blob(nose, (0.019, 0.022, 0.017)), blob((0.0, nose[1] + 0.012, (nose[2] + eye[2]) / 2), (0.013, 0.020, 0.026)))
    z["joues"] = blob((eye[0] + 0.012, eye[1] + 0.006, eye[2] - 0.036), (0.021, 0.034, 0.021))
    z["front"] = smooth(eye[2] + 0.026, eye[2] + 0.040, Z) * (1 - smooth(eye[2] + 0.088, eye[2] + 0.105, Z)) * (1 - smooth(eye[1] + 0.055, eye[1] + 0.085, Y))
    z["levres"] = lip_mask(pos, marks, -0.0018)
    z["yeux"] = blob((eye[0], eye[1] - 0.012, eye[2]), (0.022, 0.030, 0.013))
    z["cernes"] = blob((eye[0] - 0.002, eye[1] - 0.012, eye[2] - 0.015), (0.015, 0.024, 0.0075))
    ear = marks["ear"]
    ear_c = ear[ear[:, 0] > 0].mean(0)
    z["oreilles"] = blob(ear_c, (0.013, 0.021, 0.032))
    z["menton"] = blob((0.0, chin[1] - 0.004, chin[2] + 0.012), (0.020, 0.026, 0.017))
    z["cou"] = 1 - smooth(chin[2] - 0.022, chin[2] - 0.004, Z)
    side = blob((0.0085, nose[1] + 0.012, nose[2] - 0.004), (0.006, 0.012, 0.007))
    z["ailes"] = side
    return z


def relief(pos, seen, scalp, marks, shade, stage, seed=3):
    """Relief de la tête en millimètres, puis pente (rouge, vert) et creux (bleu).
    « shade » : clarté de la peau photographiée, dont les ombres fines donnent les rides."""
    h, w = seen.shape
    zones = face_zones(pos, marks)
    rng = np.random.default_rng(seed)
    pts = pos[seen]
    # un pore tous les 1,1 mm environ ; entre eux, de minuscules sillons
    step = np.linalg.norm(np.diff(pos, axis=1), axis=2)
    texel = float(np.median(step[seen[:, 1:] & seen[:, :-1] & (step > 1e-6)]))
    spacing = 0.00105
    count = int(len(pts) * (texel / spacing) ** 2)
    seeds = pts[rng.choice(len(pts), min(count, len(pts)), replace=False)] + rng.normal(0, texel * 0.4, (min(count, len(pts)), 3))
    d, _ = cKDTree(seeds).query(pts, k=2, workers=4)
    f1, f2 = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32)
    f1[seen], f2[seen] = d[:, 0], d[:, 1]
    pore_depth = 0.012 + 0.075 * zones["nez"] + 0.052 * zones["joues"] + 0.022 * zones["front"] + 0.030 * zones["menton"]
    pore_depth = pore_depth * (1 - zones["levres"]) * (1 - 0.8 * zones["yeux"]) * (0.45 + 1.1 * fractal(pos, 0.006, 41, 2)) * (1.0 + 0.25 * stage)
    pores = -pore_depth * np.exp(-(f1 / 0.00034) ** 2)
    furrow = -0.016 * (1 + 0.45 * stage) * np.exp(-((f2 - f1) / 0.00016) ** 2) * (1 - 0.8 * zones["levres"])
    bumps = 0.020 * (fractal(pos, 0.0042, 11, 3) - 0.5) + 0.05 * (fractal(pos, 0.011, 17, 2) - 0.5) * (0.4 + 0.4 * stage)
    # lèvres : plis verticaux
    lines = fractal(pos * np.array([1.0, 0.16, 0.16], np.float32), 0.0016, 23, 2)
    lips = -0.16 * np.clip((lines - 0.42) * 3.0, 0, 1) * zones["levres"]
    # rides : les ombres fines de la photo
    soft = gaussian_filter(shade, 1.7) - gaussian_filter(shade, 10.0)
    soft = np.sign(soft) * np.maximum(np.abs(soft) - 0.004, 0)                    # le grain de la photo n'est pas une ride
    wrinkles = np.clip(soft * 5.5, -0.42, 0.22) * (1 - 0.92 * smooth(0.10, 0.5, scalp)) * (0.40, 0.68, 0.82)[stage] * (1 - 0.6 * zones["levres"])
    height = (pores + furrow + bumps + lips + wrinkles) * seen
    height = gaussian_filter(height, 0.45)
    mm = max(texel * 1000.0, 1e-3)
    gy, gx = np.gradient(height, mm)
    slope = lambda g: np.clip(0.5 - g * 0.5 / 0.75, 0, 1)
    hollow = np.clip(1.0 + pores * 5.0 + lips * 1.6 + np.minimum(wrinkles, 0) * 1.5 + furrow * 3.0, 0, 1)
    out = np.dstack([slope(gx), 1.0 - slope(gy), hollow])
    out[~seen] = (0.5, 0.5, 1.0)
    return (out * 255 + 0.5).astype(np.uint8), zones


def speckle(pos):
    """Bruits du teint, calculés une fois pour toutes les carnations."""
    veins = np.exp(-((fractal(pos, 0.0060, 31, 3) - 0.5) / 0.018) ** 2)
    return fractal(pos, 0.011, 5, 4) - 0.5, fractal(pos, 0.0032, 9, 3) - 0.5, veins


def complexion(img, pos, seen, zones, gender, stage, scalp, noises):
    """Teint : le sang affleure sur le nez, les joues et les oreilles ; le reste est moucheté, jamais uni."""
    a = np.asarray(img, np.float32) / 255.0
    lum = a.mean(axis=2, keepdims=True)
    fair = np.clip((float(lum[seen].mean()) - 0.25) / 0.45, 0.15, 1.0)          # la rougeur se voit surtout sur les peaux claires
    mottle, fine, veins = noises
    blood = 0.50 * zones["nez"] + 0.46 * zones["joues"] + 0.75 * zones["oreilles"] + 0.30 * zones["menton"] + 0.5 * zones["ailes"]
    blood = blood * (0.55 + 1.3 * (mottle + 0.5)) + 0.30 * mottle + 0.12 * fine + 0.18 * veins * (zones["joues"] + zones["ailes"]) * (0.5 + 0.5 * stage)
    blood = blood * (1 - 0.7 * smooth(0.2, 0.8, scalp)) * fair
    a = a * (1.0 + blood[..., None] * np.array([0.030, -0.115, -0.105], np.float32))
    a = a * (1.0 + (0.055 * mottle + 0.040 * fine)[..., None])
    rings = zones["cernes"] * (0.10 + 0.05 * stage)
    a = a * (1 - rings[..., None] * np.array([0.75, 1.0, 0.80], np.float32))
    a = a * (1 - (0.05 * zones["yeux"])[..., None])
    lips = zones["levres"][..., None]
    rosy = np.array([0.97, 0.90, 0.92], np.float32) if gender == "male" else np.array([1.0, 0.86, 0.90], np.float32)
    a = a * (1 - lips) + (a * rosy * (1.0 + 0.10 * fine[..., None])) * lips
    # grains de beauté et taches de soleil
    rng = np.random.default_rng(12 + stage + (50 if gender == "male" else 0))
    where = np.argwhere(seen & (scalp < 0.05) & (zones["levres"] < 0.05) & (zones["yeux"] < 0.3))
    for k in range((7, 10, 16)[stage]):
        y, x = where[rng.integers(len(where))]
        r = rng.uniform(0.0006, 0.0013) if k < 7 else rng.uniform(0.0015, 0.0032)
        strong = rng.uniform(0.35, 0.72) if k < 7 else rng.uniform(0.10, 0.20)
        box = (slice(max(0, y - 14), y + 15), slice(max(0, x - 14), x + 15))
        d = np.linalg.norm(pos[box] - pos[y, x], axis=2)
        spot = np.where(seen[box], np.exp(-(d / r) ** 4), 0)[..., None] * strong
        a[box] = a[box] * (1 - spot * np.array([0.72, 0.86, 0.92], np.float32))
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))


def occlusion(points, normals, tree, which, rays=40, reach=0.055, lift=0.0006):
    """Part de ciel vue par chaque point : creux des yeux, narines, oreilles, dessous du menton."""
    from mathutils import Vector
    golden = math.pi * (3 - math.sqrt(5))
    local = []
    for i in range(rays):
        r = math.sqrt((i + 0.5) / rays)
        a = i * golden
        local.append((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - r * r))))
    out = np.ones(len(points), np.float32)
    for i in which:
        n = Vector(normals[i])
        t = n.orthogonal().normalized()
        b = n.cross(t)
        o = Vector(points[i]) + n * lift
        free = 0.0
        for x, y, z in local:
            hit = tree.ray_cast(o, t * x + b * y + n * z, reach)
            free += 1.0 if hit[0] is None else min(1.0, hit[3] / reach) ** 0.8
        out[i] = free / rays
    return out


def combed(angle, strength, seed=4, steps=15):
    """Fils tirés dans le sens des mèches : un bruit étalé le long de chaque direction."""
    h, w = angle.shape
    noise = np.random.default_rng(seed).random((h, w)).astype(np.float32)
    noise = noise * 0.75 + gaussian_filter(noise, 0.9) * 1.6 - 0.65
    dx, dy = np.cos(angle), np.sin(angle)
    y0, x0 = np.mgrid[0:h, 0:w].astype(np.float32)
    total, count = noise.copy(), 1
    for way in (1, -1):
        x, y = x0.copy(), y0.copy()
        px, py = dx * way, dy * way
        for _ in range(steps):
            x += px * 1.4
            y += py * 1.4
            xi, yi = np.clip(x, 0, w - 1).astype(np.int32), np.clip(y, 0, h - 1).astype(np.int32)
            nx, ny = dx[yi, xi], dy[yi, xi]
            flip = np.where(nx * px + ny * py < 0, -1, 1)                      # le sens d'une mèche n'a pas de signe
            px, py = nx * flip, ny * flip
            total += noise[yi, xi]
            count += 1
    out = total / count
    return (out - out.mean()) / (out.std() * 3.2) * strength


def strands(img, size):
    """Cheveux : clarté (rouge), sens des mèches (vert, bleu), épaisseur (alpha)."""
    img = img.convert("RGBA")
    if img.width != size:
        img = img.resize((size, size), Image.LANCZOS)
    a = np.asarray(img, np.float32) / 255.0
    alpha = a[..., 3]
    lum = a[..., :3].mean(axis=2)
    solid = np.clip(alpha, 0.0, 1.0)
    base = gaussian_filter(lum * solid, 9) / np.maximum(gaussian_filter(solid, 9), 1e-3)     # reflets peints : on les gomme
    detail = np.where(solid > 0.02, lum - base, 0)
    spread = np.sqrt(gaussian_filter(detail ** 2, 30) / np.maximum(gaussian_filter(solid, 30), 1e-3)) + 0.012
    flat = np.clip(0.58 + 0.15 * detail / spread, 0.08, 1.0)
    flat = flat * (0.90 + 0.25 * np.clip(base / max(float(np.median(base[solid > 0.5])), 1e-3) - 1.0, -0.5, 0.5))
    g = gaussian_filter(detail, 0.8)
    gy, gx = np.gradient(g)
    s = max(3.0, size / 220.0)
    jxx, jyy, jxy = gaussian_filter(gx * gx, s), gaussian_filter(gy * gy, s), gaussian_filter(gx * gy, s)
    # la mèche est perpendiculaire à la variation de clarté
    c2, s2 = -(jxx - jyy), -2 * jxy
    # longueur du vecteur = régularité des mèches : proche de zéro dans des cheveux crépus
    norm = jxx + jyy + 1e-7
    c2, s2 = np.clip(c2 / norm * 1.5, -1, 1), np.clip(s2 / norm * 1.5, -1, 1)
    calm = lambda x: gaussian_filter(x, s * 1.6)
    flow = 0.5 * np.arctan2(calm(s2), calm(c2))
    sleek = np.clip(np.hypot(calm(c2), calm(s2)) * 1.6, 0, 1)
    flat = np.clip(0.55 + (flat - 0.55) * 0.55 + combed(flow, 0.34) * (0.25 + 0.75 * sleek), 0.05, 1.0)
    out = np.dstack([flat, c2 * 0.5 + 0.5, s2 * 0.5 + 0.5, alpha])
    # la couleur déborde sous les bords transparents, sinon un liseré clair apparaît
    k = alpha > 0.35
    fill = gaussian_filter(np.where(k[..., None], out[..., :3], 0), (6, 6, 0)) / np.maximum(gaussian_filter(k.astype(np.float32), 6), 1e-3)[..., None]
    out[..., :3] = np.where(k[..., None], out[..., :3], np.where(fill > 0.01, fill, 0.5))
    return Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def weave(folder, name, out, contrast=1.0):
    """Trame d'un vrai tissu : pente (rouge, vert), clarté des fils (bleu)."""
    nor = np.asarray(Image.open(f"{folder}/{name}_nor_gl.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32) / 255.0
    dif = np.asarray(Image.open(f"{folder}/{name}_Diffuse.jpg").convert("L").resize((1024, 1024), Image.LANCZOS), np.float32) / 255.0
    wrap = lambda x, s: gaussian_filter(x, s, mode="wrap")
    fine = dif - wrap(dif, 14)
    fine = fine / (fine.std() * 6.5) * contrast
    rg = nor[..., :2] - 0.5
    rg = rg - np.dstack([wrap(rg[..., 0], 20), wrap(rg[..., 1], 20)])
    rg = rg / (np.abs(rg).std() * 8.0) * contrast
    img = np.dstack([0.5 + rg[..., 0], 0.5 + rg[..., 1], 0.5 + fine])
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(out, quality=88, subsampling=0)


def micro(out, size=512):
    """Grain répétable de la peau vue de très près : losanges, sillons croisés, petits pores."""
    rng = np.random.default_rng(8)
    n = 1500
    p = rng.random((n, 2)) * size
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    all_p = np.concatenate([p + np.array([i, j]) * size for i in (-1, 0, 1) for j in (-1, 0, 1)])
    d, _ = cKDTree(all_p).query(np.stack([x.ravel(), y.ravel()], 1), k=2, workers=4)
    f1, f2 = d[:, 0].reshape(size, size), d[:, 1].reshape(size, size)
    cell = size / math.sqrt(n)
    hgt = np.minimum((f2 - f1) / (cell * 0.55), 1.0) ** 0.7
    hgt = hgt + 0.25 * gaussian_filter(rng.random((size, size)), 1.2, mode="wrap") * 4
    hgt = gaussian_filter(hgt, 0.9, mode="wrap")
    gx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    gy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5
    k = 0.16 / max(np.abs(gx).std(), 1e-6)
    img = np.dstack([0.5 - gx * k, 0.5 + gy * k, (hgt - hgt.min()) / (hgt.max() - hgt.min())])
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(out, quality=90, subsampling=0)
