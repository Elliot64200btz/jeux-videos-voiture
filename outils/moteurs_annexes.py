"""Autour du moteur, ce qui dépend de sa taille : carter d'huile, admission et échappement d'origine, brides, courroie d'accessoires.

Le reste (turbos, radiateurs, bobines, silencieux…) est le même pour tous : voir moteurs_communs.py. Les tuyaux qui relient tout ça sont
tirés dans le jeu, d'un point d'ancrage à l'autre (projet/scripts/motor/motor_pipes.gd) ; ancres() donne ces points.
"""
import math

import numpy as np

import detail                             # charge Blender : doit précéder mathutils
import fonderie as fo
import moteurs_haut as haut
from mathutils import Vector
from detail import hull
from fonderie import Moule, Piece, any_of, arc, block, both, box, carve, drill, grown, join, minus, path, plate, prism, rod, turned
from moteurs_haut import heading, pose, ribbon, spot, wrap

ACCESSORY = 0.080                         # plan de la courroie d'accessoires, devant le bloc


def r5(*v):
    return [round(float(q), 5) for q in v]


def bouches(m, kind):
    """Sorties des conduits sur la bride, repère d'une rangée : [(u, v, z, rayon, demi-largeur)]."""
    rows = {}
    for k, i, line, r in haut.ports(m):
        if k == kind:
            rows.setdefault(i, []).append((line[3], r[-1]))
    out = []
    for i in sorted(rows):
        q = rows[i]
        zs = [p[0][2] for p in q]
        way = 1 if q[0][0][0] > 0 else -1
        out.append((way * (m.ua if way > 0 else m.ue), q[0][0][1], sum(zs) / len(zs), q[0][1], (max(zs) - min(zs)) / 2 + q[0][1]))
    return out


# --- carter d'huile -----------------------------------------------------------------------------------------------------------
def carter(m):
    """Trois carters : tôle emboutie, aluminium à ailes cloisonnées, carter sec tout plat."""
    B = m.B
    if m.kind == "H":
        top, wide, z0, z1 = -0.150, 0.105, m.zr + 0.03, m.zf - 0.02
    else:
        top, wide, z0, z1 = m.sk, m.W + 0.011, m.zr, m.zf
    long, mid = z1 - z0, (z0 + z1) / 2
    inner = wide - 0.016
    deep = getattr(m, "deep", 0.128 if m.kind != "H" else 0.085)
    # tôle d'origine : fond en pente, puits vers l'arrière
    for name, mat in (("carter", "acier_noir"), ("carter_cloisonne", "alu_fin"), ("carter_sec", "alu_fin")):
        fat = 0.030 if name == "carter_cloisonne" else 0.0
        h = 0.048 if name == "carter_sec" else deep
        lo, hi = (-wide - fat - 0.004, top - h - 0.004, z0 - 0.004), (wide + fat + 0.004, top + 0.002, z1 + 0.004)
        mo = Moule(lo, hi, 0.0026)
        soft = 0.013 if name == "carter" else 0.0045
        wall = 0.0034 if name == "carter" else 0.0046
        if name == "carter":
            line = [(z0 + 0.006, top + 0.02), (z0 + 0.006, top - h * 0.86), (z0 + 0.018, top - h), (z0 + 0.42 * long, top - h), (z0 + 0.56 * long, top - 0.044), (z1 - 0.012, top - 0.036), (z1 - 0.006, top + 0.02)]
        elif name == "carter_cloisonne":
            line = [(z0 + 0.004, top + 0.02), (z0 + 0.004, top - h), (z0 + 0.50 * long, top - h), (z0 + 0.60 * long, top - 0.046), (z1 - 0.004, top - 0.040), (z1 - 0.004, top + 0.02)]
        else:
            line = [(z0 + 0.004, top + 0.02), (z0 + 0.004, top - h), (z1 - 0.004, top - h), (z1 - 0.004, top + 0.02)]
        c = np.mean(line, 0)

        def body(g, line=line, name=name, h=h, fat=fat, soft=soft):
            """La forme pleine, rentrée de g."""
            side = [(-inner + g, top + 0.03), (inner - g, top + 0.03), (inner * (0.95 if name == "carter" else 1.0) - g, top - 0.03), (inner * (0.80 if name == "carter" else 0.97) - g, top - h + g), (-inner * (0.80 if name == "carter" else 0.97) + g, top - h + g), (-inner * (0.95 if name == "carter" else 1.0) + g, top - 0.03)]
            out = [both(prism(side, z0, z1, max(soft - g, 0.002)), prism(line, -1, 1, max(soft - g, 0.002), grow=-g, axis="x"))]
            if fat:                      # ailes : plus d'huile, qui ne fuit plus d'un bord à l'autre
                out.append(box((0, top - h + 0.035, z0 + 0.26 * long), (2 * (inner + fat) - 2 * g, 0.066 - 2 * g, 0.40 * long - 2 * g), max(0.004 - g, 0.0015)))
            return any_of(out)
        mo.add(body(0.0), 0)
        mo.add(box((0, top - 0.0025, mid), (2 * wide, 0.0052, long - 0.001), 0.0018), 0.004)
        if name == "carter":
            for z in np.linspace(z0 + 0.10 * long, z0 + 0.38 * long, 3):
                mo.add(box((0, top - h, z), (1.3 * inner, 0.0055, 0.009), 0.0025), 0.006)
        mo.cut(body(wall), 0.001)
        s = mo.solid(mat, 0.0004) - block((-1, top, -1), (1, top + 0.1, 1), "usine")
        p = Piece(name)
        p.light = 0.0008
        p.put(s)
        if name == "carter_cloisonne":     # cloisons et volets, vus par le dessus
            for z in np.linspace(z0 + 0.09 * long, z0 + 0.46 * long, 3):
                p.put(block((-inner + wall, top - h + wall - 0.001, z), (inner - wall, top - h + 0.062, z + 0.0022), "usine") - drill((-0.03, top - h + 0.02, z - 0.01), (-0.03, top - h + 0.02, z + 0.01), 0.013, "usine", seg=16) - drill((0.03, top - h + 0.02, z - 0.01), (0.03, top - h + 0.02, z + 0.01), 0.013, "usine", seg=16), refine=0)
            for a, b in ((-inner, z0 + 0.06 * long), (inner, z0 + 0.06 * long)):
                w = 1 if a > 0 else -1
                line_ = [(w * (inner + 0.001), top - h + 0.068, z0 + 0.065 * long), (w * (inner + 0.001), top - h + 0.068, z0 + 0.455 * long)]
                p.sweep(line_, 0.0021, "usine", sides=6, n=14, shake=None)
        if name == "carter_sec":
            for z in (z0 + 0.22 * long, z0 + 0.5 * long, z0 + 0.78 * long):
                p.lathe((inner - 0.004, top - h * 0.62, z), [(0.0125, 0.0), (0.0125, 0.012), (0.0105, 0.013), (0.0105, 0.020)], "anodise", axis="x", seg=16)
        # vis tout autour, bouchon de vidange
        step = 0.062
        for w in (-1, 1):
            for z in np.linspace(z0 + 0.012, z1 - 0.012, max(4, int(long / step))):
                p.bolt((w * (wide - 0.0062), top - 0.0052, z), (0, -1, 0), 0.0046, 0.0044, "zinc" if name != "carter" else "zinc_jaune", washer=False)
        for z in (z0 + 0.0065, z1 - 0.0065):
            for x in (-0.45 * wide, 0.45 * wide):
                p.bolt((x, top - 0.0052, z), (0, -1, 0), 0.0046, 0.0044, "zinc" if name != "carter" else "zinc_jaune", washer=False)
        if name != "carter_sec":
            p.bolt((0.35 * inner, top - h * 0.72, z0 + 0.005), (0, 0, -1), 0.0105, 0.009, "zinc")
        m.pieces[name] = p
    m.sump = (top, deep, wide, z0, z1)
    m.info["carter"] = r5(top, deep, wide, z0, z1)


