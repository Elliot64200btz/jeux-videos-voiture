"""Habitacle, compartiment moteur, coffre et dessous de caisse."""
import math

import bpy  # doit être importé avant bmesh
import bmesh
import numpy as np
from mathutils import Matrix, Vector

from carrosserie import Curve
from pieces import Part, extrude_x

RX = lambda a: Matrix.Rotation(a, 3, "X")
RZ = lambda a: Matrix.Rotation(a, 3, "Z")


def cushion(part, center, size, mat, rot=None, power=0.32, puff=0.0, seams=0, seam_axis="y", groove=0.006, nu=20, nv=12):
    """Coussin rembourré : bloc très arrondi, bombé, avec coutures en creux."""
    sx, sy, sz = (s / 2 for s in size)
    sg = lambda v, e: np.sign(v) * np.abs(v) ** e
    u = np.linspace(-math.pi, math.pi, nu, endpoint=False)
    v = np.linspace(-math.pi / 2, math.pi / 2, nv + 1)
    U, V = np.meshgrid(u, v)
    x = sg(np.cos(V), power) * sg(np.cos(U), power)
    y = sg(np.cos(V), power) * sg(np.sin(U), power)
    z = sg(np.sin(V), power)
    bulge = 1.0 + puff * (1 - x ** 2) * (1 - y ** 2)
    along = y if seam_axis == "y" else x
    lift = np.zeros_like(x)
    if seams:
        phase = (along + 1) / 2 * seams
        lift = -groove / sz * np.exp(-((phase - np.round(phase)) / 0.10) ** 2) * (np.abs(along) < 0.93)
    P = np.stack([x * sx, y * sy, z * sz * bulge + np.sign(z) * lift * sz * (np.abs(z) > 0.8)], -1).reshape(-1, 3)
    R = np.array(rot) if rot is not None else np.eye(3)
    P = P @ R.T + np.array(center)
    faces = []
    for i in range(nv):
        for j in range(nu):
            a, b = i * nu + j, i * nu + (j + 1) % nu
            faces.append([a, b, b + nu, a + nu])
    part.add([tuple(q) for q in P], faces, mat, weld=True)


def loft(part, xs, section, mat, flip=False):
    """Peau continue : section(x) -> liste de (y, z), reliée d'un x au suivant."""
    rows = [section(x) for x in xs]
    m = len(rows[0])
    verts = [(x, y, z) for x, row in zip(xs, rows) for y, z in row]
    faces = []
    for i in range(len(xs) - 1):
        for j in range(m - 1):
            f = [i * m + j, (i + 1) * m + j, (i + 1) * m + j + 1, i * m + j + 1]
            faces.append(f[::-1] if flip else f)
    part.add(verts, faces, mat, weld=True)


