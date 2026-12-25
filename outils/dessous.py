"""Ce qu'on découvre quand une pièce manque : traverses, doublures d'aile, montants de porte, faisceaux.

Chaque pièce « sous_<emplacement> » n'apparaît dans le jeu que si l'emplacement est vide.
"""
import math

import bpy  # doit être importé avant bmesh
import numpy as np
from mathutils import Matrix, Vector

SHEET = "bay_paint"      # tôle intérieure : couleur de caisse, sans vernis
COVERED = ("bumper_f", "bumper_r", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr",
           "headlight_l", "headlight_r", "taillight_l", "taillight_r", "hood", "trunk")


def rail(part, points, wide, high, mat, up=(0, 0, 1), groove=0.0):
    """Profilé rectangulaire le long d'une ligne ; groove : creux au milieu de la face avant."""
    pts = [Vector(p) for p in points]
    up = Vector(up)
    verts, faces = [], []
    ring = [(-0.5, -0.5), (0.5, -0.5), (0.5, -0.18), (0.5 - groove, -0.10), (0.5 - groove, 0.10), (0.5, 0.18), (0.5, 0.5), (-0.5, 0.5)]
    m = len(ring)
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        out = up.cross(d).normalized()
        v = d.cross(out).normalized()
        for a, b in ring:
            verts.append(tuple(p + out * (a * wide) + v * (b * high)))
    for i in range(len(pts) - 1):
        for j in range(m):
            k = (j + 1) % m
            faces.append([i * m + j, i * m + k, (i + 1) * m + k, (i + 1) * m + j])
    faces.append([j for j in range(m)][::-1])
    faces.append([(len(pts) - 1) * m + j for j in range(m)])
    # le sens dépend de l'orientation de la ligne : on compare avec le centre
    from pieces import newell
    n = newell([Vector(verts[i]) for i in faces[0]])
    c = sum((Vector(verts[i]) for i in faces[0]), Vector()) / 4
    if n.dot(c - pts[0]) < 0:
        faces = [f[::-1] for f in faces]
    part.add(verts, faces, mat)


def sheet(part, grid, mat, toward, both=False):
    """Tôle quadrillée : grid[i][j] = point ; tournée vers « toward » (fonction du centre)."""
    from pieces import newell
    rows, cols = len(grid), len(grid[0])
    verts = [tuple(p) for row in grid for p in row]
    faces = []
    for i in range(rows - 1):
        for j in range(cols - 1):
            f = [i * cols + j, i * cols + j + 1, (i + 1) * cols + j + 1, (i + 1) * cols + j]
            pts = [Vector(verts[k]) for k in f]
            n = newell(pts)
            if n.length < 1e-7:
                continue
            c = sum(pts, Vector()) / 4
            if n.dot(Vector(toward) - c) < 0:
                f.reverse()
            faces.append(f)
    part.add(verts, faces, mat)
    if both:
        part.add(verts, [f[::-1] for f in faces], mat)


def bolt(part, at, axis="z", r=0.0075, h=0.007):
    part.cylinder(at, r * 1.5, h * 0.35, "rim_dark", axis=axis, segments=12)
    part.cylinder(at, r, h, "chrome", axis=axis, segments=6)


def wire(part, points, mat, radius=0.0026):
    from habitacle import smooth_line
    part.tube(smooth_line([tuple(p) for p in points], 8), radius, mat, sides=5)


def loose_plug(part, start, edge, drop, rng, colors=("cable_red", "rubber", "tag_yellow")):
    """Fils coupés qui pendent, avec leur connecteur au bout."""
    start, edge = Vector(start), Vector(edge)
    end = edge + Vector((rng.uniform(-0.03, 0.03), rng.uniform(0.004, 0.012), -drop))
    for i, mat in enumerate(colors):
        s = Vector(((i - 1) * 0.006, 0, 0))
        wire(part, [start + s, (start + edge) / 2 + s + Vector((0, 0, 0.022)), edge + s * 0.8 + Vector((0, 0, 0.006)),
                    (edge + end) / 2 + s * 0.7 + Vector((0.004 * i, 0.004, 0)), end + s * 0.6], mat)
    part.box(tuple(end + Vector((0, 0, -0.012))), (0.024, 0.016, 0.028), "lamp_shell", bevel=0.003)
    part.box(tuple(end + Vector((0, 0, -0.028))), (0.018, 0.010, 0.006), "liner", bevel=0.001)