# --- échappement d'origine -------------------------------------------------------------------------------------------------------
def collecteur(m):
    """Collecteur en fonte : un tube le long de la culasse. Sa sortie (coude, voir communs) se pose dessus, vers le haut ou le bas."""
    B = m.B
    rows = bouches(m, "e")
    plane, v = rows[0][0], rows[0][1]
    zs = [q[2] for q in rows]
    rl = 0.255 * B
    drop = (0.24 if not m.same else 0.62) * B
    axis = (plane - 0.026 - rl, v - drop)
    lo, hi = (axis[0] - rl - 0.012, axis[1] - rl - 0.012, min(zs) - 0.5 * B), (plane + 0.004, v + 0.36 * B, max(zs) + 0.5 * B)
    mo = Moule(lo, hi, fo.STEP)
    span = max(zs) - min(zs)
    for q in rows:
        u, v_, z, r, half = q
        mo.add(box((plane - 0.0045, v, z), (0.0095, 2 * r + 0.026, 2 * half + 0.022), 0.0035), 0.004)
        zi = z - math.copysign(min(0.16 * B, abs(z - np.mean(zs))), z - np.mean(zs)) if len(zs) > 1 else z
        for dz in ((-(half - r), half - r) if half > 1.1 * r else (0.0,)):          # un conduit par soupape, qui se rejoignent
            mo.add(path(*fo.bend([(plane - 0.004, v, z + dz), (plane - 0.024, v - 0.10 * drop, z + 0.8 * dz), (axis[0] + 0.004, axis[1] + 0.3 * rl, zi + 0.2 * dz)], [r + 0.0045, r + 0.005, rl * 0.86], 3)), 0.009)
    mo.add(path([(axis[0], axis[1], min(zs) + 0.05 * B), (axis[0], axis[1], max(zs) - 0.05 * B)], rl), 0.012)
    for k in (0, 1, 2) if len(zs) > 4 or m.kind == "L" else (0,):         # bossages où se pose le coude : au milieu, ou deux pour un double turbo
        z = np.mean(zs) + (0, -0.29, 0.29)[k] * (span + 0.6 * B)
        mo.add(rod((axis[0], axis[1], z - 0.022), (axis[0], axis[1], z + 0.022), rl + 0.0035, edge=0.004), 0.008)
    studs = [q for q in m.studs if q[0] < 0]
    for w, u, y, z in studs:
        near = min(rows, key=lambda q: abs(q[2] - z))
        mo.add(rod((plane, y, z), (plane - 0.0095, y, z), 0.0118, edge=0.002), 0.004)
        mo.add(box((plane - 0.0042, (y + v) / 2, (z + near[2]) / 2), (0.0084, abs(y - v) + 0.012, abs(z - near[2]) * 0.9), 0.003), 0.008)
    s = mo.solid("fonte_chaude", 0.0004)
    cut = [block((plane, -1, -2), (plane + 0.1, 1, 2), "usine")]
    for u, v_, z, r, half in rows:
        for dz in ((-(half - r), half - r) if half > 1.1 * r else (0.0,)):
            cut.append(drill((plane - 0.013, v, z + dz), (plane + 0.01, v, z + dz), r + 0.0005, "suie", seg=22))
    s = carve(s, cut)
    for bank in m.banks:
        p = Piece("collecteur_%d" % bank.index)
        p.light = 0.0008
        p.put(pose(m, s, bank), heat=0.9)
        for w, u, y, z in studs:
            p.lathe(spot(m, bank, plane - 0.0095, y, z), [(0.0040, 0.0), (0.0040, 0.016)], "zinc_jaune", seg=8, rot=Vector((0, 0, 1)).rotation_difference(heading(bank, -1, 0)).to_matrix())
            p.bolt(spot(m, bank, plane - 0.0095, y, z), heading(bank, -1, 0), 0.0068, 0.0075, "bronze")
        m.pieces[p.name] = p
    # où brancher la suite : axe du tube, rayon, longueur utile
    lines = []
    for bank in m.banks:
        a = spot(m, bank, axis[0], axis[1], np.mean(zs))
        lines.append(r5(a.x, a.y, a.z))
    m.info["tube"] = {"axe": lines, "r": r5(rl)[0], "long": r5(span + 0.6 * B)[0]}


