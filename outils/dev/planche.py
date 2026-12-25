import sys
from PIL import Image
out, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
ims = [Image.open(f).convert("RGB") for f in sys.argv[4:]]
h = int(ims[0].height * w / ims[0].width)
rows = -(-len(ims) // cols)
s = Image.new("RGB", (cols * w, rows * h))
for i, im in enumerate(ims):
    s.paste(im.resize((w, h), Image.LANCZOS), ((i % cols) * w, (i // cols) * h))
s.save(out)