def build_interior(car):
    c, k, b = car.c, car.k, car.b
    part = Part("interior")
    ws1 = c["windshield"]["base"][0]
    seat_y = k["seat_y"]
    back = k["cabin_back"]
    floor = 0.255
    w = car.half(seat_y, 0.45) - 0.075
    top = car.belt(ws1 - 0.1) - 0.030
    hub = Vector((-0.36, seat_y + 0.525, top - 0.080))
    face_y = hub.y + 0.115
    depth = ws1 - face_y

    # plancher, tunnel, passages de roues avant
    part.box((0, (ws1 + back) / 2, floor - 0.015), (w * 2, ws1 - back, 0.03), "carpet")
    extrude_x(part, [(ws1 - 0.05, floor), (ws1 - 0.05, floor + 0.13), (back, floor + 0.11), (back, floor)], -0.095, 0.095, "carpet")
    part.quad([(-w, ws1 - 0.06, floor), (w, ws1 - 0.06, floor), (w, ws1 - 0.02, top - 0.02), (-w, ws1 - 0.02, top - 0.02)],
              "liner", toward=(0, seat_y, 0.6))

    # Planche de bord d'une seule pièce, avec la casquette devant le conducteur
    base = [(0.02, -0.06), (-0.10, 0.000), (-0.45, 0.006), (-0.80, -0.004), (-0.93, -0.022), (-1.00, -0.060),
            (-1.00, -0.115), (-0.955, -0.165), (-0.90, -0.215), (-0.72, -0.270), (-0.40, -0.300), (0.0, -0.310)]
    ks = np.arange(len(base), dtype=float)
    cy, cz = Curve(list(zip(ks, [q[0] for q in base])), 0.32, 0.01), Curve(list(zip(ks, [q[1] for q in base])), 0.32, 0.01)
    ts = np.linspace(0, len(base) - 1, 26)
    dash_w = w - 0.015

    def section(x):
        hood = 1.0 / (1.0 + (abs((x + 0.36) / 0.205)) ** 7)
        passenger = 1.0 / (1.0 + (abs((x - 0.40) / 0.30)) ** 6)
        end = (abs(x) / dash_w) ** 10
        row = []
        for t in ts:
            y, z = float(cy(t)), float(cz(t))
            rise = 0.060 * hood * math.exp(-((t - 3.1) / 1.15) ** 2)
            y2 = ws1 + y * depth
            y2 -= 0.018 * hood * math.exp(-((t - 4.2) / 0.9) ** 2)
            y2 += 0.012 * passenger * math.exp(-((t - 6.0) / 1.2) ** 2)
            y2 += 0.035 * end * (1 if t > 3 else 0.3)
            row.append((y2, top + z + rise))
        return row
    loft(part, np.linspace(-dash_w, dash_w, 45), section, "dash", flip=True)
    for side in (-1, 1):
        ring = [(side * dash_w, y, z) for y, z in section(dash_w)]
        part.quad(ring, "dash", toward=(side * 9, face_y, top))

    # Combiné : fond noir, deux cadrans, voyants
    cx = -0.36
    tilt = math.radians(-16)
    turn = RX(tilt)
    cl = Vector((cx, face_y - 0.004, top - 0.012))
    part.box(cl + turn @ Vector((0, 0.010, 0.004)), (0.335, 0.012, 0.118), "liner", bevel=0.010, rot=turn)
    for sz in (0.064, -0.056):
        part.box(cl + turn @ Vector((0, -0.004, sz)), (0.350, 0.030, 0.010), "dash", bevel=0.004, rot=turn)
    needles = []
    for name, dx in (("needle_speed", -0.074), ("needle_rpm", 0.074)):
        q = cl + turn @ Vector((dx, 0.0, 0.004))
        part.cylinder(q, 0.053, 0.006, "dial", axis="y", segments=40, rot=turn)
        part.torus(q + turn @ Vector((0, -0.004, 0)), 0.0535, 0.0028, "chrome", axis="y", seg=40, sub=6, rot=turn)
        for i in range(23):
            a = math.radians(135 - i * 270 / 22)
            big = i % 2 == 0
            r = 0.0425 if big else 0.0445
            mark = turn @ Vector((-math.sin(a) * r, -0.0038, math.cos(a) * r))
            part.box(q + mark, (0.0024 if big else 0.0014, 0.001, 0.010 if big else 0.006),
                     "needle" if name == "needle_rpm" and i > 18 else "lamp_white", rot=turn @ Matrix.Rotation(-a, 3, "Y"))
        pivot = q + turn @ Vector((0, -0.0075, 0))
        needle = Part(name, origin=tuple(pivot), rotation=(tilt, 0, 0))
        needle.box(pivot + turn @ Vector((0, 0, 0.018)), (0.0038, 0.0020, 0.050), "needle", rot=turn)
        needle.cylinder(pivot, 0.0075, 0.006, "black_plastic", axis="y", segments=18, rot=turn)
        needles.append(needle)
    for i, mat in enumerate(("needle", "indicator", "screen", "needle")):
        part.box(cl + turn @ Vector((0, 0.002, 0.036 - i * 0.020)), (0.010, 0.003, 0.007), mat, bevel=0.001, rot=turn)

    # Console : aérateurs, autoradio, chauffage, cendrier
    lean = RX(math.radians(-8))
    con = Vector((0.0, face_y + 0.004, top - 0.150))
    part.box(con + Vector((0, 0.045, -0.02)), (0.245, 0.11, 0.300), "dash", bevel=0.020, rot=lean, segments=3)
    for sx in (-1, 1):
        g = con + lean @ Vector((sx * 0.057, -0.012, 0.092))
        part.box(g, (0.100, 0.012, 0.058), "black_plastic", bevel=0.005, rot=lean)
        for i in range(4):
            part.box(g + lean @ Vector((0, -0.006, -0.019 + i * 0.0127)), (0.088, 0.010, 0.0022), "rubber", rot=lean)
        part.box(g + lean @ Vector((0, -0.010, 0.0)), (0.006, 0.010, 0.020), "chrome", bevel=0.001, rot=lean)
    r = con + lean @ Vector((0, -0.013, 0.012))
    part.box(r, (0.182, 0.014, 0.054), "black_plastic", bevel=0.004, rot=lean)
    part.box(r + lean @ Vector((0.012, -0.0075, 0.010)), (0.080, 0.002, 0.018), "screen", rot=lean)
    part.box(r + lean @ Vector((0.012, -0.0075, -0.013)), (0.104, 0.002, 0.009), "liner", rot=lean)
    for sx in (-1, 1):
        part.cylinder(r + lean @ Vector((sx * 0.074, -0.014, -0.002)), 0.0115, 0.016, "chrome", axis="y", segments=22, rot=lean)
    for i in range(6):
        part.box(r + lean @ Vector((-0.040 + i * 0.0205, -0.008, -0.024)), (0.016, 0.003, 0.006), "tire_letters", bevel=0.001, rot=lean)
    for i in range(3):
        h = con + lean @ Vector((-0.062 + i * 0.062, -0.014, -0.058))
        part.cylinder(h, 0.021, 0.014, "black_plastic", axis="y", segments=26, rot=lean)
        part.box(h + lean @ Vector((0, -0.009, 0.006)), (0.003, 0.003, 0.014), "lamp_white", rot=lean)
    part.box(con + lean @ Vector((0, -0.012, -0.108)), (0.120, 0.010, 0.042), "black_plastic", bevel=0.004, rot=lean)
    # aérateurs latéraux, boîte à gants, commodos
    for x in (-dash_w + 0.085, dash_w - 0.085):
        g = Vector((x, face_y + 0.012, top - 0.075))
        part.box(g, (0.092, 0.020, 0.058), "black_plastic", bevel=0.006)
        for i in range(4):
            part.box(g + Vector((0, -0.011, -0.019 + i * 0.0127)), (0.080, 0.008, 0.0022), "rubber")
    gx = 0.385
    for (dx, dz, sx, sz) in ((0, 0.052, 0.36, 0.0025), (0, -0.082, 0.36, 0.0025), (-0.18, -0.015, 0.0025, 0.134), (0.18, -0.015, 0.0025, 0.134)):
        part.box((gx + dx, face_y + 0.022 + (0.052 - dz) * 0.13, top - 0.145 + dz), (sx, 0.030, sz), "liner")
    part.box((gx, face_y + 0.004, top - 0.118), (0.060, 0.012, 0.014), "black_plastic", bevel=0.004)

    # Volant et colonne
    st = math.radians(-24)
    leanw = RX(st)
    wheel = Part("steering", origin=tuple(hub), rotation=(st, 0, 0))
    wheel.torus(hub, 0.178, 0.0155, "rubber", axis="y", seg=44, sub=8, rot=leanw)
    for angle in (12, 168, 270):
        a = math.radians(angle)
        for q in range(4):
            f = 0.075 + q * 0.028
            mid = leanw @ Vector((math.cos(a) * f, 0.010 - q * 0.003, math.sin(a) * f))
            wheel.box(hub + mid, (0.036, 0.013, 0.046 - q * 0.005), "black_plastic", bevel=0.005, rot=leanw @ Matrix.Rotation(-a, 3, "Y"))
    cushion(wheel, tuple(hub + leanw @ Vector((0, 0.000, -0.004))), (0.150, 0.042, 0.120), "black_plastic", rot=leanw, power=0.45, nu=24, nv=12)
    wheel.cylinder(hub + leanw @ Vector((0, -0.022, 0.0)), 0.017, 0.004, "chrome", axis="y", segments=24, rot=leanw)
    col = face_y - hub.y
    part.cylinder(hub + leanw @ Vector((0, 0.030 + col / 2, 0)), 0.034, col + 0.06, "black_plastic", axis="y", segments=20, rot=leanw)
    for side, length in ((-1, 0.135), (1, 0.130)):
        a = hub + leanw @ Vector((side * 0.030, 0.048, 0.006))
        d = hub + leanw @ Vector((side * length, 0.026, 0.024))
        part.segment(a, d, 0.0075, "black_plastic", sides=8)
        part.box(d, (0.030, 0.012, 0.016), "black_plastic", bevel=0.005)

    # Sièges avant
    for side in (-1, 1):
        build_seat(part, Vector((side * 0.36, seat_y, floor)), b.skin_z(0.46, seat_y - 0.44) - 0.060)
        x = side * 0.36
        # ceinture de sécurité et enrouleur
        pillar = Vector((side * (car.half(seat_y - 0.34, car.belt(seat_y) + 0.28) - 0.060), seat_y - 0.36, car.belt(seat_y) + 0.28))
        low = Vector((side * (w - 0.03), seat_y - 0.34, floor + 0.12))
        buckle = Vector((x - side * 0.245, seat_y - 0.13, floor + 0.215))
        strap(part, [pillar, pillar + Vector((-side * 0.010, 0.012, -0.30)), low], 0.044, "rubber", (side, 0.2, 0))
        part.box(pillar, (0.022, 0.050, 0.060), "black_plastic", bevel=0.008)
        part.box(buckle, (0.022, 0.034, 0.075), "black_plastic", bevel=0.005)
        part.box(buckle + Vector((0, 0.002, 0.034)), (0.017, 0.016, 0.014), "needle", bevel=0.002)

    # Banquette arrière
    ry = max(back + 0.36, seat_y - 0.86)
    rw = car.half(ry, 0.62) - 0.11
    for side in (-1, 1) if not k.get("two_seats") else ():
        cushion(part, (side * rw * 0.5, ry, floor + 0.175), (rw * 0.99, 0.46, 0.150), "seat", power=0.30, puff=0.12)
        cushion(part, (side * rw * 0.5, ry + 0.01, floor + 0.205), (rw * 0.62, 0.36, 0.115), "seat_fabric", power=0.32, puff=0.16, seams=4)
        rot = RX(math.radians(20))
        cushion(part, (side * rw * 0.5, ry - 0.265, floor + 0.435), (rw * 0.99, 0.135, 0.50), "seat", rot=rot, power=0.30, puff=0.10)
        cushion(part, (side * rw * 0.5, ry - 0.232, floor + 0.445), (rw * 0.62, 0.110, 0.40), "seat_fabric", rot=rot, power=0.32, puff=0.0)
    # tablette arrière
    ty0, ty1 = ry - 0.36, c["backlight"]["base"][0] - (0.02 if not car.hatch else -0.05)
    tz = car.belt(ty0) - (0.015 if not car.hatch else 0.060)
    tw = min(car.half(ty0, 0.85), car.half(ty1, 0.85)) - 0.08
    if k.get("partition"):
        yp = seat_y - 0.60
        zp = b.skin_z(0.45, yp) - 0.075
        steps = np.linspace(floor, zp, 12)
        for za, zb in zip(steps, steps[1:]):
            ha, hb = car.half(yp, max(za, 0.45)) - 0.075, car.half(yp, max(zb, 0.45)) - 0.075
            for d in (0.006, -0.006):
                part.quad([(-ha, yp + d, za), (ha, yp + d, za), (hb, yp + d, zb), (-hb, yp + d, zb)], "headliner", toward=(0, yp + d * 1000, za))
    elif ty0 - ty1 > 0.08:
        part.box((0, (ty0 + ty1) / 2, tz), (tw * 2, ty0 - ty1, 0.022), "carpet", bevel=0.004)
        for side in (-1, 1):
            part.cylinder((side * tw * 0.66, (ty0 + ty1) / 2, tz + 0.013), 0.066, 0.008, "black_plastic", segments=30)
            part.torus((side * tw * 0.66, (ty0 + ty1) / 2, tz + 0.016), 0.062, 0.004, "tire_letters", seg=30, sub=6)

    # Levier de vitesses, frein à main, pédales
    gear = Vector((0, seat_y + 0.345, floor + 0.135))
    part.box(gear, (0.150, 0.250, 0.070), "dash", bevel=0.024, segments=3)
    part.cylinder(gear + Vector((0, 0.01, 0.060)), 0.042, 0.070, "rubber", segments=20, radius2=0.014)
    part.cylinder(gear + Vector((0, 0.0, 0.130)), 0.0055, 0.120, "chrome", segments=12, rot=RX(math.radians(8)))
    cushion(part, tuple(gear + Vector((0, -0.010, 0.200))), (0.046, 0.046, 0.054), "black_plastic", power=0.7, nu=18, nv=10)
    hb = Vector((0.015, seat_y - 0.03, floor + 0.165))
    rot = RX(math.radians(14))
    part.box(hb + Vector((0, -0.06, -0.035)), (0.085, 0.30, 0.050), "dash", bevel=0.018)
    part.box(hb, (0.022, 0.190, 0.024), "black_plastic", bevel=0.008, rot=rot)
    part.box(hb + rot @ Vector((0, 0.105, 0.0)), (0.030, 0.090, 0.032), "rubber", bevel=0.012, rot=rot)
    for i, x in enumerate((-0.475, -0.385, -0.275)):
        rot = RX(math.radians(-32))
        q = Vector((x, face_y + 0.185, floor + 0.12))
        part.box(q, (0.058 if i < 2 else 0.044, 0.014, 0.055 if i < 2 else 0.120), "rubber", bevel=0.004, rot=rot)
        part.segment(q + Vector((0, 0.015, 0.02)), q + Vector((0, 0.045, 0.22)), 0.006, "black_plastic", sides=6)

    # Rétroviseur intérieur, pare-soleil, plafonnier
    t = 0.86
    ys = ws1 + (c["windshield"]["top"][0] - ws1) * t
    zs = c["windshield"]["base"][1] + (c["windshield"]["top"][1] - c["windshield"]["base"][1]) * t
    m = Vector((0, ys - 0.055, zs - 0.075))
    tm = Matrix.Rotation(math.radians(-10), 3, "Z") @ RX(math.radians(-6))
    cushion(part, tuple(m), (0.235, 0.034, 0.070), "black_plastic", rot=tm, power=0.35, nu=24, nv=10)
    part.box(m + tm @ Vector((0, -0.0165, 0)), (0.205, 0.002, 0.052), "mirror", bevel=0.0008, rot=tm)
    part.segment(m, m + Vector((0, 0.058, 0.055)), 0.007, "black_plastic", sides=8)
    slope = math.atan2(c["windshield"]["top"][1] - c["windshield"]["base"][1], ws1 - c["windshield"]["top"][0])
    for side in (-1, 1):
        # rabattus contre le ciel de toit, dont ils suivent la pente
        yv = c["windshield"]["top"][0] - 0.100
        za, zb = b.skin_z(0.30, yv - 0.07), b.skin_z(0.30, yv + 0.07)
        part.box((side * 0.315, yv, (za + zb) / 2 - 0.043), (0.350, 0.142, 0.012), "headliner", bevel=0.005, rot=RX(math.atan2(zb - za, 0.14)))
    yl = c["windshield"]["top"][0] - 0.26
    part.box((0, yl, b.skin_z(0, yl) - 0.040), (0.110, 0.062, 0.018), "lamp_white", bevel=0.006)
    car.info["eye"] = [-0.36, min(b.skin_z(-0.36, seat_y - 0.05) - 0.150, floor + 0.935), -(seat_y - 0.055)]
    car.info["steering"] = [hub.x, hub.z, -hub.y]
    return [part, wheel] + needles