def brides(m):
    """Brides découpées des collecteurs soudés : elles restent les mêmes pour toutes les formes de tubes."""
    B = m.B
    for name, kind, mat, thick in (("bride_echappement", "e", "inox", 0.010), ("bride_admission", "a", "alu_fin", 0.012)):
        rows = bouches(m, kind)
        plane, v = rows[0][0], rows[0][1]
        w = 1 if plane > 0 else -1
        studs = [q for q in m.studs if q[0] == w] if not (m.same and kind == "a") else []
        solids = []
        for u, v_, z, r, half in rows:
            pts = hull([(z - half + r, v, r + 0.0095), (z + half - r, v, r + 0.0095)], 12)
            solids.append(plate([(a, b) for a, b in pts], min(plane, plane + w * thick), max(plane, plane + w * thick), mat, chamfer=0.0008, axis="x"))
        zs = sorted(q[2] for q in rows)
        solids.append(plate([(zs[0], v - 0.0085), (zs[-1], v - 0.0085), (zs[-1], v + 0.0085), (zs[0], v + 0.0085)], min(plane, plane + w * thick), max(plane, plane + w * thick), mat, chamfer=0.0006, axis="x"))
        for q in studs:
            near = min(rows, key=lambda a: abs(a[2] - q[3]))
            pts = hull([(q[3], q[2], 0.0112), (near[2] + (q[3] - near[2]) * 0.45, v, 0.012)], 10)
            solids.append(plate(pts, min(plane, plane + w * thick), max(plane, plane + w * thick), mat, chamfer=0.0006, axis="x"))
        s = join(solids)
        for u, v_, z, r, half in rows:
            for dz in ((-(half - r), half - r) if half > 1.1 * r else (0.0,)):
                s = s - drill((plane - 0.05, v, z + dz), (plane + 0.05, v, z + dz), r, "suie" if kind == "e" else mat, seg=20)
        for bank in m.banks:
            p = Piece("%s_%d" % (name, bank.index))
            p.put(pose(m, s, bank), heat=0.8 if kind == "e" else 0.5, refine=0)
            for q in studs:
                p.bolt(spot(m, bank, plane + w * thick, q[2], q[3]), heading(bank, w, 0), 0.0068, 0.0080, "bronze" if kind == "e" else "zinc")
            m.pieces[p.name] = p


# --- admission d'origine ------------------------------------------------------------------------------------------------------------
def admission(m):
    style = m.look.get("intake", "long")
    if m.kind == "L":
        _admission_ligne(m, style)
    else:
        _admission_v(m, style)


