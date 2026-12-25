"""Compose l'icône : carré arrondi, ciel de fin de journée, l'épave devant."""
import sys, glob
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import numpy as np

def fond(n):
    y = np.linspace(0, 1, n)[:, None]; x = np.linspace(0, 1, n)[None, :]
    haut, bas = np.array([1.0, 0.63, 0.16]), np.array([0.80, 0.20, 0.06])
    img = haut * (1 - y[..., None]) + bas * y[..., None] + np.zeros((n, n, 3))
    d = np.sqrt((x - 0.62) ** 2 + (y - 0.36) ** 2)                      # soleil bas derrière la voiture
    halo = np.exp(-(d / 0.30) ** 2)[..., None]
    img = img * (1 - 0.55 * halo) + np.array([1.0, 0.90, 0.62]) * 0.55 * halo
    img[(d < 0.205)] = np.array([1.0, 0.93, 0.72])
    sol = np.clip((y - 0.78) / 0.05, 0, 1)[..., None]                   # bitume
    img = img * (1 - sol) + np.array([0.13, 0.10, 0.10]) * sol
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype("uint8")).convert("RGBA")

def detoure(noir):
    n = np.asarray(Image.open(noir).convert("RGB")).astype(float) / 255
    b = np.asarray(Image.open(noir.replace("n_", "b_", 1)).convert("RGB")).astype(float) / 255
    vide = b[:8, :8].mean(axis=(0, 1))
    a = 1 - np.clip(((b - n) / vide).mean(axis=2), 0, 1)
    a = np.clip((a - 0.04) / 0.92, 0, 1)
    c = np.where(a[..., None] > 0.01, n / np.maximum(a[..., None], 0.01), 0)
    return Image.fromarray((np.clip(np.dstack([c, a]), 0, 1) * 255).astype("uint8"), "RGBA")

def icone(photo, n=1024, marge=0.10, echelle=1.0, dx=0, dy=0):
    g = n * 2; m = int(g * marge); c = g - 2 * m
    plaque = fond(c)
    v = detoure(photo)
    k = int(c * echelle); v = v.resize((k, k), Image.LANCZOS)
    ombre = Image.new("RGBA", v.size, (0, 0, 0, 0)); ombre.putalpha(v.getchannel("A").point(lambda a: int(a * 0.55)))
    ombre = ombre.filter(ImageFilter.GaussianBlur(c * 0.02))
    px, py = (c - k) // 2 + int(dx * c), (c - k) // 2 + int(dy * c)
    plaque.alpha_composite(ombre, (max(0, px), max(0, py + int(c * 0.02))), (max(0, -px), max(0, -(py + int(c * 0.02))))) if True else None
    plaque.alpha_composite(v, (max(0, px), max(0, py)), (max(0, -px), max(0, -py)))
    masque = Image.new("L", (c, c), 0); ImageDraw.Draw(masque).rounded_rectangle((0, 0, c - 1, c - 1), radius=int(c * 0.225), fill=255)
    out = Image.new("RGBA", (g, g), (0, 0, 0, 0))
    om = Image.new("RGBA", (g, g), (0, 0, 0, 0)); om.paste((0, 0, 0, 110), (m, m + int(g * 0.012)), masque)
    out.alpha_composite(om.filter(ImageFilter.GaussianBlur(g * 0.012)))
    plaque.putalpha(ImageChops.multiply(plaque.getchannel("A"), masque)); out.alpha_composite(plaque, (m, m))
    return out.resize((n, n), Image.LANCZOS)

if __name__ == "__main__":
    fs = sorted(f for f in glob.glob("n_*.png"))
    s = Image.new("RGB", (480 * len(fs), 620), (236, 236, 240))
    for i, f in enumerate(fs):
        a = icone(f, echelle=1.28, dy=0.06)
        b = a.resize((460, 460), Image.LANCZOS); s.paste(b, (i * 480 + 10, 5), b)
        for t, x in ((96, 20), (48, 140), (32, 210), (16, 260)):
            b = a.resize((t, t), Image.LANCZOS); s.paste(b, (i * 480 + x, 490), b)
    s.save("lot.png")