def strap(part, points, width, mat, across):
    """Sangle plate le long d'une ligne."""
    side = Vector(across).normalized()
    pts = [Vector(p) for p in points]
    for a, b in zip(pts, pts[1:]):
        d = (b - a).normalized()
        u = d.cross(side).normalized() * width / 2
        n = u.cross(d).normalized() * 0.0012
        for s in (1, -1):
            part.quad([a - u + n * s, a + u + n * s, b + u + n * s, b - u + n * s], mat, toward=(a + b) / 2 + n * s * 100)


def build_seat(part, at, ceiling=9.0):
    """Siège avant : assise, dossier, bourrelets, appui-tête, glissières."""
    x, y, z = at
    # sous un toit bas, l'assise descend et l'appui-tête se rapproche du dossier
    extra = max(0.0, z + 0.956 - ceiling)
    down = min(0.080, extra * 0.6)
    z -= down
    neck = 0.420 - min(0.085, extra - down)
    rot = RX(math.radians(17))
    back = Vector((x, y - 0.275, z + 0.475))
    cushion(part, (x, y, z + 0.150), (0.455, 0.500, 0.140), "seat", rot=RX(math.radians(-5)), power=0.30, puff=0.10)
    cushion(part, (x, y + 0.012, z + 0.178), (0.290, 0.420, 0.118), "seat_fabric", rot=RX(math.radians(-5)), power=0.34, puff=0.18, seams=5)
    cushion(part, tuple(back), (0.445, 0.130, 0.620), "seat", rot=rot, power=0.30)
    cushion(part, tuple(back + rot @ Vector((0, 0.034, -0.01))), (0.280, 0.105, 0.500), "seat_fabric", rot=rot, power=0.34)
    for s in (-1, 1):
        cushion(part, (x + s * 0.196, y + 0.005, z + 0.190), (0.088, 0.470, 0.120), "seat", rot=RX(math.radians(-5)), power=0.5, nu=20, nv=12)
        cushion(part, tuple(back + rot @ Vector((s * 0.190, 0.045, -0.05))), (0.092, 0.135, 0.450), "seat", rot=rot, power=0.5, nu=20, nv=12)
        part.cylinder(back + rot @ Vector((s * 0.055, 0.0, 0.340)), 0.0065, 0.110, "chrome", segments=12, rot=rot)
        part.box((x + s * 0.175, y - 0.02, z + 0.035), (0.028, 0.520, 0.030), "rim_dark", bevel=0.006)
        part.box((x + s * 0.236, y - 0.110, z + 0.120), (0.018, 0.260, 0.090), "black_plastic", bevel=0.008)
    head = back + rot @ Vector((0, 0.012, neck))
    cushion(part, tuple(head), (0.255, 0.092, 0.165), "seat", rot=rot, power=0.42, nu=24, nv=14)
    part.cylinder((x + 0.250, y - 0.205, z + 0.135), 0.026, 0.014, "black_plastic", axis="x", segments=20)