def _admission_ligne(m, style):
    B, bank = m.B, m.banks[0]
    rows = bouches(m, "a")
    plane, v = rows[0][0], rows[0][1]
    w = 1 if plane > 0 else -1
    zs = [q[2] for q in rows]
    lo_z, hi_z = min(zs), max(zs)
    mid = (lo_z + hi_z) / 2
    mat = "plastique_lisse" if style == "pipe" and m.smooth_intake else "alu"
    r = rows[0][3]
    flat = min(rows[0][4] / r, 1.7)
    rr = 0.205 * B if m.spec["valves"] == 4 else 0.195 * B
    q = lambda du, dv, z: (plane + w * du, v + dv, z)
    z_end = hi_z + 0.42 * B
    if style == "long":
        C, half = (0.112, 0.112), (0.040, 0.043)
        run = lambda z: ([q(-0.002, 0, z), q(0.026, -0.004, z), q(0.066, 0.004, z), q(0.106, 0.040, z), q(0.116, 0.085, z), q(C[0], C[1], z)], [rr, rr, rr * 1.02, rr * 1.06, rr * 1.12, rr * 1.2])
    elif style == "court":
        C, half = (0.128, 0.046), (0.043, 0.046)
        run = lambda z: ([q(-0.002, 0, z), q(0.035, 0.004, z), q(0.080, 0.026, z), q(C[0], C[1], z)], [rr, rr, rr * 1.05, rr * 1.2])
    elif style == "papillons":
        C, half = (0.170, 0.030), (0.046, 0.046)
        run = lambda z: ([q(-0.002, 0, z), q(0.040, 0.006, z), q(0.092, 0.014, z), q(C[0], C[1], z)], [rr, rr, rr * 1.05, rr * 1.15])
    elif style == "carbu":
        C, half = (0.070, 0.030), (0.026, 0.024)
        run = lambda z: ([q(-0.002, 0, z), q(0.026, 0.006, z), q(C[0], C[1], z * 0.80 + mid * 0.2)], [rr * 0.95, rr * 0.95, rr])
    else:                                  # « pipe » : tube court ; du même côté que l'échappement, il passe au-dessus
        C, half = ((0.066, 0.036), (0.031, 0.031)) if not m.same else ((0.070, 0.066), (0.029, 0.029))
        run = lambda z: ([q(-0.002, 0, z), q(0.026, 0.004 if not m.same else 0.012, z), q(C[0], C[1], z)], [rr, rr, rr * 1.05])
    far = max(q(C[0] + half[0] + 0.02, 0, 0)[0], q(-0.004, 0, 0)[0]), min(q(C[0] + half[0] + 0.02, 0, 0)[0], q(-0.004, 0, 0)[0])
    mo = Moule((far[1], v - 0.050, lo_z - 0.72 * B), (far[0], v + max(C[1] + half[1], 0.03) + 0.022, z_end + 0.035), 0.0024)
    for z in zs:
        pts, rad = run(z)
        mo.add(path(*fo.bend(pts, rad), 1.0 + 0.30 * (flat - 1)), 0.006)
    # bride continue, vis entre les conduits
    mo.add(box((plane + w * 0.006, v, mid), (0.0125, 2 * r + 0.020, hi_z - lo_z + 2 * rows[0][4] + 0.020), 0.003), 0.005)
    if not m.same:
        for s_, u, y, z in [t for t in m.studs if t[0] == w]:
            mo.add(rod((plane, y, z), (plane + w * 0.0125, y, z), 0.0112, edge=0.002), 0.008)
            mo.add(box((plane + w * 0.006, (y + v) / 2, z), (0.0118, abs(y - v) + 0.006, 0.016), 0.003), 0.006)
    # le répartiteur (plenum)
    c = q(C[0], C[1], mid)
    body = prism([(c[0] + half[0] * math.cos(t) * (1.0 if math.cos(t) * math.sin(t) > 0 else 0.98), c[1] + half[1] * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 17)[:-1]], lo_z - 0.42 * B, z_end, 0.012 if style != "carbu" else 0.006)
    if style != "carbu":
        mo.add(body, 0.012)
    else:
        mo.add(path([q(C[0], C[1], lo_z * 0.80 + mid * 0.2), q(C[0], C[1], hi_z * 0.80 + mid * 0.2)], half[0]), 0.010)
        mo.add(rod(q(C[0], C[1], mid), q(C[0] + 0.004, C[1] + 0.052, mid), 0.029, 0.033, edge=0.003), 0.012)
        mo.add(box(q(C[0] + 0.004, C[1] + 0.052, mid), (0.080, 0.011, 0.105), 0.003), 0.004)
    if style in ("long", "court", "papillons"):
        # deux coquilles vissées l'une sur l'autre
        seam = (lo_z - 0.42 * B + 0.004, z_end - 0.004)
        mo.add(box((c[0], c[1], sum(seam) / 2), (2 * half[0] + 0.021, 0.0085, seam[1] - seam[0]), 0.0025), 0.003)
        for z in zs:                      # renforts entre conduit et répartiteur
            pts, rad = run(z)
            a, b_ = np.array(pts[-2]), np.array(pts[-3])
            mo.add(path([a + np.array([w * rad[-2] * 0.8, 0, 0]), b_ + np.array([w * rad[-3] * 0.8, 0, 0])], 0.0040), 0.005)
    # entrée d'air
    if style == "carbu":
        inlet, way = q(C[0] + 0.004, C[1] + 0.058, mid), (0.0, 1.0, 0.0)
    elif style == "pipe" and m.same:
        inlet, way = (c[0], c[1], z_end + 0.020), (0.0, 0.0, 1.0)
    else:
        inlet, way = (c[0], c[1], z_end + 0.022), (0.0, 0.0, 1.0)
    rt = min(0.0325, 0.40 * B)
    if style != "carbu":
        mo.add(rod((inlet[0], inlet[1], z_end - 0.03), inlet, rt + 0.006, edge=0.002), 0.012)
        mo.add(prism([(inlet[0] + x, inlet[1] + y) for x, y in ((-rt - 0.007, -rt - 0.007), (rt + 0.007, -rt - 0.007), (rt + 0.007, rt + 0.007), (-rt - 0.007, rt + 0.007))], inlet[2] - 0.010, inlet[2], 0.0035), 0.005)
    # bossages d'injecteurs, juste après la bride
    seats = _injectors(m, rows, w)
    if m.spec.get("feed", "") not in ("carbu",) and not m.diesel:
        for a, d in seats:
            a, d = np.array(a), np.array(d)
            mo.add(rod(a - d * 0.024, a + d * 0.006, 0.0115, edge=0.002), 0.005)
    s = mo.solid(mat, 0.0004)
    cut = [block((plane if w < 0 else plane - 0.1, -1, -2), (plane + 0.1 if w < 0 else plane, 1, 2), "alu_fin")]
    for u, v_, z, r_, half_ in rows:
        for dz in ((-(half_ - r_), half_ - r_) if half_ > 1.1 * r_ else (0.0,)):
            cut.append(drill((plane + w * 0.020, v, z + dz), (plane - w * 0.01, v, z + dz), r_ + 0.0004, "ombre", seg=20))
    if style != "carbu":
        cut += [drill((inlet[0], inlet[1], inlet[2] - 0.045), (inlet[0], inlet[1], inlet[2] + 0.01), rt, "ombre", seg=36), block((-1, -1, inlet[2]), (1, 1, inlet[2] + 0.1), "alu_fin")]
    else:
        cut += [drill((inlet[0], inlet[1] - 0.03, inlet[2] - 0.022), (inlet[0], inlet[1] + 0.01, inlet[2] - 0.022), 0.016, "ombre", seg=24), drill((inlet[0], inlet[1] - 0.03, inlet[2] + 0.022), (inlet[0], inlet[1] + 0.01, inlet[2] + 0.022), 0.018, "ombre", seg=24), block((-1, inlet[1], -2), (1, inlet[1] + 0.1, 2), "alu_fin")]
    if m.spec.get("feed", "") not in ("carbu",) and not m.diesel:
        for a, d in seats:
            a, d = np.array(a), np.array(d)
            cut.append(drill(a - d * 0.02, a + d * 0.02, 0.0072, "alu_fin", seg=14))
    s = carve(s, cut)
    p = Piece("admission")
    p.light = 0.0008
    p.put(pose(m, s, bank))
    if not m.same:
        for s_, u, y, z in [t for t in m.studs if t[0] == w]:
            p.bolt(spot(m, bank, plane + w * 0.0125, y, z), heading(bank, w, 0), 0.0064, 0.0070, "zinc")
    if style in ("long", "court", "papillons") and m.look.get("text"):
        word = m.look.get("plenum", m.look["text"])
        up = Vector((0.0, 1.0, 0.0))
        size = min(0.020, 0.9 * (hi_z - lo_z) / (0.62 * len(word)))
        p.text(word, spot(m, bank, c[0], c[1] + half[1] - 0.0004, mid), size, Vector((0, 0, -1)), up.cross(Vector((0, 0, -1))), mat="usine", depth=0.0022)
    if style in ("long", "court", "papillons"):
        up = Vector((0.0, 1.0, 0.0))
        for z in np.linspace(seam[0] + 0.012, seam[1] - 0.012, 2 * len(zs) + 1):
            for s_ in (-1, 1):
                p.bolt(spot(m, bank, c[0] + s_ * (half[0] + 0.0052), c[1] + 0.0042, z), up, 0.0044, 0.0042, "zinc", washer=False)
        for k in range(3):                # prises de dépression
            p.lathe(spot(m, bank, c[0] + 0.3 * half[0] * w, c[1] + half[1] - 0.004, seam[0] + 0.024 + 0.019 * k), [(0.0050, 0.0), (0.0050, 0.005), (0.0032, 0.006), (0.0032, 0.016), (0.0038, 0.0175), (0.0030, 0.019)], "laiton", axis="y", seg=10)
    if style == "papillons":              # six papillons : corps, axe et ressorts de rappel
        for z in zs:
            a, b_ = [np.array(q(du, dv, z)) + np.array([0.0, m.H, 0.0]) for du, dv in ((0.052, 0.008), (0.084, 0.0125))]
            p.put(drill(a, b_, rr * 1.30, "usine", seg=28), refine=0)
            for e in (a, b_):
                p.put(block((e[0] - 0.003, e[1] - rr * 1.55, z - rr * 1.55), (e[0] + 0.003, e[1] + rr * 1.55, z + rr * 1.55), "alu_fin"), refine=0)
        y = m.H + v + 0.010
        x = plane + w * 0.068
        p.lathe((x, y, lo_z - 0.045), [(0.0042, 0.0), (0.0042, hi_z - lo_z + 0.09)], "zinc", seg=10)
        for z0, z1 in zip(sorted(zs), sorted(zs)[1:]):
            p.lathe((x, y, (z0 + z1) / 2 - 0.008), [(0.0085, 0.0), (0.0085, 0.016)], "zinc_jaune", seg=14)
    m.pieces["admission"] = p
    a = spot(m, bank, *inlet)
    m.info["papillon"] = r5(a.x, a.y, a.z, *way, rt)
    m.info["plenum"] = r5(c[0] * -bank.ex, m.H + c[1], lo_z - 0.42 * B, z_end, half[0], half[1])