def front(car, rng):
    b, c, k = car.b, car.c, car.k
    part = car.part("sous_bumper_f")
    low = c["bump_f"]["z"] + 0.020
    half = c["track"] / 2 - c["tire_w"] / 2 - 0.052
    skin = lambda x, z: b.skin_y(min(abs(x), 0.80), z)
    zb = low - 0.120
    # traverse de choc cintrée, sur ses deux absorbeurs
    xs = np.linspace(-(half + 0.055), half + 0.055, 17)
    rail(part, [(x, skin(x, zb) - 0.078, zb) for x in xs], 0.036, 0.100, "cast_iron", groove=0.32)
    yf = b.skin_y(0.0, 0.62) - 0.115
    for way in (1, -1):
        x = way * (half - 0.055)
        y1 = skin(x, zb) - 0.094
        part.box((x, (yf + 0.03 + y1) / 2, zb), (0.082, max(0.04, y1 - yf - 0.03), 0.082), SHEET, bevel=0.008)
        part.box((x, y1 - 0.004, zb), (0.125, 0.008, 0.120), SHEET, bevel=0.003)
        for dx, dz in ((-0.048, 0.044), (0.048, 0.044), (-0.048, -0.044), (0.048, -0.044)):
            bolt(part, (x + dx, y1 + 0.003, zb + dz), "y")
        # patte de fixation du bouclier contre l'aile
        z = low - 0.045
        ye = b.axles[0] + b.arch_r + 0.045
        xe = b.skin_x(ye, z) - 0.032
        part.box((way * xe, ye + 0.02, z), (0.006, 0.090, 0.050), SHEET, bevel=0.002)
        bolt(part, (way * (xe + 0.005), ye + 0.04, z), "x")
    # tôle de face avant : bandeau sous la calandre, joues de part et d'autre du radiateur
    xs = np.linspace(-(half + 0.10), half + 0.10, 23)
    back = lambda x, z: skin(x, min(z, low)) - 0.055
    sheet(part, [[(x, back(x, low) + (0.030 if i == 0 else 0.0), z) for x in xs] for i, z in enumerate((low + 0.004, low - 0.004, low - 0.060))],
          SHEET, (0, 99, low))
    sheet(part, [[(x, back(x, low) - d, low - 0.060) for x in xs] for d in (0.0, 0.055)], SHEET, (0, 0, -99))
    xr = min(0.30, half * 0.6)
    for way in (1, -1):
        cols = np.linspace(xr, half + 0.10, 8)
        rows = np.linspace(low - 0.055, 0.262, 7)
        sheet(part, [[(way * x, back(x, low) - 0.050 - 0.012 * math.sin(7 * i / 6 * math.pi) * (j in (2, 3, 4)), z)
                      for j, x in enumerate(cols)] for i, z in enumerate(rows)], SHEET, (0, 99, 0.4))
        sheet(part, [[(way * xr, back(xr, low) - 0.050 - d, z) for z in rows] for d in (0.0, 0.075)], SHEET, (0, 9, 0.4))
        # joue latérale : ferme le vide devant le passage de roue
        xo = half + 0.10
        sheet(part, [[(way * xo, y, z) for y in np.linspace(back(xo, low) - 0.050, b.axles[0] + b.arch_r * 0.80, 5)]
                     for z in (low + 0.01, 0.42, 0.262)], "black_plastic", (way * 9, b.axles[0] + 0.5, 0.4))
    # traverse basse, crochet de remorquage
    xs = np.linspace(-(half + 0.09), half + 0.09, 15)
    rail(part, [(x, back(x, low) - 0.040, 0.250) for x in xs], 0.070, 0.050, SHEET, groove=0.12)
    x = half * 0.70
    part.torus((x, back(x, low) + 0.012, 0.236), 0.026, 0.0065, "cast_iron", axis="x", seg=20, sub=7)
    # avertisseur, son support et ses fils
    x = -(half - 0.17)
    y = back(x, low) + 0.020
    part.cylinder((x, y, low - 0.150), 0.044, 0.026, "rim_dark", axis="y", segments=26)
    part.cylinder((x, y + 0.014, low - 0.150), 0.034, 0.008, "liner", axis="y", segments=22)
    part.torus((x, y + 0.014, low - 0.150), 0.038, 0.003, "chrome", axis="y", seg=24, sub=5)
    part.box((x, y - 0.012, low - 0.090), (0.022, 0.004, 0.075), "cast_iron")
    wire(part, [(x + 0.01, y - 0.02, low - 0.150), (x + 0.07, y - 0.012, low - 0.110), (x + 0.16, y - 0.018, low - 0.075), (x + 0.30, y - 0.030, low - 0.070)], "rubber", 0.0034)
    # connecteurs des clignotants ou antibrouillards arrachés
    for way in (1, -1):
        x = way * (half - 0.03)
        y = back(x, low)
        loose_plug(part, (x, y - 0.030, low - 0.050), (x + way * 0.02, y + 0.012, low - 0.075), rng.uniform(0.06, 0.13), rng, ("rubber", "tag_yellow"))