# ---------------------------------------------------------------------------
# Compartiment moteur
# ---------------------------------------------------------------------------

class Frame:
    """Repère moteur : u le long du vilebrequin, v en travers (vers l'avant), w vers le haut."""

    def __init__(self, part, origin, lengthwise):
        self.part, self.o = part, Vector(origin)
        # moteur transversal : u = x ; moteur en long : u = -y (poulies devant)
        self.r = RZ(math.radians(-90)) if lengthwise else Matrix.Identity(3)

    def at(self, u, v, w):
        return self.o + self.r @ Vector((u, v, w))

    def box(self, u, v, w, su, sv, sw, mat, bevel=0.0, rot=None, segments=2):
        r = self.r @ rot if rot is not None else self.r
        self.part.box(self.at(u, v, w), (su, sv, sw), mat, bevel=bevel, rot=r, segments=segments)

    def cyl(self, u, v, w, radius, depth, mat, axis="z", segments=24, radius2=None, rot=None):
        r = self.r @ rot if rot is not None else self.r
        self.part.cylinder(self.at(u, v, w), radius, depth, mat, axis=axis, segments=segments, radius2=radius2, rot=r)

    def torus(self, u, v, w, major, minor, mat, axis="z", seg=28, sub=8):
        self.part.torus(self.at(u, v, w), major, minor, mat, axis=axis, seg=seg, sub=sub, rot=self.r)

    def tube(self, points, radius, mat, sides=8):
        self.part.tube([self.at(*p) for p in smooth_line(points)], radius, mat, sides=sides)