def _injectors(m, rows, w):
    """Où se plantent les injecteurs : [(point, direction)], repère de la rangée."""
    out = []
    for u, v, z, r, half in rows:
        t = math.radians(38)
        d = (w * math.sin(t), math.cos(t), 0.0)
        out.append(((u + w * (0.030 + 0.030 * math.sin(t)), v + 0.195 * m.B + 0.018, z), d))
    return out


def _admission_v(m, style):
    """V et moteurs à plat : un répartiteur au milieu, des conduits vers les deux rangées."""
    B = m.B
    rows = bouches(m, "a")
    plane, v = rows[0][0], rows[0][1]
    r = rows[0][3]
    rr = 0.200 * B
    ends = []
    for bank in m.banks:
        for u, v_, z, r_, half in rows:
            a = spot(m, bank, u, v, z)
            d = heading(bank, 1, 0)
            ends.append((bank, np.array(a), np.array((d.x, d.y, 0.0))))
    top_cover = max(spot(m, b, s * m.cover_out, m.cover_top, 0).y for b in m.banks for s in (-1, 1))
    zs = [e[1][2] for e in ends]
    lo_z, hi_z = min(zs), max(zs)
    mid = (lo_z + hi_z) / 2
    gap = min(abs(e[1][0]) for e in ends)             # demi-largeur de la vallée aux conduits
    y0 = ends[0][1][1]
    mat = "alu" if not m.smooth_intake else "plastique_lisse"
    z_a, z_b = lo_z - 0.36 * B, hi_z + 0.36 * B
    twin = style == "double"
    boxes = []
    if m.kind == "H":
        yp = y0 + 0.125
        boxes = [((0.0, yp), (0.062, 0.040))]
        z_a, z_b = lo_z - 0.10 * B, hi_z + 0.30 * B
    elif style == "dessus":
        yp = max(top_cover + 0.030, y0 + 0.115)
        boxes = [((0.0, yp), (0.105, 0.036))]
    elif style == "v10":
        yp = max(top_cover + 0.025, y0 + 0.13)
        boxes = [((0.0, yp), (0.120, 0.050))]
    elif twin:
        yp = max(top_cover + 0.022, y0 + 0.10)
        boxes = [((-0.066, yp), (0.041, 0.041)), ((0.066, yp), (0.041, 0.041))]
    else:                                  # « croise » : les conduits se croisent sous un répartiteur bas
        yp = max(y0 + 0.105, top_cover - 0.01)
        boxes = [((0.0, yp), (0.085, 0.040))]
    wide = max(abs(e[1][0]) for e in ends) + 0.05
    mo = Moule((-wide, y0 - 0.06, z_a - 0.02), (wide, yp + boxes[0][1][1] + 0.016, z_b + 0.045), 0.0026)
    for bank, a, d in ends:
        s = math.copysign(1.0, a[0])
        if m.kind == "H":                  # araignée : le conduit monte puis plonge vers le milieu
            c = (s * 0.040, yp - 0.006)
            pts = [a - d * 0.002, a + d * 0.045, a + np.array([-s * 0.055, 0.105, 0.0]), np.array([s * 0.115, yp + 0.018, a[2]]), np.array([c[0], c[1], a[2] * 0.92])]
        elif style in ("dessus", "v10"):
            end = np.array([s * min(gap * 0.80, 0.060), yp - boxes[0][1][1] * 0.7, a[2]])
            pts = [a - d * 0.002, a + d * 0.030, np.array([(a[0] + d[0] * 0.05) * 0.55 + end[0] * 0.45, (a[1] + d[1] * 0.05) * 0.5 + end[1] * 0.5, a[2]]), end]
        else:                              # croisé : vers le répartiteur d'en face
            far = -s * (0.060 if twin else 0.040)
            end = np.array([far, yp - 0.004, a[2]])
            low = np.array([s * gap * 0.35, max(y0 + 0.052, a[1] + 0.045), a[2]])
            pts = [a - d * 0.002, a + d * 0.030, low, np.array([far * 0.55, (low[1] + end[1]) / 2 + 0.004, a[2]]), end]
        mo.add(path(*fo.bend(pts, [rr, rr, rr * 1.0] + [rr * 1.08] * (len(pts) - 3)), 1.12), 0.007)
    for bank in m.banks:                   # brides
        c, s_ = fo.rot(bank.angle)
        a = spot(m, bank, plane, v, 0)
        mo.bank(bank.angle, (a.x, a.y, bank.zs[0] - m.banks[0].zs[0]))
        q = [e[2] for e in rows]
        way = -bank.ex
        mo.add(box((way * 0.006, 0, (min(q) + max(q)) / 2), (0.0125, 2 * r + 0.024, max(q) - min(q) + 2 * rows[0][4] + 0.020), 0.003), 0.005)
        mo.bank()
    for (cx, cy), (hx, hy) in boxes:
        k = 0.020 if style != "v10" else 0.014
        shape = box((cx, cy, (z_a + z_b) / 2), (2 * hx, 2 * hy, z_b - z_a), min(k, hy - 0.004))
        if hx < 0.05:
            shape = path([(cx, cy, z_a + hx), (cx, cy, z_b - hx)], hx)
        mo.add(shape, 0.010)
        for z in np.linspace(z_a + 0.03, z_b - 0.03, max(3, len(rows))):
            mo.add(grown(both(shape, box((cx, cy, z), (0.5, 0.5, 0.004), 0.001)), 0.0022), 0.002)
    if twin:
        mo.add(path([(-0.066, yp, mid), (0.066, yp, mid)], 0.018), 0.010)
    rt = min(0.036, 0.42 * B)
    inlets = []
    for (cx, cy), (hx, hy) in boxes:
        e = (cx, cy, z_b + 0.026)
        mo.add(rod((cx, cy, z_b - 0.03), e, (rt if not twin else rt * 0.82) + 0.0055, edge=0.002), 0.012)
        rad = rt if not twin else rt * 0.82
        mo.add(prism([(cx + x * (rad + 0.007), cy + y * (rad + 0.007)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))], e[2] - 0.010, e[2], 0.0035), 0.005)
        inlets.append((e, rad))
    seats = {}
    if not m.diesel:
        for bank in m.banks:
            for a, d in _injectors(m, rows, 1):
                p0 = np.array(spot(m, bank, *a))
                d0 = np.array(heading(bank, d[0], d[1]))
                mo.add(rod(p0 - d0 * 0.024, p0 + d0 * 0.006, 0.0112, edge=0.002), 0.005)
                seats.setdefault(bank.index, []).append((p0, d0))
    s = mo.solid(mat, 0.0004)
    cut = []
    for bank in m.banks:
        c, s_ = fo.rot(bank.angle)
        q = [e[2] for e in rows]
        box_ = block((plane - 0.1, v - 0.1, min(q) - 0.2), (plane, v + 0.1, max(q) + 0.2), "alu_fin")
        cut.append(pose(m, box_, bank))
        for u, v_, z, r_, half in rows:
            for dz in ((-(half - r_), half - r_) if half > 1.1 * r_ else (0.0,)):
                cut.append(pose(m, drill((plane + 0.020, v, z + dz), (plane - 0.01, v, z + dz), r_ + 0.0004, "ombre", seg=20), bank))
    for e, rad in inlets:
        cut += [drill((e[0], e[1], e[2] - 0.05), (e[0], e[1], e[2] + 0.01), rad, "ombre", seg=36)]
    cut.append(block((-1, -1, inlets[0][0][2]), (1, 2, inlets[0][0][2] + 0.1), "alu_fin"))
    for rows_ in seats.values():
        for a, d in rows_:
            cut.append(drill(a - d * 0.02, a + d * 0.02, 0.0072, "alu_fin", seg=14))
    s = carve(s, cut)
    p = Piece("admission")
    p.light = 0.0009
    p.put(s)
    for bank in m.banks:
        for w, u, y, z in [t for t in m.studs if t[0] > 0]:
            p.bolt(spot(m, bank, plane + 0.0125, y * 0.6 + v * 0.4, z), heading(bank, 1, 0), 0.0062, 0.0070, "zinc")
    word = m.look.get("plenum", m.look.get("text", ""))
    if word:
        (cx, cy), (hx, hy) = boxes[-1]
        size = min(0.026, 0.8 * (z_b - z_a) / (0.62 * len(word)))
        p.text(word, (cx, cy + hy - 0.0004, mid), size, Vector((0, 0, -1)), Vector((-1, 0, 0)), mat="usine", depth=0.0022)
    m.pieces["admission"] = p
    m.info["papillon"] = r5(*inlets[0][0], 0, 0, 1, inlets[0][1])
    if twin:
        m.info["papillon2"] = r5(*inlets[1][0], 0, 0, 1, inlets[1][1])
    m.info["plenum"] = r5(0.0, yp, z_a, z_b, max(abs(q[0][0]) + q[1][0] for q in boxes), boxes[0][1][1])


