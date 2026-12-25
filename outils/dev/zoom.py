import sys
from PIL import Image
out, fs = sys.argv[1], sys.argv[2:]
rows = []
for f in fs:
    im = Image.open(f).convert("RGB")
    w, h = im.size
    if f.endswith("_40.png"):
        c = im.crop((w // 2 - 190, h // 2 - 40, w // 2 + 190, h // 2 + 40)).resize((1140, 240), Image.NEAREST)
    else:
        c = im.crop((0, int(h * 0.24), w, int(h * 0.80))).resize((1140, int(1140 * h * 0.56 / w)), Image.LANCZOS)
    rows.append(c)
H = sum(r.size[1] for r in rows)
s = Image.new("RGB", (1140, H)); y = 0
for r in rows: s.paste(r, (0, y)); y += r.size[1]
s.save(out)