def rear(car, rng):
    b, c = car.b, car.c
    part = car.part("sous_bumper_r")
    low = c["bump_r"]["z"] + 0.020
    skin = lambda x, z: b.skin_y(min(abs(x), 0.80), z, -1)
    wide = min(0.72, b.skin_x(b.axles[1] - b.arch_r - 0.09, 0.45) - 0.055)
    xs = np.linspace(-wide, wide, 25)
    zs = [low + 0.004, low - 0.006, low - 0.075, low - 0.085, 0.330, 0.300]
    dy = [0.030, 0.052, 0.054, 0.066, 0.070, 0.085]
    sheet(part, [[(x, skin(x, low) + d, z) for x in xs] for z, d in zip(zs, dy)], SHEET, (0, -99, 0.45))
    for way in (1, -1):
        x = way * wide
        sheet(part, [[(x, y, z) for y in np.linspace(skin(x, low) + 0.060, b.axles[1] - b.arch_r * 0.80, 4)] for z in (low, 0.300)], SHEET, (way * 9, -3, 0.4))
        for f in (0.30, 0.62):
            part.box((way * wide * f, skin(wide * f, low) + 0.062, (low + 0.30) / 2 - 0.02), (0.050, 0.014, low - 0.36), SHEET, bevel=0.006)
        # passe-fil et aérateur de coffre
        part.box((way * wide * 0.80, skin(wide * 0.8, low) + 0.060, low - 0.150), (0.110, 0.012, 0.070), "black_plastic", bevel=0.004)
        for i in range(4):
            part.box((way * wide * 0.80, skin(wide * 0.8, low) + 0.0525, low - 0.127 - i * 0.015), (0.098, 0.004, 0.006), "liner")
        loose_plug(part, (way * wide * 0.44, skin(wide * 0.44, low) + 0.058, low - 0.105), (way * wide * 0.45, skin(wide * 0.45, low) + 0.040, low - 0.110),
                   rng.uniform(0.05, 0.10), rng, ("rubber", "cable_red"))
    zb = low - 0.130
    rail(part, [(x, skin(x, zb) + 0.055, zb) for x in np.linspace(wide * 0.90, -wide * 0.90, 17)], 0.030, 0.080, "cast_iron", groove=0.30)
    # cuve de roue de secours
    y = c["tail"] + 0.46
    part.cylinder((0, y, 0.262), 0.300, 0.130, SHEET, segments=36, radius2=0.315)
    part.torus((0, y, 0.205), 0.200, 0.008, SHEET, seg=32, sub=6)