# --- accessoires --------------------------------------------------------------------------------------------------------------------
def accessoires(m):
    """Vilebrequin -> alternateur et pompe à eau : la courroie du moteur, et où poser les poulies (communes)."""
    z = m.zf + ACCESSORY
    crank = 0.068
    if m.kind == "L":
        alt = (max(m.B / 2 + 0.016, 0.062) + 0.082, 0.118)
        water = (-0.030, 0.128)
        if m.diesel:                       # plus bas : au-dessus, il y a la pompe d'injection
            alt = (m.W + 0.068, 0.002)
    elif m.kind == "V":
        alt = (m.W + 0.078, 0.028)
        water = (-0.030, 0.130)
    elif m.kind == "R":
        alt = (0.142, 0.106)
        water = (-0.030, 0.128)
    else:
        alt = (0.098, 0.158)
        water = (-0.060, 0.120)
    ring = [(0.0, 0.0, crank, 1), (alt[0], alt[1], 0.029, 1), (water[0], water[1], 0.050, 1)]
    p = Piece("courroie_accessoires")
    ribbon(p, wrap(ring), z, 0.021, 0.0040, "courroie_lisse")
    m.pieces[p.name] = p
    m.info["accessoires"] = {"z": r5(z)[0], "vilo": r5(0, 0, crank), "alternateur": r5(*alt, 0.029), "eau": r5(*water, 0.050)}


