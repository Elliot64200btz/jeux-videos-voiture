"""Matières des maisons et des trottoirs : vingt couches rangées en 4 x 5, lues par projet/scripts/world/house.gdshader.

Photos CC0 de Poly Haven ramenées à une teinte neutre quand la maison choisit sa couleur, plus une planche de
menuiseries dessinée ici (volets, portes, porte de grange, volet roulant, plaques de numéros).
Sorties : assets/facades/matieres_diff.jpg (couleur, recoins assombris) et matieres_nor.jpg (relief x, relief y, rugosité).
Usage : python3 facades.py <dossier des textures Poly Haven> <projet>
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

SRC, PROJECT = sys.argv[1], sys.argv[2]
N = 1024
rng = np.random.default_rng(12)


def load(name, kind):
    im = Image.open(f"{SRC}/{name}_{kind}.jpg").convert("RGB")
    if im.size != (N, N):
        im = im.resize((N, N), Image.LANCZOS)
    return np.asarray(im).astype(np.float32) / 255.0


def lin(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def srgb(a):
    a = np.clip(a, 0.0, 1.0)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def photo(name, neutral=0.0, level=None, grey=0.0, gain=1.0, contrast=1.0, crop=None, ao=0.7):
    """neutral : part de la teinte moyenne retirée ; level : clarté moyenne voulue ; grey : décoloration."""
    d, n = lin(load(name, "diff")), load(name, "nor_gl")
    r, o = load(name, "rough")[..., 0], load(name, "ao")[..., 0]
    if crop:
        def cut(a):
            h = a.shape[0]
            part = a[int(crop * h):]
            return ndi.zoom(part, (h / part.shape[0],) + (1,) * (a.ndim - 1), order=1)[:N]
        d, n, r, o = cut(d), cut(n), cut(r), cut(o)
    mean = d.mean((0, 1))
    lum = mean @ np.array([0.2126, 0.7152, 0.0722])
    if neutral:
        d = d * (1 - neutral) + d / mean * lum * neutral
    if grey:
        g = (d @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
        d = d * (1 - grey) + g * grey
    if level:
        d = d * (level / lum)
    d = d * gain
    if contrast != 1.0:
        m = d.mean((0, 1))
        d = np.clip(m + (d - m) * contrast, 0, None)
    d = d * (1 - ao + ao * o[..., None])
    return d, n[..., 0], n[..., 1], r


# --- Menuiseries dessinées ---------------------------------------------------------------------------

class Sheet:
    def __init__(self):
        self.h = np.zeros((N, N), np.float32)              # relief, en millimètres
        self.c = np.full((N, N, 3), 0.72, np.float32)
        self.r = np.full((N, N), 0.55, np.float32)

    def area(self, x, y, w, h):
        return (slice(int(round(y)), int(round(y + h))), slice(int(round(x)), int(round(x + w))))


def grain(h, w, along=1, seed=0):
    g = np.random.default_rng(seed)
    a = g.normal(size=(h, w)).astype(np.float32)
    a = ndi.gaussian_filter(a, (14, 0.7) if along else (0.7, 14), mode="wrap")
    b = ndi.gaussian_filter(g.normal(size=(h, w)).astype(np.float32), (40, 5) if along else (5, 40), mode="wrap")
    return a / a.std() * 0.6 + b / b.std() * 0.4


class Piece:
    """Une menuiserie de w x h mètres peinte dans un rectangle de la planche."""
    def __init__(self, sheet, x, y, pw, ph, w, h, seed):
        self.s, self.a, self.pw, self.ph, self.w, self.hh = sheet, sheet.area(x, y, pw, ph), pw, ph, w, h
        yy, xx = np.mgrid[0:ph, 0:pw]
        self.x = (xx + 0.5) / pw * w                        # mètres depuis la gauche
        self.y = (ph - yy - 0.5) / ph * h                   # mètres depuis le bas
        self.z = np.zeros((ph, pw), np.float32)
        self.col = np.full((ph, pw, 3), 0.74, np.float32)
        self.rough = np.full((ph, pw), 0.52, np.float32)
        self.g = grain(ph, pw, 1, seed)
        self.g2 = grain(ph, pw, 0, seed + 50)
        self.seed = seed

    def mask(self, x0, x1, y0, y1):
        return (self.x >= x0) & (self.x < x1) & (self.y >= y0) & (self.y < y1)

    def slab(self, x0, x1, y0, y1, top, bevel=0.004, base=None):
        """Pièce de bois à arêtes adoucies, posée au niveau top (mm)."""
        m = self.mask(x0, x1, y0, y1)
        d = np.minimum(np.minimum(self.x - x0, x1 - self.x), np.minimum(self.y - y0, y1 - self.y))
        z = top - 5.0 * np.clip(1 - d / bevel, 0, 1) ** 2
        self.z[m] = z[m]
        return m

    def panel(self, x0, x1, y0, y1, frame, depth=14.0, raised=8.0):
        """Panneau mouluré en creux avec sa table saillante."""
        d = np.minimum(np.minimum(self.x - x0, x1 - self.x), np.minimum(self.y - y0, y1 - self.y))
        m = d >= 0
        prof = np.interp(d, [0, 0.008, 0.016, 0.024, 0.05, 0.075], [0, -depth * 0.55, -depth * 0.35, -depth, -depth, -depth + raised])
        self.z[m] = frame + prof[m]

    def wood(self, strength=0.6):
        self.z += self.g * 0.12 * strength

    def paint(self, wear=0.5):
        """Peinture écaillée sur les arêtes et délavée : la clarté sert de multiplicateur à la couleur de la maison."""
        edge = np.abs(self.z - ndi.gaussian_filter(self.z, 2.2))
        patch = ndi.gaussian_filter(np.random.default_rng(self.seed + 9).normal(size=self.z.shape), 7)
        patch = patch / patch.std()
        chip = np.clip((edge * 0.35 + self.g * 0.35 + patch * 0.55 - (2.1 - wear)) * 1.6, 0, 1)
        self.col *= (1 + 0.05 * self.g[..., None] + 0.05 * patch[..., None])
        bare = np.array([0.44, 0.36, 0.27]) * (1 + 0.16 * self.g[..., None])
        self.col = self.col * (1 - chip[..., None]) + bare * chip[..., None]
        self.rough = np.where(chip > 0.3, 0.85, self.rough + 0.05 * patch)
        self.z -= chip * 0.5
        low = np.clip(1 - self.y / 0.30, 0, 1)
        self.col *= 1 - 0.35 * low[..., None] * (0.7 + 0.3 * np.clip(patch, -1, 1)[..., None])

    def iron(self, m, top):
        self.z[m] = top
        self.col[m] = np.array([0.035, 0.032, 0.030])
        self.rough[m] = 0.6

    def glass(self, m, level=-18.0):
        self.z[m] = level
        self.col[m] = np.array([0.020, 0.024, 0.027])
        self.rough[m] = 0.06

    def done(self):
        self.s.h[self.a], self.s.c[self.a], self.s.r[self.a] = self.z, self.col, self.rough


def louvre(sheet, x, y, seed, half):
    p = Piece(sheet, x, y, 160, 512, 0.5, 1.5, seed)
    p.slab(0, 0.5, 0, 1.5, 0)
    blocks = [(0.055, 0.70, not half), (0.76, 1.435, True)]
    for y0, y1, slats in blocks:
        if slats:
            m = p.mask(0.055, 0.445, y0, y1)
            f = ((p.y - y0) / 0.044) % 1.0
            side = np.minimum(p.x - 0.055, 0.445 - p.x)
            z = -20 + 18 * (1 - f)                          # chaque lame penche vers le bas et vers l'avant
            z = np.where(f > 0.86, -24, z)
            p.z[m] = z[m]
            shade = np.interp(f, [0, 0.10, 0.55, 0.86, 0.90, 1], [1.02, 1.0, 0.86, 0.60, 0.20, 0.25])
            shade *= np.interp(side, [0, 0.012], [0.55, 1.0])
            p.col[m] *= shade[m][:, None]
        else:
            p.panel(0.055, 0.445, y0, y1, 0)
    p.wood()
    p.paint(0.55)
    p.done()


def plank(sheet, x, y, seed):
    p = Piece(sheet, x, y, 160, 512, 0.5, 1.5, seed)
    f = (p.x / 0.1) % 1.0
    groove = np.minimum(f, 1 - f) * 0.1
    p.z[:] = -4.0 * np.clip(1 - groove / 0.006, 0, 1)
    p.col *= (1 - 0.6 * np.clip(1 - groove / 0.004, 0, 1))[..., None]
    p.col *= (0.93 + 0.12 * np.random.default_rng(seed).random(6))[np.minimum((p.x / 0.1).astype(int), 5)][..., None]
    t = (p.y - 0.33) / 0.80
    brace = (np.abs(p.x - (0.06 + 0.38 * t)) < 0.052) & (t > 0) & (t < 1)
    p.z[brace] = 20
    for yy in (0.27, 1.19):
        p.slab(0.015, 0.485, yy - 0.05, yy + 0.05, 22)
    for yy in (0.27, 1.19):
        p.iron((np.abs(p.y - yy) < 0.017) & (p.x < 0.40), 26)
    p.wood(1.0)
    p.paint(0.75)
    p.done()


def door_panels(sheet, x, y, seed):
    p = Piece(sheet, x, y, 256, 512, 1.0, 2.2, seed)
    p.slab(0, 1, 0, 2.2, 0)
    for x0, x1 in ((0.10, 0.47), (0.53, 0.90)):
        p.panel(x0, x1, 0.18, 0.72, 0)
        p.panel(x0, x1, 0.84, 1.26, 0)
        m = p.mask(x0, x1, 1.38, 2.08)
        p.glass(m)
        d = np.minimum(np.minimum(p.x - x0, x1 - p.x), np.minimum(p.y - 1.38, 2.08 - p.y))
        p.z[m & (d < 0.02)] = -6
        p.col[m & (d < 0.02)] = 0.62
        cx = (x0 + x1) / 2
        for k in (-0.11, 0, 0.11):                          # grille en fer forgé
            p.iron(m & (np.abs(p.x - cx - k) < 0.007), 6)
        for yy in (1.55, 1.90):
            p.iron(m & (np.abs(np.hypot(p.x - cx, p.y - yy) - 0.075) < 0.006), 6)
    p.iron(np.hypot(p.x - 0.92, p.y - 1.03) < 0.028, 40)
    p.iron(p.mask(0.36, 0.64, 1.30, 1.345), 5)
    p.wood()
    p.paint(0.45)
    p.done()


def door_planks(sheet, x, y, seed):
    p = Piece(sheet, x, y, 256, 512, 1.0, 2.2, seed)
    f = (p.x / 0.125) % 1.0
    groove = np.minimum(f, 1 - f) * 0.125
    p.z[:] = -6 * np.clip(1 - groove / 0.008, 0, 1)
    p.col[:] = np.array([0.60, 0.50, 0.40])
    p.col *= (1 - 0.6 * np.clip(1 - groove / 0.005, 0, 1))[..., None]
    p.col *= (0.85 + 0.3 * np.random.default_rng(seed).random(9))[np.minimum((p.x / 0.125).astype(int), 8)][..., None]
    p.slab(0, 1, 0.0, 0.16, 14)
    m = p.mask(0.36, 0.64, 1.45, 1.85)
    p.slab(0.32, 0.68, 1.41, 1.89, 12)
    p.glass(m)
    for k in (-0.05, 0.05):
        p.iron(m & (np.abs(p.x - 0.5 - k) < 0.008), 8)
    p.iron(m & (np.abs(p.y - 1.65) < 0.008), 8)
    for yy in (0.36, 1.98):
        p.iron((np.abs(p.y - yy) < 0.024 * (1 - 0.5 * p.x)) & (p.x < 0.72), 8)
    p.iron(np.abs(np.hypot(p.x - 0.90, p.y - 1.02) - 0.035) < 0.010, 26)
    for yy in (0.36, 1.98):
        for xx in np.arange(0.06, 0.7, 0.125):
            p.z[np.hypot(p.x - xx, p.y - yy) < 0.012] = 13
    p.wood(1.6)
    p.paint(0.9)
    p.done()


def door_double(sheet, x, y, seed):
    p = Piece(sheet, x, y, 320, 512, 1.5, 2.4, seed)
    p.slab(0, 1.5, 0, 2.4, 0)
    for s in (0, 1):
        x0 = 0.09 + 0.75 * s
        x1 = x0 + 0.57
        p.panel(x0, x1, 0.20, 0.62, 0, 18, 12)
        p.panel(x0, x1, 0.72, 0.98, 0, 18, 12)
        p.panel(x0, x1, 1.08, 1.92, 0, 18, 12)
        p.panel(x0, x1, 2.02, 2.28, 0, 18, 12)
    m = np.abs(p.x - 0.75) < 0.035
    p.z[m] = 16
    p.z[np.abs(np.abs(p.x - 0.75) - 0.037) < 0.004] = -14
    p.iron(np.abs(np.hypot(p.x - 0.52, p.y - 1.03) - 0.045) < 0.012, 24)
    p.iron(np.hypot(p.x - 0.84, p.y - 1.03) < 0.030, 40)
    p.wood()
    p.paint(0.35)
    p.done()


def door_glazed(sheet, x, y, seed):
    p = Piece(sheet, x, y, 192, 512, 0.9, 2.2, seed)
    p.slab(0, 0.9, 0, 2.2, 0)
    p.panel(0.11, 0.79, 0.16, 0.74, 0)
    m = p.mask(0.11, 0.79, 0.86, 2.08)
    p.glass(m)
    p.iron(p.mask(0.80, 0.84, 0.95, 1.12), 20)
    p.wood()
    p.paint(0.4)
    p.done()


def barn(sheet, x, y, seed):
    p = Piece(sheet, x, y, 352, 512, 2.6, 2.5, seed)
    f = (p.x / 0.16) % 1.0
    groove = np.minimum(f, 1 - f) * 0.16
    p.z[:] = -7 * np.clip(1 - groove / 0.01, 0, 1)
    p.col *= (1 - 0.7 * np.clip(1 - groove / 0.007, 0, 1))[..., None]
    p.col *= (0.82 + 0.3 * np.random.default_rng(seed).random(18))[np.minimum((p.x / 0.16).astype(int), 17)][..., None]
    for s in (0, 1):
        x0, x1 = 0.02 + 1.3 * s, 1.28 + 1.3 * s
        for y0, y1 in ((0.10, 0.26), (1.15, 1.31), (2.22, 2.38)):
            p.slab(x0, x1, y0, y1, 24, 0.008)
        for yy in (0.18, 2.30):
            p.iron((np.abs(p.y - yy) < 0.025) & (np.abs(p.x - (0.02 if s == 0 else 2.58)) < 0.8), 30)
    m = np.abs(p.x - 1.3) < 0.010
    p.z[m] = -30
    p.col[m] = 0.03
    p.iron(p.mask(1.20, 1.26, 1.00, 1.22), 40)
    p.wood(1.6)
    p.paint(1.0)
    p.done()


def roller(sheet, x, y, seed):
    p = Piece(sheet, x, y, 192, 256, 1.0, 1.4, seed)
    f = (p.y / 0.046) % 1.0
    p.z[:] = 7 * np.sin(np.pi * np.clip(f / 0.9, 0, 1)) ** 0.6
    p.col[:] = 0.70
    p.col *= np.interp(f, [0, 0.06, 0.2, 0.85, 0.93, 1], [0.35, 0.8, 1, 0.96, 0.55, 0.3])[..., None]
    p.rough[:] = 0.42
    p.done()


def plates(sheet, x, y):
    """Trente-deux plaques émaillées de 48 x 32 points : les numéros de la rue."""
    im = Image.new("RGB", (192 * 4, 256 * 4), (190, 190, 186))
    dr = ImageDraw.Draw(im)
    font = ImageFont.truetype(f"{PROJECT}/assets/polices/" + FONT, 78)
    k = 0
    for row in range(8):
        for col in range(4):
            x0, y0 = col * 192, row * 128
            dr.rectangle((x0 + 4, y0 + 4, x0 + 187, y0 + 123), fill=(16, 38, 96))
            dr.rectangle((x0 + 12, y0 + 12, x0 + 179, y0 + 115), outline=(225, 225, 218), width=4)
            t = str(k + 1)
            b = dr.textbbox((0, 0), t, font=font)
            dr.text((x0 + 96 - (b[0] + b[2]) / 2, y0 + 64 - (b[1] + b[3]) / 2), t, font=font, fill=(235, 235, 228))
            k += 1
    a = np.asarray(im.resize((192, 256), Image.LANCZOS)).astype(np.float32) / 255
    s = sheet.area(x, y, 192, 256)
    sheet.c[s], sheet.h[s], sheet.r[s] = lin(a), 0, 0.18


def joinery():
    s = Sheet()
    door_panels(s, 0, 0, 1)
    door_planks(s, 256, 0, 2)
    door_double(s, 512, 0, 3)
    door_glazed(s, 832, 0, 4)
    louvre(s, 0, 512, 5, False)
    plank(s, 160, 512, 6)
    louvre(s, 320, 512, 7, True)
    barn(s, 480, 512, 8)
    roller(s, 832, 512, 9)
    plates(s, 832, 768)
    # relief : 1 point vaut environ 4 mm ; recoins assombris d'après la hauteur
    z = s.h
    gx = np.clip(ndi.sobel(z, 1) / 8 / 4.0, -1.6, 1.6)
    gy = np.clip(ndi.sobel(z, 0) / 8 / 4.0, -1.6, 1.6)
    l = np.sqrt(gx ** 2 + gy ** 2 + 1)
    hollow = np.clip((ndi.gaussian_filter(z, 3.0) - z) / 16, 0, 1)
    color = s.c * (1 - 0.55 * hollow[..., None])
    return color, (-gx / l) * 0.5 + 0.5, (gy / l) * 0.5 + 0.5, s.r


def paint_layer():
    """Peinture, zinc, ciment lissé : presque uni, de quoi ne pas faire plastique."""
    a = ndi.gaussian_filter(rng.normal(size=(N, N)), 1.2, mode="wrap")
    b = ndi.gaussian_filter(rng.normal(size=(N, N)), 24, mode="wrap")
    c = ndi.gaussian_filter(rng.normal(size=(N, N)), (60, 3), mode="wrap")
    v = 0.74 * (1 + 0.03 * a / a.std() + 0.05 * b / b.std() + 0.05 * c / c.std())
    z = a / a.std() * 0.25
    gx, gy = ndi.sobel(z, 1, mode="wrap") / 8, ndi.sobel(z, 0, mode="wrap") / 8
    return np.repeat(v[..., None], 3, 2), -gx * 0.5 + 0.5, gy * 0.5 + 0.5, np.clip(0.55 + 0.06 * b / b.std() + 0.05 * c / c.std(), 0, 1)


FONT = next(f for f in sorted(os.listdir(f"{PROJECT}/assets/polices")) if f.lower().endswith((".ttf", ".otf")))
LAYERS = [
    lambda: photo("plastered_wall_03", neutral=0.85, level=0.62, contrast=1.15),             # 0 enduit lissé ancien
    lambda: photo("plaster_grey_04", neutral=0.80, level=0.60, contrast=1.10),               # 1 enduit taloché
    lambda: photo("rough_plaster_broken", neutral=0.45, level=0.50, grey=0.10, contrast=1.05),  # 2 enduit qui s'écaille
    lambda: photo("medieval_blocks_05", neutral=0.10, level=0.40, grey=0.30),                # 3 moellons dorés
    lambda: photo("plaster_stone_wall_02", neutral=0.0, level=0.36),                         # 4 pierres vues
    lambda: photo("castle_wall_slates", neutral=0.0, level=0.33, contrast=0.95),             # 5 pierre grise
    lambda: photo("beige_wall_002", neutral=0.75, level=0.60, contrast=1.6),                 # 6 pierre de taille
    lambda: photo("red_bricks_02", neutral=0.0, level=0.22, grey=0.12),                      # 7 brique
    lambda: photo("clay_roof_tiles_02", neutral=0.0, level=0.17, grey=0.24, contrast=0.95),  # 8 tuiles canal
    lambda: photo("roof_09", neutral=0.0, level=0.21, grey=0.05),                            # 9 tuiles mécaniques
    lambda: photo("ceramic_roof_01", neutral=0.0, level=0.20, grey=0.22),                    # 10 tuiles moussues
    lambda: photo("clay_roof_tiles_03", neutral=0.0, level=0.15, grey=0.30, contrast=0.9),   # 11 tuiles plates
    lambda: photo("roof_slates_03", neutral=0.0, level=0.13, crop=0.075),                    # 12 ardoises
    joinery,                                                                                 # 13 menuiseries
    paint_layer,                                                                             # 14 peinture et métal
    lambda: photo("white_sandstone_bricks", neutral=0.35, level=0.36),                       # 15 vieux appareil de pierre
    lambda: photo("asphalt_04", neutral=0.6, level=0.17, contrast=1.1),                      # 16 enrobé de trottoir
    lambda: photo("cobblestone_floor_07", neutral=0.25, level=0.19),                         # 17 pavés de granit
    lambda: photo("gravel_embedded_concrete", neutral=0.4, level=0.34),                      # 18 bordures, béton lavé
    lambda: photo("patterned_cobblestone", neutral=0.25, level=0.19, grey=0.1),              # 19 pavés en éventail
]
ROWS = len(LAYERS) // 4
diff = np.zeros((ROWS * N, 4 * N, 3), np.uint8)
nor = np.zeros((ROWS * N, 4 * N, 3), np.uint8)
for k, make in enumerate(LAYERS):
    d, nx, ny, r = make()
    s = (slice(k // 4 * N, k // 4 * N + N), slice(k % 4 * N, k % 4 * N + N))
    diff[s] = np.round(srgb(d) * 255)
    nor[s] = np.round(np.clip(np.stack([nx, ny, r], -1), 0, 1) * 255)
out = f"{PROJECT}/assets/facades"
os.makedirs(out, exist_ok=True)
Image.fromarray(diff).save(f"{out}/matieres_diff.jpg", quality=93, subsampling=0)
Image.fromarray(nor).save(f"{out}/matieres_nor.jpg", quality=95, subsampling=0)
Image.fromarray(diff).resize((2048, 512 * ROWS), Image.LANCZOS).save(sys.argv[3]) if len(sys.argv) > 3 else None
print("matières écrites")