def smooth_line(points, n=7):
    """Arrondit une ligne brisée (durites, câbles)."""
    p = [Vector(q) for q in points]
    if len(p) < 3:
        return [tuple(q) for q in p]
    out = []
    for i in range(len(p) - 1):
        a = p[max(i - 1, 0)]
        b, c = p[i], p[i + 1]
        d = p[min(i + 2, len(p) - 1)]
        for q in range(n):
            t = q / n
            out.append(tuple(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    out.append(tuple(p[-1]))
    return out


def bay_front(car, half):
    """Où s'arrête le compartiment moteur, derrière le bouclier."""
    b = car.b
    yf = b.skin_y(0.0, 0.62) - 0.115
    if car.k.get("modern"):                        # nez très bombé : la traverse recule derrière les coins du bouclier
        yf = min([yf] + [b.skin_y(half, z) - 0.085 for z in (0.24, 0.34, 0.45, 0.60)])
    return yf


def build_engine_bay(car):
    c, k, b = car.c, car.k, car.b
    yc = c["windshield"]["base"][0] + 0.060
    half = c["track"] / 2 - c["tire_w"] / 2 - 0.052
    yf = bay_front(car, half)
    floor = 0.235
    lengthwise = c["brand"] in ("VEXA",) or k.get("lengthwise", False)
    roof = lambda y: b.skin_z(0.0, y) - 0.045      # sous le capot
    top_front = roof(yf - 0.04)

    bay = Part("bay")
    n = 14
    for way in (1, -1):
        ys = np.linspace(yc - 0.03, yf + 0.05, n)
        for y0, y1 in zip(ys, ys[1:]):
            z0, z1 = b.skin_z(half + 0.06, y0) - 0.045, b.skin_z(half + 0.06, y1) - 0.045
            # au droit de l'optique, la doublure s'interrompt pour laisser la place à son logement
            lamp = [q[1] for q in k["headlight"]]
            spans = [(floor, floor, z1, z0)]
            if y1 > b.skin_y(half, sum(lamp) / len(lamp)) - 0.215:
                spans = [(floor, floor, min(lamp) - 0.030, min(lamp) - 0.030), (max(lamp) + 0.030, max(lamp) + 0.030, z1, z0)]
            for za, zb, zc_, zd in spans:
                if min(zc_, zd) > max(za, zb):
                    bay.quad([(way * half, y0, za), (way * half, y1, zb), (way * half, y1, zc_), (way * half, y0, zd)], "bay_paint",
                             toward=(0, (y0 + y1) / 2, 0.5))
            # le dessus d'aile s'arrête à la caisse, même quand le nez plonge
            xo0, xo1 = (max(half + 0.015, car.half(y, min(0.72, z)) - 0.05) for y, z in ((y0, z0), (y1, z1)))
            bay.quad([(way * half, y0, z0), (way * half, y1, z1), (way * xo1, y1, z1 - 0.004), (way * xo0, y0, z0 - 0.004)], "bay_paint",
                     toward=(way * half, (y0 + y1) / 2, 9))
        # chapelle d'amortisseur
        ay = b.axles[0]
        zt = min(roof(ay), b.skin_z(half - 0.02, ay)) - 0.030
        bay.cylinder((way * (half - 0.030), ay, zt - 0.055), 0.115, 0.110, "bay_paint", segments=30, radius2=0.095)
        bay.cylinder((way * (half - 0.030), ay, zt + 0.004), 0.052, 0.014, "black_plastic", segments=24)
        for q in range(3):
            a = 2 * math.pi * q / 3 + 0.5
            bay.cylinder((way * (half - 0.030) + math.cos(a) * 0.073, ay + math.sin(a) * 0.073, zt + 0.006), 0.009, 0.016, "chrome", segments=6)
    # tablier, plancher, traverse
    zc = roof(yc) + 0.010
    bay.quad([(-half, yc, floor), (half, yc, floor), (half, yc, zc), (-half, yc, zc)], "bay_paint", toward=(0, 9, 0.5))
    cushion(bay, (0.10, yc + 0.012, zc - 0.17), (0.72, 0.030, 0.26), "carpet", power=0.3, nu=24, nv=10)
    bay.box((0, (yc + yf) / 2, floor - 0.01), (half * 2, yf - yc + 0.10, 0.018), "bay")
    for side in (-1, 1):
        bay.box((side * (half - 0.05), (yc + yf) / 2, floor + 0.05), (0.075, yf - yc, 0.085), "bay_paint", bevel=0.010)
    xl = k["headlight"][0][0] - 0.02
    zx = b.skin_z(xl, yf + 0.03) - 0.055
    bay.box((0, yf + 0.030, min(top_front - 0.020, zx)), (xl * 2, 0.055, 0.045), "bay_paint", bevel=0.008)
    yh = b.skin_y(k["indicator"], (k["headlight"][0][1] + k["headlight"][1][1]) / 2) - 0.125
    for side in (-1, 1):
        bay.segment((side * (xl - 0.02), yf + 0.02, min(top_front - 0.020, zx)), (side * half, yh, min(top_front, b.skin_z(half, yh) - 0.05)), 0.022, "bay_paint", sides=6)
    bay.box((0, yf + 0.030, floor + 0.05), (half * 2, 0.055, 0.075), "bay_paint", bevel=0.008)
    bay.box((0, yf + 0.030, min(top_front - 0.020, zx) + 0.028), (0.060, 0.040, 0.016), "chrome", bevel=0.004)

    # Servofrein, bocaux, boîte à fusibles, faisceau
    sx = -(half - 0.145)
    zb = min(zc - 0.12, top_front + 0.02)
    bay.cylinder((sx, yc + 0.070, zb), 0.110, 0.080, "black_plastic", axis="y", segments=36, radius2=0.098)
    bay.torus((sx, yc + 0.070, zb), 0.108, 0.005, "rim_dark", axis="y", seg=36, sub=6)
    bay.cylinder((sx, yc + 0.165, zb), 0.024, 0.120, "aluminium", axis="y", segments=18)
    bay.box((sx, yc + 0.165, zb + 0.050), (0.060, 0.095, 0.050), "white_tank", bevel=0.012)
    bay.cylinder((sx, yc + 0.165, zb + 0.082), 0.024, 0.018, "black_plastic", segments=20)
    ex = half - 0.085
    zt = min(roof(yf - 0.20), b.skin_z(ex, yf - 0.20)) - 0.04
    bay.box((-ex, yf - 0.150, zt - 0.075), (0.105, 0.130, 0.140), "white_tank", bevel=0.024, segments=3)
    bay.cylinder((-ex, yf - 0.150, zt + 0.004), 0.024, 0.024, "black_plastic", segments=20)
    bay.box((-(half - 0.075), yc + 0.300, zt - 0.040), (0.095, 0.150, 0.065), "black_plastic", bevel=0.012)
    bay.box((-(half - 0.075), yc + 0.300, zt - 0.002), (0.055, 0.060, 0.002), "tag_yellow")
    for z, x0, x1 in ((zc - 0.035, -half + 0.03, half - 0.03),):
        bay.tube([(x, yc + 0.030 + 0.010 * math.sin(x * 9), z + 0.006 * math.sin(x * 14)) for x in np.linspace(x0, x1, 26)], 0.0085, "rubber", sides=6)

    # Moteur : bloc fonte, culasse alu, couvre-culasse, carter de distribution
    eng = Part("engine")
    if lengthwise:
        ey = yc + 0.36
        head = min(roof(ey + 0.24), roof(ey - 0.2)) - 0.055
        f = Frame(eng, (0.02, ey, head), True)
    else:
        ey = (yc + yf) / 2 - 0.035
        head = min(roof(ey + 0.13), roof(ey)) - 0.045
        f = Frame(eng, (0.075, ey, head), False)
    L = 0.46
    f.box(0, 0.0, -0.285, L, 0.250, 0.200, "cast_iron", bevel=0.018)
    f.box(0, 0.0, -0.425, L * 0.86, 0.225, 0.100, "black_plastic", bevel=0.022)
    for i in range(5):
        f.box(-L / 2 + 0.05 + i * 0.09, 0.128, -0.285, 0.012, 0.012, 0.170, "cast_iron", bevel=0.003)
    f.box(0, 0.0, -0.135, L * 0.98, 0.215, 0.100, "aluminium", bevel=0.010)
    f.box(0, 0.0, -0.082, L * 0.99, 0.205, 0.010, "rubber")
    twin = c["brand"] == "VEXA" or k.get("twin_cam", False)
    cover = k.get("cover_mat", "engine_cover")
    if twin:
        for v in (-0.058, 0.058):
            f.box(0, v, -0.042, L * 0.97, 0.082, 0.072, cover, bevel=0.024, segments=3)
        f.box(0, 0.0, -0.050, L * 0.90, 0.050, 0.040, "black_plastic", bevel=0.006)
    else:
        f.box(0, 0.0, -0.045, L * 0.97, 0.165, 0.068, cover, bevel=0.026, segments=3)
        for i in range(6):
            f.box(-L * 0.36 + i * L * 0.144, 0.0, -0.0095, 0.014, 0.110, 0.008, cover, bevel=0.003)
    f.cyl(L * 0.30, 0.058 if twin else 0.045, 0.004, 0.026, 0.026, "black_plastic", segments=24)
    f.torus(L * 0.30, 0.058 if twin else 0.045, 0.017, 0.017, 0.004, "black_plastic", seg=20, sub=6)
    # distribution, poulies et courroie
    f.box(L / 2 + 0.026, 0.0, -0.190, 0.050, 0.200, 0.300, "black_plastic", bevel=0.022, segments=3)
    pu = L / 2 + 0.066
    f.cyl(pu, 0.0, -0.385, 0.066, 0.030, "rim_dark", axis="x", segments=32)
    f.cyl(pu + 0.017, 0.0, -0.385, 0.018, 0.010, "chrome", axis="x", segments=6)
    # collecteur d'admission (côté tablier) : plénum et quatre conduits
    way = -1
    for i in range(4):
        u = -0.165 + i * 0.110
        f.tube([(u, way * 0.105, -0.130), (u, way * 0.165, -0.105), (u, way * 0.205, -0.050), (u, way * 0.195, -0.005)], 0.0215, "aluminium", sides=12)
    f.cyl(0.0, way * 0.192, 0.004, 0.036, 0.430, "aluminium", axis="x", segments=22)
    f.cyl(-0.238, way * 0.192, 0.004, 0.044, 0.050, "aluminium", axis="x", segments=22)
    f.tube([(-0.150, way * 0.130, -0.020), (0.0, way * 0.128, -0.012), (0.170, way * 0.130, -0.020)], 0.009, "chrome", sides=8)
    for i in range(4):
        u = -0.165 + i * 0.110
        f.cyl(u, way * 0.128, -0.045, 0.011, 0.060, "black_plastic", segments=12)
    # collecteur d'échappement et son écran
    for i in range(4):
        u = -0.165 + i * 0.110
        f.tube([(u, 0.100, -0.140), (u, 0.160, -0.160), (u * 0.62, 0.178, -0.240), (0.0, 0.165, -0.330)], 0.0195, "cast_iron", sides=10)
    f.box(0.0, 0.196, -0.180, 0.330, 0.006, 0.115, "aluminium", bevel=0.002, rot=RX(math.radians(-10)))
    # boîte de vitesses et démarreur
    f.box(-L / 2 - 0.105, 0.0, -0.330, 0.200, 0.250, 0.210, "aluminium", bevel=0.045, segments=3)
    f.cyl(-L / 2 - 0.030, 0.0, -0.320, 0.135, 0.050, "aluminium", axis="x", segments=30)
    f.cyl(-L / 2 - 0.080, 0.150, -0.300, 0.036, 0.150, "rim_dark", axis="x", segments=20)
    # jauge à huile et filtre à huile
    f.tube([(0.120, 0.120, -0.260), (0.125, 0.150, -0.120), (0.130, 0.135, 0.010)], 0.0040, "chrome", sides=6)
    f.torus(0.130, 0.135, 0.022, 0.011, 0.0030, "tag_yellow", axis="x", seg=18, sub=6)
    f.cyl(0.100, 0.165, -0.360, 0.037, 0.090, "tag_yellow", axis="y", segments=22)

    # Bougies : capuchons, faisceau, allumeur
    plugs = Part("spark_plugs")
    g = Frame(plugs, f.o, lengthwise)
    dist = (-L / 2 - 0.040, 0.030, -0.040)
    g.cyl(*dist, 0.033, 0.055, "black_plastic", axis="x", segments=24)
    g.cyl(dist[0] - 0.040, dist[1], dist[2], 0.026, 0.030, "black_plastic", axis="x", segments=20, radius2=0.018)
    for i in range(4):
        u = -0.165 + i * 0.110
        if twin:
            pt = (u, 0.0, -0.018)
            g.cyl(u, 0.0, -0.022, 0.0125, 0.040, "cable_red", segments=14)
        else:
            pt = (u, 0.112, -0.066)
            g.cyl(u, 0.118, -0.080, 0.0125, 0.048, "cable_red", segments=14, rot=RX(math.radians(-40)))
        a = 2 * math.pi * i / 4 + 0.6
        g.tube([pt, (u - 0.022, pt[1] + (0.020 if not twin else 0.0), pt[2] + 0.036), (-0.200, pt[1] * 0.8 + 0.010 * i, 0.012 + 0.008 * i),
                (dist[0] - 0.030, dist[1] + math.cos(a) * 0.016, dist[2] + 0.030 + 0.010 * i), (dist[0] - 0.050, dist[1] + math.cos(a) * 0.014, dist[2] + math.sin(a) * 0.014)],
               0.0042, "cable_red", sides=6)

    # Alternateur et courroie
    alt = Part("alternator")
    g = Frame(alt, f.o, lengthwise)
    au, av, aw = L / 2 - 0.045, 0.185, -0.235
    g.cyl(au, av, aw, 0.066, 0.115, "aluminium", axis="x", segments=30)
    for i in range(10):
        a = 2 * math.pi * i / 10
        g.box(au + 0.058, av + math.cos(a) * 0.045, aw + math.sin(a) * 0.045, 0.004, 0.008, 0.022, "liner", rot=RX(a))
    g.cyl(pu, av, aw, 0.033, 0.026, "rim_dark", axis="x", segments=26)
    g.cyl(pu - 0.030, av, aw, 0.012, 0.060, "chrome", axis="x", segments=14)
    belt = belt_loop([(0.0, -0.385, 0.066), (av, aw, 0.033)])
    ring = [(pu, v, w) for v, w in belt]
    verts, faces = [], []
    for u, v, w in ring:
        for du in (-0.0085, 0.0085):
            verts.append(tuple(g.at(u + du, v, w)))
    m = len(ring)
    for i in range(m):
        j = (i + 1) % m
        faces.append([2 * i, 2 * i + 1, 2 * j + 1, 2 * j])
        faces.append([2 * i + 1, 2 * i, 2 * j, 2 * j + 1])
    alt.add(verts, faces, "rubber")

    # Batterie sur son bac
    batt = Part("battery")
    bx = half - 0.140
    by = yc + 0.135 if not lengthwise else yc + 0.120
    bz = min(roof(by + 0.09), b.skin_z(bx, by + 0.09)) - 0.055
    batt.box((bx, by, bz - 0.090), (0.235, 0.170, 0.165), "battery_case", bevel=0.008)
    batt.box((bx, by, bz - 0.004), (0.228, 0.163, 0.016), "battery_case", bevel=0.005)
    batt.box((bx, by - 0.0855, bz - 0.085), (0.150, 0.002, 0.075), "tag_yellow")
    batt.box((bx, by + 0.0855, bz - 0.085), (0.150, 0.002, 0.075), "tag_yellow")
    for i in range(6):
        batt.cylinder((bx - 0.082 + i * 0.033, by - 0.020, bz + 0.005), 0.0105, 0.007, "rim_dark", segments=16)
    for s, mat in ((-1, "rim_dark"), (1, "cable_red")):
        batt.cylinder((bx + s * 0.080, by + 0.045, bz + 0.012), 0.0105, 0.024, "chrome", segments=16)
        batt.box((bx + s * 0.080, by + 0.047, bz + 0.015), (0.036, 0.050, 0.020), mat, bevel=0.006)
        batt.tube(smooth_line([(bx + s * 0.080, by + 0.070, bz + 0.016), (bx + s * 0.070, by + 0.130, bz + 0.010),
                               (bx - 0.040 + s * 0.03, by + 0.150, bz - 0.090), (bx - 0.120, by + 0.140, bz - 0.200)]), 0.0065,
                  "cable_red" if s > 0 else "rubber", sides=7)
    batt.box((bx, by + 0.092, bz - 0.150), (0.090, 0.016, 0.030), "rim_dark", bevel=0.004)

    # Radiateur : faisceau, caisses à eau, ventilateur, durites
    rad = Part("radiator")
    ry = yf - 0.030
    rz0, rz1 = floor + 0.045, top_front - 0.045
    rh, rw = rz1 - rz0, min(0.60, half * 1.25)
    rm = (rz0 + rz1) / 2
    rad.box((0, ry, rm), (rw, 0.028, rh), "radiator_metal")
    for i in range(24):
        rad.box((0, ry - 0.0148, rz0 + 0.008 + i * (rh - 0.016) / 23), (rw * 0.99, 0.002, 0.0032), "aluminium")
    for s in (-1, 1):
        rad.box((s * (rw / 2 + 0.018), ry, rm), (0.042, 0.045, rh + 0.01), "black_plastic", bevel=0.010)
    fr = min(rh * 0.44, 0.150)
    fx = -rw * 0.16
    rad.torus((fx, ry - 0.050, rm), fr + 0.008, 0.012, "black_plastic", axis="y", seg=36, sub=8)
    rad.cylinder((fx, ry - 0.052, rm), 0.040, 0.050, "black_plastic", axis="y", segments=22)
    for i in range(7):
        a = 2 * math.pi * i / 7
        rot = Matrix.Rotation(-a, 3, "Y") @ RX(0) @ Matrix.Rotation(math.radians(28), 3, "X")
        rad.box((fx + math.cos(a) * fr * 0.62, ry - 0.052, rm + math.sin(a) * fr * 0.62), (fr * 0.74, 0.005, 0.052), "rim_dark", bevel=0.002, rot=rot)
    for a in (0.4, 2.0, 3.6, 5.2):
        rad.segment((fx + math.cos(a) * 0.03, ry - 0.070, rm + math.sin(a) * 0.03), (fx + math.cos(a) * fr, ry - 0.062, rm + math.sin(a) * fr), 0.004, "rim_dark", sides=5)
    cap = (rw / 2 + 0.018, ry, rz1 + 0.016)
    rad.cylinder(cap, 0.024, 0.020, "aluminium", segments=24)
    side = 1.0
    target = f.at(-L / 2 + 0.03, 0.10, -0.115) if not lengthwise else f.at(L / 2 - 0.02, 0.05, -0.115)
    rad.tube(smooth_line([(side * (rw / 2 + 0.010), ry - 0.020, rz1 - 0.035), (side * (rw / 2 - 0.02), ry - 0.085, rz1 - 0.030),
                          ((target.x + side * rw / 2) / 2, (target.y + ry) / 2 + 0.02, rz1 - 0.020), tuple(target)]), 0.0195, "rubber", sides=12)
    low = f.at(L / 2 - 0.05, 0.13, -0.33)
    rad.tube(smooth_line([(-(rw / 2 + 0.005), ry - 0.020, rz0 + 0.035), (-(rw / 2 - 0.02), ry - 0.080, rz0 + 0.030),
                          ((low.x - rw / 2) / 2, (low.y + ry) / 2, rz0 + 0.050), tuple(low)]), 0.0195, "rubber", sides=12)

    # Filtre à air : boîtier, couvercle nervuré, manchon vers l'admission
    filt = Part("air_filter")
    ax, ay = -(half - 0.165), yf - 0.275 if not lengthwise else yf - 0.300
    az = min(roof(ay + 0.10), b.skin_z(-ax + 0.08, ay + 0.10)) - 0.045
    if lengthwise:
        ax = half - 0.155
    filt.box((ax, ay, az - 0.105), (0.215, 0.200, 0.110), "black_plastic", bevel=0.020)
    filt.box((ax, ay, az - 0.030), (0.222, 0.207, 0.050), "black_plastic", bevel=0.018)
    for i in range(5):
        filt.box((ax - 0.072 + i * 0.036, ay, az - 0.004), (0.009, 0.150, 0.008), "black_plastic", bevel=0.003)
    for sx_, sy_ in ((-1, 0.3), (1, 0.3), (0, 1), (0, -1)):
        filt.box((ax + sx_ * 0.113, ay + sy_ * 0.106, az - 0.052), (0.014, 0.014, 0.036), "chrome", bevel=0.002)
    goal = f.at(-0.265, way * 0.192, 0.004)
    start = Vector((ax, ay - 0.105, az - 0.055)) if not lengthwise else Vector((ax - 0.108, ay - 0.04, az - 0.050))
    mid = (start + goal) / 2 + Vector((0, 0, 0.035))
    line = smooth_line([tuple(start), tuple(start + (Vector((0, -0.07, 0.012)) if not lengthwise else Vector((-0.06, 0, 0.012)))), tuple(mid), tuple(goal)], 9)
    filt.tube(line, 0.034, "rubber", sides=16)
    for i in range(3, len(line) - 3, 2):
        d = (Vector(line[i + 1]) - Vector(line[i - 1])).normalized()
        filt.torus(Vector(line[i]), 0.034, 0.0034, "rubber", axis="z", seg=18, sub=5, rot=Vector((0, 0, 1)).rotation_difference(d).to_matrix())

    # Turbo : volutes, tuyaux polis, tuyau d'huile
    turbo = Part("turbo")
    g = Frame(turbo, f.o, lengthwise)
    tv, tw_ = 0.235, -0.215
    for u, mat, r0 in ((-0.060, "cast_iron", 0.052), (0.045, "aluminium", 0.056)):
        for i in range(30):
            a0, a1 = 2 * math.pi * i / 30, 2 * math.pi * (i + 1) / 30
            r = 0.020 + 0.016 * i / 30
            p0 = g.at(u, tv + math.cos(a0) * r0, tw_ + math.sin(a0) * r0)
            p1 = g.at(u, tv + math.cos(a1) * r0, tw_ + math.sin(a1) * r0)
            turbo.segment(p0, p1, r, mat, sides=12)
        g.cyl(u + (0.030 if u > 0 else -0.030), tv, tw_, 0.036, 0.045, mat, axis="x", segments=26)
    g.cyl(-0.008, tv, tw_, 0.030, 0.090, "cast_iron", axis="x", segments=22)
    g.cyl(0.079, tv, tw_, 0.029, 0.012, "liner", axis="x", segments=24)
    g.cyl(0.082, tv, tw_, 0.009, 0.016, "chrome", axis="x", segments=12)
    g.tube([(0.050, tv + 0.060, tw_ + 0.020), (0.120, tv + 0.050, tw_ + 0.110), (0.080, 0.110, 0.045), (-0.080, -0.030, 0.062), (-0.245, way * 0.150, 0.040)], 0.0260, "chrome", sides=16)
    g.tube([(-0.008, tv, tw_ + 0.028), (0.010, tv - 0.030, tw_ + 0.090), (0.040, 0.110, -0.100)], 0.005, "aluminium", sides=8)
    g.box(-0.110, tv + 0.010, tw_ + 0.050, 0.050, 0.050, 0.040, "aluminium", bevel=0.012)

    car.info["engine"] = [f.o.x, f.o.z, -f.o.y]
    return [bay, eng, plugs, batt, rad, filt, alt, turbo]


def belt_loop(pulleys, n=16):
    """Tracé d'une courroie autour de deux poulies (v, w, rayon)."""
    (v0, w0, r0), (v1, w1, r1) = pulleys
    d = math.hypot(v1 - v0, w1 - w0)
    base = math.atan2(w1 - w0, v1 - v0)
    off = math.acos(max(-1.0, min(1.0, (r0 - r1) / d)))
    out = []
    for i in range(n + 1):
        a = base + off + (2 * math.pi - 2 * off) * i / n
        out.append((v0 + math.cos(a) * r0, w0 + math.sin(a) * r0))
    for i in range(n + 1):
        a = base - off + 2 * off * i / n
        out.append((v1 + math.cos(a) * r1, w1 + math.sin(a) * r1))
    return out


def build_boot(car):
    """Coffre : moquette, côtés, roue de secours sous le tapis."""
    c, k, b = car.c, car.k, car.b
    part = Part("boot")
    y0 = k["cabin_back"] - 0.02
    y1 = c["tail"] + 0.13
    floor = 0.40
    w = c["track"] / 2 - c["tire_w"] / 2 - 0.075
    wide = min(car.half(y1 + 0.05, 0.62), car.half(b.axles[1] - 0.45, 0.62)) - 0.10
    part.box((0, (y0 + y1) / 2, floor), (w * 2, y0 - y1, 0.020), "carpet")
    ztop = car.belt(y1) - 0.075
    ztop = min(ztop, k["lid_high"] - 0.09)
    out0, out1 = car.half(y0, ztop) - 0.07, car.half(y1, ztop) - 0.07
    wide = min(wide, out1 - 0.02)
    for way in (1, -1):
        part.quad([(way * w, y0, floor), (way * w, y1, floor), (way * wide, y1, ztop), (way * w, y0, ztop)], "carpet", toward=(0, (y0 + y1) / 2, 0.7))
        part.quad([(way * w, y0, ztop), (way * wide, y1, ztop), (way * out1, y1, ztop + 0.004), (way * out0, y0, ztop + 0.004)],
                  "carpet", toward=(way * w, y0, 9))
    low = k["lid_low"] - 0.012
    part.quad([(-wide, y1, floor), (wide, y1, floor), (wide, y1, low), (-wide, y1, low)], "carpet", toward=(0, 9, 0.6))
    ye = b.skin_y(wide, low, -1) + 0.014
    if ye < y1:
        part.quad([(-wide, y1, low), (wide, y1, low), (wide, ye, low), (-wide, ye, low)], "black_plastic", toward=(0, y1, 9))
    if not car.hatch:
        part.quad([(-w, y0, floor), (w, y0, floor), (w, y0, ztop), (-w, y0, ztop)], "carpet", toward=(0, -9, 0.6))
    part.box((0, (y0 + y1) / 2, floor + 0.013), (0.62, min(0.50, y0 - y1 - 0.12), 0.012), "carpet", bevel=0.005)
    part.box((0, y1 + 0.20, floor + 0.022), (0.07, 0.022, 0.006), "chrome", bevel=0.002)
    return part


def build_underside(car):
    """Pot d'échappement (démontable) ; le plancher va avec la caisse."""
    c, k = car.c, car.k
    tail = c["tail"]
    ex = Part("exhaust")
    tips = k.get("tips", (0.42,))
    for x in tips:
        y = car.b.skin_y(x, 0.30, -1)
        ex.cylinder((x, y + 0.055, 0.262), 0.0285, 0.190, "chrome", axis="y", segments=24)
        ex.cylinder((x, y + 0.055, 0.262), 0.0235, 0.194, "liner", axis="y", segments=24)
        ex.torus((x, y - 0.040, 0.262), 0.0275, 0.003, "chrome", axis="y", seg=24, sub=6)
    ym = tail + 0.36
    cushion(ex, (0.36, ym, 0.255), (0.36, 0.36, 0.150), "aluminium", power=0.45, nu=30, nv=14)
    for dy in (-0.10, 0.10):
        ex.box((0.36, ym + dy, 0.255), (0.372, 0.010, 0.158), "rim_dark", bevel=0.004)
    ra, fa = car.b.axles[1], car.b.axles[0]
    line = smooth_line([(0.24, ym + 0.17, 0.235), (0.12, ra + 0.02, 0.290), (0.07, ra + 0.38, 0.205), (0.04, (ra + fa) / 2, 0.180), (0.02, fa - 0.40, 0.180), (0.0, fa - 0.12, 0.260)])
    ex.tube(line, 0.0240, "cast_iron", sides=12)
    cushion(ex, (0.05, (ra + fa) / 2 + 0.25, 0.180), (0.150, 0.34, 0.085), "cast_iron", power=0.5, nu=22, nv=10)
    # plancher de caisse (ajouté à la coque)
    body = car.floor = Part("floor")
    ya, yb = tail + 0.30, c["nose"] - 0.40
    inner = c["track"] / 2 - c["tire_w"] / 2 - 0.05
    body.box((0, (ya + yb) / 2, 0.212), (inner * 2, yb - ya, 0.020), "liner")
    r = car.b.arch_r + 0.02
    wmid = car.half(0.0, 0.25) - 0.03
    body.box((0, (ra + fa) / 2, 0.205), (wmid * 2, fa - ra - 2 * r, 0.018), "liner")
    return ex