def wing(car, way, tag, rng):
    b, c, k = car.b, car.c, car.k
    part = car.part("sous_fender_" + tag)
    half = c["track"] / 2 - c["tire_w"] / 2 - 0.045
    fa = b.axles[0]
    r = b.arch_r + 0.010
    yc = c["windshield"]["base"][0] + 0.030
    yf = b.skin_y(0.0, 0.62) - 0.065
    y0, slope = k["door_front"]
    deep = 0.095
    top = lambda y: min(b.skin_z(half + 0.06, y), car.belt(y0) + 0.030) - 0.050
    edge = lambda y: max(half + 0.015, car.half(y, min(0.72, top(y))) - 0.050)
    # doublure d'aile : au-dessus et de part et d'autre du passage de roue
    ys = np.linspace(y0 + deep - 0.030, yf, 28)
    low = [b.arch_z + math.sqrt(max(0.0, r * r - (y - fa) ** 2)) if abs(y - fa) < r else 0.240 for y in ys]
    rows = []
    for t in (0.0, 0.30, 0.62, 0.86, 1.0):
        rows.append([(way * (half + 0.012 + 0.010 * math.sin(math.pi * t)), y, z0 + (top(y) - z0) * t) for y, z0 in zip(ys, low)])
    sheet(part, rows, SHEET, (way * 9, fa, 0.6))
    # dessus du passage de roue, vu de dehors
    arc = [math.pi * t / 24 * 1.12 - 0.19 for t in range(25)]
    line = [(fa - r * math.cos(a), max(0.180, b.arch_z + r * math.sin(a))) for a in arc]
    outer = [b.skin_x(y, max(z, 0.2)) - 0.030 for y, z in line]
    grid = [[(way * (half + (xo - half) * f), y, z) for (y, z), xo in zip(line, outer)] for f in (0.0, 0.34, 0.67, 1.0)]
    verts = [tuple(p) for row in grid for p in row]
    n = len(line)
    faces = []
    for i in range(3):
        for j in range(n - 1):
            f = [i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j]
            p = [Vector(verts[q]) for q in f]
            from pieces import newell
            out = sum(p, Vector()) / 4 - Vector((way * half, fa, b.arch_z))
            out.x = 0
            faces.append(f if newell(p).dot(out) > 0 else f[::-1])
    part.add(verts, faces, "black_plastic")
    # renfort supérieur, avec les vis de l'aile
    ys = np.linspace(yc + 0.02, b.skin_y(half + 0.06, 0.66) - 0.13, 12)
    rail(part, [(way * (edge(y) - 0.022), y, top(y) - 0.030) for y in ys], 0.050, 0.056, SHEET)
    for y in ys[1::3]:
        bolt(part, (way * (edge(y) - 0.022), y, top(y) + 0.0005))
    # pied avant : charnières, marche de bas de caisse
    line = lambda z: y0 + slope * (z - 0.6)
    zs = np.linspace(float(b.sill(np.array([y0]))[0]) + 0.03, car.belt(y0) - 0.015, 9)
    side = lambda y, z: b.skin_x(y, z) - 0.042
    sheet(part, [[(way * side(line(z) + d, z), line(z) + d, z) for z in zs] for d in (-0.030, 0.012, deep)], SHEET, (way * 9, y0, 0.5))
    sheet(part, [[(way * x, line(z) + deep, z) for z, x in zip(zs, [half + 0.012 + (side(line(q) + deep, q) - half - 0.012) * f for q in zs])]
                 for f in (0.0, 0.5, 1.0)], SHEET, (way * half, y0 + 9, 0.5))
    for z in (zs[0] + 0.14, zs[-1] - 0.13):
        x = side(line(z) + 0.03, z)
        part.box((way * (x + 0.007), line(z) + 0.040, z), (0.014, 0.062, 0.058), SHEET, bevel=0.004)
        part.cylinder((way * (x + 0.016), line(z) + 0.012, z), 0.0085, 0.070, "rim_dark", segments=14)
        for dz in (-0.018, 0.018):
            bolt(part, (way * (x + 0.016), line(z) + 0.052, z + dz), "x")
    # fil du répétiteur
    y = fa - b.arch_r * 0.72
    loose_plug(part, (way * (half + 0.05), y, 0.690), (way * (edge(y) - 0.020), y + 0.01, 0.700), 0.075, rng, ("rubber", "tag_yellow"))


def door_frame(car, region, window, handle, side, way, name):
    """Encadrement de porte : feuillure, joint, gâche et charnières."""
    b, k, p = car.b, car.k, car.p
    part = car.part(name)
    faces = [f for r in [region, handle, "gap:" + region] + window for f in p.faces(r)]
    shift = np.array([-0.085, 0.0, 0.0])
    p.walls(part, faces, SHEET, shift, side)
    used = sorted({i for f in faces for i in f})
    local = {g: q for q, g in enumerate(used)}
    m = np.array([way, 1.0, 1.0])
    rim = p._border([[local[i] for i in f] for f in faces], used, side, 1.0)
    q = p.v[used]
    edges = [(Vector((q[a] + shift * 0.92) * m), Vector((q[e] + shift * 0.92) * m), Vector((way, 0, 0))) for a, e, _ in rim]
    part.seal(edges, 0.0085, "rubber", 0.0)
    ys = q[:, 1]
    low = [q[a] for a, _, _ in rim if q[a][2] < car.belt(float(q[a][1])) - 0.10]
    back = min(low, key=lambda v: v[1] + abs(v[2] - 0.66) * 0.4)
    y, z = float(back[1]), float(back[2])
    x = b.skin_x(y, z) - 0.045
    part.box((way * x, y + 0.004, z), (0.060, 0.006, 0.070), "cast_iron", bevel=0.002)
    part.tube([(way * (x + 0.014), y + 0.006, z - 0.018), (way * (x + 0.014), y + 0.040, z - 0.018), (way * (x + 0.014), y + 0.040, z + 0.018),
               (way * (x + 0.014), y + 0.006, z + 0.018)], 0.0048, "chrome", sides=8)
    front_edge = max(low, key=lambda v: v[1] - abs(v[2] - 0.6) * 0.2)
    for z in (0.42, car.belt(float(front_edge[1])) - 0.16):
        y = float(front_edge[1]) - 0.012
        x = b.skin_x(y, z) - 0.040
        part.box((way * x, y, z), (0.052, 0.016, 0.058), SHEET, bevel=0.004)
        part.cylinder((way * (x + 0.030), y - 0.006, z), 0.0085, 0.070, "rim_dark", segments=14)