def ancres(m):
    """Points où le jeu branche les pièces communes et tire les tuyaux."""
    B = m.B
    out = {}
    for key, kind in (("echappement", "e"), ("admission", "a")):
        rows = bouches(m, kind)
        w = 1 if rows[0][0] > 0 else -1
        lines = []
        for bank in m.banks:
            d = heading(bank, w, 0)
            for i, (u, v, z, r, half) in enumerate(rows):
                a = spot(m, bank, u, v, z)
                lines.append([bank.cylinders[i], bank.index] + r5(a.x, a.y, a.z, d.x, d.y, r, half))
        out[key] = lines
    rows = bouches(m, "a")
    w = 1 if rows[0][0] > 0 else -1
    if not m.diesel:
        seats = []
        for bank in m.banks:
            for a, d in _injectors(m, rows, w):
                p, q = spot(m, bank, *a), heading(bank, d[0], d[1])
                seats.append(r5(p.x, p.y, p.z, q.x, q.y) + [bank.index])
    else:                                  # diesel : plantés dans la culasse, à la place des bougies
        seats = []
        for bank in m.banks:
            for a, c in m.plugs:
                a, c = np.array(a), np.array(c)
                way = (c - a) / np.linalg.norm(c - a)
                e = a + way * 0.30 * B
                p, q = spot(m, bank, *e), heading(bank, way[0], way[1])
                seats.append(r5(p.x, p.y, p.z, q.x, q.y) + [bank.index])
    out["injecteurs"] = seats
    plugs = []
    for bank in m.banks:
        for a, c in m.plugs:
            a, c = np.array(a), np.array(c)
            way = (c - a) / np.linalg.norm(c - a)
            e = a + way * (0.24 if not m.diesel else 0.30) * B
            p, q = spot(m, bank, *e), heading(bank, way[0], way[1])
            deep = float((m.cover_top - e[1]) / max(way[1], 1e-6)) if m.train in ("dohc", "quatre") else 0.0
            plugs.append(r5(p.x, p.y, p.z, q.x, q.y, deep) + [bank.index])
    out["bougies"] = plugs
    out["volant"] = r5(m.tail)[0]
    out["cloche"] = r5(m.zr)[0]
    out["supports"] = [r5(*q) for q in m.mounts]
    # eau : sortie sur la culasse, entrée à la pompe
    b = m.banks[0]
    if m.kind == "L":
        a = spot(m, b, m.half - 0.004, 0.34 * B, m.head_span[1] - 0.030)
        out["eau_haut"] = r5(a.x, a.y, a.z, 0.80, 0.60, 0.0)
    elif m.kind == "V":
        a = spot(m, b, m.ua - 0.01, 0.10 * B, m.head_span[1])
        out["eau_haut"] = r5(0.0, a.y + 0.01, m.zf + 0.004, 0.0, 0.5, 0.866)
    else:
        out["eau_haut"] = r5(0.0, m.rc + 0.012, m.zf - 0.06, 0.0, 0.6, 0.8)
    side = -1 if m.kind != "L" else 1
    out["filtre_huile"] = r5(side * (m.W + 0.006), 0.004 if m.kind != "H" else -0.09, m.zr + 0.30 * (m.zf - m.zr), side, -0.25)
    a = m.cover_top
    out["haut"] = r5(max(spot(m, q, s * m.cover_out, a, 0).y for q in m.banks for s in (-1, 1)))[0]
    out["cote"] = r5(max(abs(spot(m, q, s * m.cover_out, v, 0).x) for q in m.banks for s in (-1, 1) for v in (0, a)))[0]
    out["distribution"] = r5(m.zt)[0]
    m.info["ancres"] = out


def build(m):
    m.smooth_intake = m.look.get("smooth", False)
    carter(m)
    collecteur(m)
    brides(m)
    admission(m)
    accessoires(m)
    ancres(m)
