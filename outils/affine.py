"""Découpe finement les grandes facettes des voitures (plancher, tapis, garnitures, barres de calandre, accoudoirs) :
une barre de 80 cm sans point au milieu ne se plie pas dans un choc, elle perce la tôle qui recule.

Usage : python3 -I affine.py <voiture.glb> …      (à passer après la fabrication ; sans effet la seconde fois)
"""
import json
import struct
import sys

import numpy as np

TYPES = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8, 5122: np.int16, 5120: np.int8}
SIZES = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
STEP = 0.20                        # plancher et tapis : fin près des bords seulement
FINE = 0.115                       # pièces extérieures : partout
PLATES = {("floor", "liner"), ("interior", "carpet")}
OUTSIDE = ("body", "hood", "trunk", "door_", "fender_", "bumper_", "headlight_", "taillight_", "spoiler", "sous_")
SKIP = {"paint", "glass", "lens", "plate"}      # déjà fins, ou découpés à part
RELIEF = {"trim": 0.0008, "chrome": 0.0008, "indicator": 0.0008, "taillight": 0.0008, "lamp_white": 0.0008}


def refine(attrs, tri, plate, relief):
    """Coupe les triangles en deux, par leur plus grand côté, tant qu'une arête est trop longue."""
    pos = attrs["POSITION"].astype(np.float64)
    attrs = {k: [v] for k, v in attrs.items()}
    points = list(map(tuple, pos))
    side, front, back = np.abs(pos[:, 0]).max(), pos[:, 2].min(), pos[:, 2].max()
    extra = {k: [] for k in attrs}
    base = {k: v[0] for k, v in attrs.items()}
    memo = {}

    def value(k, i):
        n = len(base[k])
        return base[k][i] if i < n else extra[k][i - n]

    def split(i, j):
        key = (min(i, j), max(i, j))
        if key not in memo:
            for k in attrs:
                m = (value(k, i).astype(np.float64) + value(k, j).astype(np.float64)) / 2
                if k == "NORMAL":
                    m /= max(np.linalg.norm(m), 1e-9)
                extra[k].append((np.rint(m) if base[k].dtype.kind in "ui" else m).astype(base[k].dtype))
            points.append(tuple((np.array(points[i]) + np.array(points[j])) / 2))
            memo[key] = len(points) - 1
        return memo[key]

    def edge(i, j):
        """Longueur d'une arête, et si elle est trop longue pour l'endroit : fin près des bords, grossier au milieu."""
        a, b = np.array(points[i]), np.array(points[j])
        m, size = (a + b) / 2, float(np.linalg.norm(a - b))
        if not plate:
            return size, size > FINE
        rim = abs(m[0]) > side - 0.20 or m[2] < front + 0.28 or m[2] > back - 0.28
        return size, size > (STEP if rim else 1.3)

    todo, done = [tuple(t) for t in tri], []
    while todo:
        t = todo.pop()
        e = [edge(t[0], t[1]), edge(t[1], t[2]), edge(t[2], t[0])]
        if not any(x[1] for x in e):
            done.append(t)
            continue
        # toujours couper le plus grand côté : c'est ce qui garantit que la découpe s'arrête
        k = int(np.argmax([x[0] for x in e]))
        i, j, o = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
        m = split(i, j)
        todo += [(i, m, o), (m, j, o)]
        if len(done) + len(todo) > 60000:
            raise SystemExit("découpe sans fin")
    # quelques millimètres de relief : sinon Godot juge la plaque plate et supprime tous ces points à l'import
    if extra["POSITION"]:
        new = np.array(extra["POSITION"], np.float64).reshape(-1, 3)
        seed = np.rint(new * 1000).astype(np.int64)
        wave = np.stack([np.sin(seed @ np.array(k) * 0.37) for k in ((3, 7, 11), (13, 5, 17), (19, 23, 2))], 1)
        new += wave * (np.array([0.003, 0.006, 0.003]) if plate else relief)
        extra["POSITION"] = list(new.astype(base["POSITION"].dtype))
    out = {k: np.concatenate([base[k], np.array(extra[k], base[k].dtype).reshape(-1, base[k].shape[1])]) for k in attrs}
    return out, np.array(done, np.int64)


for path in sys.argv[1:]:
    raw = open(path, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    js = json.loads(raw[20:20 + n])
    size = struct.unpack("<I", raw[20 + n:24 + n])[0]
    blob = bytearray(raw[28 + n:28 + n + size])

    def read(i):
        a, k = js["accessors"][i], SIZES[js["accessors"][i]["type"]]
        v = js["bufferViews"][a["bufferView"]]
        t = np.dtype(TYPES[a["componentType"]])
        o, stride = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 0)
        if stride and stride != t.itemsize * k:
            rows = [np.frombuffer(blob, t, k, o + r * stride) for r in range(a["count"])]
            return np.array(rows)
        return np.frombuffer(bytes(blob), t, a["count"] * k, o).reshape(-1, k)

    def write(i, data, target):
        """Range les nouvelles valeurs à la fin du fichier et y fait pointer l'accesseur."""
        while len(blob) % 4:
            blob.append(0)
        row = data
        pad = (-row.dtype.itemsize * row.shape[1]) % 4 if target == 34962 else 0
        body = b"".join(r.tobytes() + b"\0" * pad for r in row) if pad else row.tobytes()
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(body), "target": target}
        if pad:
            view["byteStride"] = row.dtype.itemsize * row.shape[1] + pad
        blob.extend(body)
        js["bufferViews"].append(view)
        # nouvel accesseur : l'ancien peut servir à une autre pièce
        a = dict(js["accessors"][i])
        a.update(bufferView=len(js["bufferViews"]) - 1, count=len(row), byteOffset=0,
                 componentType={v: k for k, v in TYPES.items()}[row.dtype.type])
        if "min" in a:
            a["min"], a["max"] = row.min(0).tolist(), row.max(0).tolist()
        js["accessors"].append(a)
        return len(js["accessors"]) - 1

    news = []
    for node in js["nodes"]:
        if "mesh" not in node:
            continue
        for p in js["meshes"][node["mesh"]]["primitives"]:
            name = js["materials"][p["material"]]["name"] if "material" in p else ""
            plate = (node["name"], name) in PLATES
            if not plate and (name in SKIP or not node["name"].startswith(OUTSIDE)):
                continue
            attrs = {k: read(i) for k, i in p["attributes"].items()}
            tri = read(p["indices"]).reshape(-1, 3).astype(np.int64)
            fine, cut = refine(attrs, tri, plate, RELIEF.get(name, 0.0016))
            if len(cut) == len(tri):
                continue
            wide = len(fine["POSITION"]) > 65535
            p["attributes"] = {k: write(i, fine[k], 34962) for k, i in p["attributes"].items()}
            p["indices"] = write(p["indices"], cut.reshape(-1, 1).astype(np.uint32 if wide else np.uint16), 34963)
            news.append((len(cut) - len(tri), f"{node['name']}/{name} {len(tri)} -> {len(cut)}"))
    if not news:
        print(path.split("/")[-1], "déjà fait")
        continue
    while len(blob) % 4:
        blob.append(0)
    js["buffers"][0]["byteLength"] = len(blob)
    head = json.dumps(js, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    total = 12 + 8 + len(head) + 8 + len(blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    news.sort(reverse=True)
    print(path.split("/")[-1], "+%d triangles ;" % sum(n[0] for n in news), ", ".join(n[1] for n in news[:7]))
