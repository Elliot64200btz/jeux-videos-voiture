"""Plan vu de dessus d'une cascade enregistrée. Usage : prises.py <prise.json> <image.png> [début] [fin]"""
import json
import math
import sys

from PIL import Image, ImageDraw, ImageFont

d = json.load(open(sys.argv[1]))
t0 = float(sys.argv[3]) if len(sys.argv) > 3 else 0
t1 = float(sys.argv[4]) if len(sys.argv) > 4 else len(d["cars"][0]) / 10
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 15)
tracks = [c[int(t0 * 10):int(t1 * 10) + 1] for c in d["cars"]]
xs = [p[0] for c in tracks for p in c]
zs = [p[2] for c in tracks for p in c]
x0, x1, z0, z1 = min(xs) - 12, max(xs) + 12, min(zs) - 12, max(zs) + 12
s = min(1700 / (x1 - x0), 1200 / (z1 - z0))
im = Image.new("RGB", (int((x1 - x0) * s), int((z1 - z0) * s)), (22, 24, 28))
dr = ImageDraw.Draw(im)
tint = [(255, 120, 30), (90, 160, 255), (240, 240, 240), (90, 230, 140), (240, 220, 60)]
step = 10 if t1 - t0 > 20 else (5 if t1 - t0 > 9 else 2)
for k, c in enumerate(tracks):
    pts = [((p[0] - x0) * s, (p[2] - z0) * s) for p in c]
    dr.line(pts, fill=tint[k], width=2)
    for i in range(0, len(c), step):
        p = c[i]
        x, y = pts[i]
        dr.line([x, y, x + p[3] * 12, y + p[4] * 12], fill=tint[k], width=3)
        t = t0 + i / 10
        if k == 0 or t1 - t0 < 12:
            dr.text((x + 5, y + 5 + 13 * k), "%.1f · %d km/h%s" % (t, p[6], " ↻%.1f" % p[5] if p[5] < 0.9 else ""), fill=tint[k], font=font)
for e in d["events"]:
    if t0 <= e[0] <= t1:
        p = d["cars"][e[1]][min(int(e[0] * 10), len(d["cars"][e[1]]) - 1)]
        x, y = (p[0] - x0) * s, (p[2] - z0) * s
        dr.ellipse([x - 6, y - 6, x + 6, y + 6], outline=(255, 60, 60), width=2)
im.save(sys.argv[2])
print(im.size, "échelle %.2f px/m, origine (%.0f, %.0f)" % (s, x0, z0), d["ids"])