def lamp_hole(car, side, way, tag, rng, front_end):
    """Logement d'une optique : tôle emboutie, fond noir et faisceau débranché."""
    b, k, p = car.b, car.k, car.p
    region = "headlight" if front_end else "taillight"
    part = car.part(f"sous_{region}_{tag}")
    faces = p.faces(region)
    sign = -1.0 if front_end else 1.0
    lip, deep = np.array([0.0, sign * 0.026, 0.0]), np.array([0.0, sign * (0.150 if front_end else 0.085), 0.0])
    p.walls(part, faces, SHEET, lip, side)
    moved = lambda f: (lambda q, n: q + f)
    used = sorted({i for f in faces for i in f})
    center = p.v[used].mean(axis=0)
    # rebord intérieur : la découpe est un peu plus petite que l'optique
    ring = p._border([[used.index(i) for i in f] for f in faces], used, side, 1.0)
    m = np.array([way, 1.0, 1.0])
    q = p.v[used]
    inside = q + lip
    small = inside + (center + lip - inside) * np.array([0.10, 0.0, 0.16])
    for a, e, _ in ring:
        part.quad([tuple(v * m) for v in (inside[a], inside[e], small[e], small[a])], SHEET, toward=(way * center[0], center[1] - sign * 9, center[2]))
        part.quad([tuple(v * m) for v in (small[a], small[e], small[e] + deep, small[a] + deep)], "liner", toward=tuple(center * m))
    p.emit(part, faces, "liner", side, push=moved(lip + deep))
    lo, hi = q.min(axis=0), q.max(axis=0)
    xm, zm = float(center[0]), float(center[2])
    y0 = float(center[1])
    plate = y0 + sign * 0.075
    if front_end:
        # support d'optique resté en place, vis de réglage, connecteur qui pend
        x0, x1 = float(lo[0]) + 0.025, float(hi[0]) - 0.025
        while x1 > xm and b.skin_y(x1, zm) - 0.035 < plate:      # l'aile s'arrondit : la barre reste à l'intérieur
            x1 -= 0.005
        part.box((way * (x0 + x1) / 2, plate, zm), (x1 - x0, 0.006, 0.020), SHEET, bevel=0.002)
        for x in (x0 + 0.020, x1 - 0.025):
            part.cylinder((way * x, plate + 0.016, zm + 0.012), 0.006, 0.030, "tag_yellow", axis="y", segments=10)
        x = xm - 0.05
        ye = b.skin_y(x, float(lo[2]) - 0.006) + 0.006
        loose_plug(part, (way * x, plate - 0.02, zm), (way * x, ye, float(lo[2]) - 0.002), 0.060, rng)
    else:
        n = car.b.normal(center[None])[0]
        tilt = Matrix.Rotation(way * math.atan2(float(n[0]), -float(n[1])), 3, "Z")
        part.box((way * xm, y0 + 0.056, zm), ((hi[0] - lo[0]) * 0.60, 0.008, (hi[2] - lo[2]) * 0.52), "lamp_shell", bevel=0.003, rot=tilt)
        for f in (0.25, 0.5, 0.75):
            d = (f - 0.5) * (hi[0] - lo[0]) * 0.80
            at = Vector((way * xm, y0 + 0.056, zm)) + tilt @ Vector((d, 0, 0))
            part.cylinder(tuple(at + tilt @ Vector((0, -0.012, 0))), 0.012, 0.016, "chrome", axis="y", segments=14)
            part.cylinder(tuple(at + tilt @ Vector((0, -0.026, 0))), 0.0085, 0.016, "bulb" if f != 0.5 else "liner", axis="y", segments=12)


def build(car):
    """Ajoute à la voiture toutes les pièces « sous_… »."""
    rng = np.random.default_rng(sum(map(ord, car.name)))
    front(car, rng)
    rear(car, rng)
    for side, way, tag in (("right", 1, "r"), ("left", -1, "l")):
        wing(car, way, tag, rng)
        door_frame(car, "door_f", ["win_f_rim", "win_f"], "handle", side, way, "sous_door_" + tag)
        if car.sedan:
            door_frame(car, "door_r", ["win_r_rim", "win_r"], "handle2", side, way, "sous_door_r" + tag)
        lamp_hole(car, side, way, tag, rng, True)
        lamp_hole(car, side, way, tag, rng, False)
