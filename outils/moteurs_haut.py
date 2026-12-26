"""Haut moteur : culasse, soupapes, arbres à cames, culbuteurs, cache-culbuteurs et distribution.

Une rangée se dessine dans son propre repère : u vers l'admission, v le long des cylindres depuis le plan de joint, z vers l'avant.
pose() la met à sa place dans le moteur (rangée de droite d'un V : la même, en miroir).
"""
import math

import numpy as np
from manifold3d import Manifold

import detail                             # charge Blender : doit précéder mathutils
import fonderie as fo
from mathutils import Vector
from detail import hull
from fonderie import Moule, Piece, any_of, arc, block, both, box, carve, drill, grown, join, minus, path, plate, prism, rod, spin, turned


def pose(m, solid, bank):
    """Du repère d'une rangée au repère du moteur."""
    first = m.banks[0]
    if bank.ex > 0:
        solid = solid.mirror((1, 0, 0))
    return spin(solid.translate((0, 0, bank.zs[0] - first.zs[0])), bank.angle, tuple(bank.at(0, m.H, 0)))


def spot(m, bank, u, v, z):
    """Point du repère d'une rangée (z compté sur la première), dans le moteur."""
    return bank.at(-bank.ex * u, m.H + v, z + bank.zs[0] - m.banks[0].zs[0])


def heading(bank, u, v):
    """Direction du repère d'une rangée, dans le moteur."""
    return bank.at(-bank.ex * u, v, 0.0)


# --- culasse --------------------------------------------------------------------------------------------------------------
def ports(m):
    """Conduits d'une rangée : [(genre, cylindre, ligne, rayons)], de la soupape à la bride du collecteur."""
    B = m.B
    out = []
    four = m.spec["valves"] == 4
    for i, z in enumerate(m.banks[0].zs):
        for dz, side, seat, d, rv, kind in m.valves:
            way = (1 if kind == "a" else -1) if not m.same else -1
            face, high = (m.ua, m.va) if way > 0 else (m.ue, m.ve)
            u0, v0 = side * seat[0], seat[1]
            du, dv = side * d[0], d[1]
            t = 0.23 * B
            lean = 0.46 if four else 0.75
            r = [0.86 * rv, 0.84 * rv, (0.152 if four else 0.182) * B * (1.0 if kind == "a" else 0.90), (0.135 if four else 0.172) * B * (1.0 if kind == "a" else 0.92)]
            line = [(u0, v0 - 0.001, z + dz), (u0 + du * t, v0 + dv * t, z + dz),
                    (way * 0.56 * B, high * 0.74, z + dz * (lean + 1) / 2), (way * (face - 0.01), high, z + dz * lean), (way * (face + 0.02), high, z + dz * lean)]
            out.append((kind, i, line, r + [r[-1]]))
    return out


def culasse(m):
    B, b, train = m.B, m.banks[0], m.train
    z0, z1 = m.span(b)
    zs, half, vt = b.zs, m.half, m.vtop
    cast = m.look.get("head", "alu")
    face = "alu_fin" if cast == "alu" else "usine"
    ua, ue = m.ua, m.ue
    reach = max(half, ua, ue) + 0.006
    mo = Moule((-reach, -0.003, z0 - 0.004), (reach, vt + 0.004, z1 + 0.004), fo.STEP)
    water = Moule((-0.72 * B, 0.004, z0), (0.72 * B, max(vt, 0.9 * B), z1), 0.0042)
    mid, long = (z0 + z1) / 2, z1 - z0
    low = 0.66 * B
    if train == "dohc":
        floor = 0.88 * B if max(m.look["phi"]) > 8 else 0.80 * B
    elif train == "droit":
        floor = 0.78 * B
    else:
        floor = m.valves[0][2][1] + m.valves[0][3][1] * m.seat_t - 0.02 * B
    shoulder = min(0.90 * B, vt - 0.012, floor - 0.007)
    mo.add(prism([(-low, -0.004), (low, -0.004), (low + 0.02 * B, 0.34 * B), (half - 0.0004, shoulder), (half, vt + 0.01), (-half, vt + 0.01), (-(half - 0.0004), shoulder), (-low - 0.02 * B, 0.34 * B)], z0 - 0.004, z1 + 0.004, 0.003), 0)
    # brides des collecteurs
    lines = ports(m)
    for kind, i, line, r in lines:
        u, v, z = line[-1]
        w = 1 if u > 0 else -1
        plane = w * (ua if w > 0 else ue)
        high = 0.47 * B if kind == "a" else 0.42 * B
        mo.add(box((plane - w * 0.16 * B, v, zs[i] if m.spec["valves"] == 4 else z), (0.32 * B, high, (0.80 if m.spec["valves"] == 4 else 0.50) * B), 0.006), 0.010)
    P = abs(zs[0] - zs[1])
    if not m.same:                       # l'admission a une bride d'un seul tenant
        mo.add(box((ua - 0.006, m.va, (zs[0] + zs[-1]) / 2), (0.012, 0.40 * B, abs(zs[0] - zs[-1]) + 0.86 * B), 0.003), 0.008)
    for s in (-1, 1):                    # nervures sous le plan du cache
        for z in np.arange(z0 + 0.02, z1 - 0.01, P / 2):
            mo.add(box((s * (half - 0.002), (shoulder + vt) / 2, z), (0.007, vt - shoulder - 0.004, 0.005), 0.0015), 0.004)
    # --- le dessus : bacs à huile, puits, bossages
    ts, lv, rk, rj = m.seat_t, m.lv, m.rk, m.rj
    wall = 0.0052
    vc = m.valves
    bolts = [(u, z) for u, z in m.bolts(b)]
    towers = []
    if train == "dohc":
        inner = 0.515 * B - 0.0125
        for s in (-1, 1):
            mo.cut(box((s * (inner + half - wall) / 2, floor + 0.2, mid), (half - wall - inner, 0.4, long - 2 * wall), 0.006), 0.004)
        mo.cut(box((0, 0.74 * B + 0.2, mid), (2 * (inner - 0.0045), 0.4, long - 2 * 0.010), 0.006), 0.004)
        towers = [(c[1], z, 0.12 * B) for c in m.cams for z in zs] + [(c[1], z1 - 0.010, 0.020) for c in m.cams]
    elif train == "droit":
        mo.cut(box((0, floor + 0.2, mid), (2 * (half - wall), 0.4, long - 2 * wall), 0.006), 0.004)
        towers = [(m.cams[0][1], z, 0.16 * B) for z in sorted({q[1] for q in bolts})[1:-1]] + [(m.cams[0][1], z, 0.020) for z in (z0 + 0.012, z1 - 0.012)]
    else:
        mo.cut(box((0, floor + 0.2, mid), (2 * (half - wall), 0.4, long - 2 * wall), 0.006), 0.004)
        if m.cams:
            step = sorted({q[1] for q in bolts})
            towers = [(m.cams[0][1], z, 0.13 * B) for z in step[1:-1]] + [(m.cams[0][1], z, 0.018) for z in (z0 + 0.012, z1 - 0.012)]
    for z in zs:
        for dz, side, seat, d, rv, kind in vc:
            at = lambda t, side=side, seat=seat, d=d, z=z, dz=dz: (side * (seat[0] + d[0] * t), seat[1] + d[1] * t, z + dz)
            if train in ("dohc", "droit"):
                mo.add(rod(at(ts - 0.10 * B), at(lv - 0.004), rk + 0.0046, edge=0.002), 0.004)
            else:
                mo.add(rod(at(ts - 0.12 * B), at(ts), 0.165 * B, edge=0.002), 0.004)
                room = box((0, floor + 0.2, mid), (2 * (half - wall), 0.44, long - 2 * wall), 0.004)      # sans percer la paroi
                mo.cut(both(rod(at(ts), at(ts + 0.6 * B), 0.158 * B, edge=0.002), room), 0.002)
    for u, z, w in towers:
        mo.add(box((u, (floor + vt) / 2, z), (2 * (rj + 0.0125), vt - floor + 0.012, w), 0.0025), 0.006)
    # bougie ou injecteur : au milieu, ou penché sur le côté libre
    plugs = []
    lateral = train in ("droit", "hemi", "culbute")
    for z in zs:
        if not lateral:
            plugs.append(((0, max(m.roof, 0.002), z), (0, vt + 0.02, z)))
        else:
            s = 1 if m.same else -1
            shift = 0.0 if train != "hemi" else 0.24 * B
            plugs.append(((s * 0.20 * B, 0.03 * B, z + shift * 0.4), (s * 0.95 * B, 0.74 * B, z + shift)))
    m.plugs = plugs
    rw = 0.0128 if not m.diesel else 0.0135
    for a, c in plugs:
        a, c = np.array(a), np.array(c)
        way = (c - a) / np.linalg.norm(c - a)
        if lateral:
            end = a + way * 0.92 * B
            mo.add(rod(a + way * 0.10 * B, end, 0.0145, edge=0.002), 0.008)
        else:
            mo.add(rod(a + way * 0.12 * B, (0, vt + 0.002, a[2]), rw + 0.0036, edge=0.0012), 0.004)
    # --- l'eau : tout le bas de la culasse, sauf ce qui doit rester plein
    top = floor - 0.0065
    water.add(prism([(-0.60 * B, 0.0095), (0.60 * B, 0.0095), (0.62 * B, 0.34 * B), (0.70 * B, 0.52 * B), (0.70 * B, top), (-0.70 * B, top), (-0.70 * B, 0.50 * B), (-0.62 * B, 0.34 * B)], z0 + 0.0075, z1 - 0.0075, 0.004), 0)
    for kind, i, line, r in lines:
        water.cut(grown(path(line, r), 0.0050), 0.002)
    for z in zs:
        if not m.diesel:
            water.cut(rod((0, -0.02, z), (0, m.roof + 0.0065, z), B / 2 + 0.006, 0.20 * B, edge=0.002), 0.002)
        for dz, side, seat, d, rv, kind in vc:
            at = lambda t: (side * (seat[0] + d[0] * t), seat[1] + d[1] * t, z + dz)
            water.cut(rod(at(-0.002), at(lv), 0.0098, edge=0.001), 0.002)
            water.cut(rod(at(ts - 0.008), at(lv), rk + 0.0046, edge=0.001), 0.002)
            water.cut(rod(at(-0.01), at(0.012), rv + 0.007, edge=0.001), 0.002)
    for u, z in bolts:
        water.cut(rod((u, -0.02, z), (u, vt, z), 0.0112, edge=0.001), 0.002)
    for a, c in plugs:
        a, c = np.array(a), np.array(c)
        way = (c - a) / np.linalg.norm(c - a)
        water.cut(rod(a - way * 0.01, c, 0.0165, edge=0.001), 0.002)
    for kind, i, line, r in lines:
        mo.cut(path(line, r), 0.002)
    s = mo.solid(cast) - water.solid(cast, 0.0010)
    # --- usinage
    big = 0.6
    cut = [block((-big, -0.05, -big), (big, 0, big), face), block((-big, vt, -big), (big, vt + 0.05, big), face), block((-big, -big, z1), (big, big, z1 + 0.05), face), block((-big, -big, z0 - 0.05), (big, big, z0), face)]
    flat = lambda plane, v: v if half <= plane else min(v, floor - 0.0045)          # la bride ne mord jamais dans le bac à huile
    cut += [block((ua, -0.02, -big), (ua + 0.05, flat(ua, m.va + 0.30 * B), big), face), block((-ue - 0.05, -0.02, -big), (-ue, flat(ue, m.ve + 0.28 * B), big), face)]
    add = []
    for z in zs:
        if not m.diesel:
            ai, ae = [math.tan(math.radians(a)) for a in m.look["phi"]]
            h0 = m.roof
            if h0 > 0.004:
                roof = plate([(-0.5 * B, -0.004), (0.5 * B, -0.004), (0.5 * B, max(h0 - 0.5 * B * ai, 0.0008)), (0, h0), (-0.5 * B, max(h0 - 0.5 * B * ae, 0.0008))], z - B / 2, z + B / 2, "suie")
                cut.append(roof ^ drill((0, -0.01, z), (0, 0.1, z), 0.494 * B, "suie", seg=48))
            else:
                cut.append(drill((0, -0.01, z), (0, 0.055 * B, z), 0.485 * B, "suie", 0.455 * B, seg=48))
        for dz, side, seat, d, rv, kind in vc:
            at = lambda t: np.array([side * (seat[0] + d[0] * t), seat[1] + d[1] * t, z + dz])
            add.append(drill(at(-0.0006), at(0.0062), rv + 0.0030, "usine", seg=30))
            add.append(drill(at(0.40 * B), at(ts + 0.006), 0.0056, "bronze", seg=12))
            cut.append(drill(at(-0.02), at(0.0005), rv + 0.0016, "usine", seg=30))
            cut.append(drill(at(0.0004), at(0.0040), rv + 0.0003, "usine", 0.86 * rv, seg=30))
            cut.append(drill(at(0.0035), at(0.0080), 0.86 * rv, "usine", seg=30))
            cut.append(drill(at(0.0), at(lv), 0.0031, "bronze", seg=10))
            if train in ("dohc", "droit"):
                cut.append(drill(at(lv - 0.29 * B), at(lv + 0.03), rk + 0.0003, face, seg=30))
                cut.append(drill(at(ts), at(lv), 0.140 * B, face, seg=26))
    for u, z in bolts:
        cut += [drill((u, -0.01, z), (u, vt + 0.01, z), 0.0062, face, seg=12), drill((u, max(floor - 0.004, 0.5 * B), z), (u, vt + 0.01, z), 0.0112, face, seg=18)]
    for a, c in plugs:
        a, c = np.array(a), np.array(c)
        way = (c - a) / np.linalg.norm(c - a)
        seat_at = a + way * (0.24 * B if not m.diesel else 0.30 * B)
        cut += [drill(a - way * 0.02, c, 0.0067, "usine", seg=16), drill(seat_at, c + way * 0.05, rw, face, seg=24)]
    for kind, i, line, r in lines:       # bouches des conduits, fraisées bien rondes
        u, v, z = line[-1]
        w = 1 if u > 0 else -1
        plane = ua if w > 0 else ue
        cut.append(drill((w * (plane - 0.013), v, z), (w * (plane + 0.01), v, z), r[-1] + 0.0004, "suie" if kind == "e" else face, seg=22))
    for u, z, w in towers:
        cut.append(drill((u, vt, z - w), (u, vt, z + w), rj + 0.0004, face, seg=30))
    if m.cams:                           # passage des arbres dans la paroi avant
        for c in m.cams:
            cut.append(drill((c[1], vt, z1 - 0.03), (c[1], vt, z1 + 0.02), rj + 0.0004, face, seg=30))
    # goujons des collecteurs et vis du cache
    m.studs = []
    for w, plane, v, gap in ((1, ua, m.va, 0.30 * B), (-1, ue, m.ve, 0.275 * B)):
        if w > 0 and m.same:
            continue
        ends = sorted(zs)
        gaps = [ends[0] - 0.44 * B] + [(p + q) / 2 for p, q in zip(ends, ends[1:])] + [ends[-1] + 0.44 * B]
        for k, z in enumerate(gaps):
            y = v + (0.17 * B if k % 2 else -0.17 * B)
            m.studs.append((w, w * plane, y, z))
            cut.append(drill((w * (plane - 0.018), y, z), (w * (plane + 0.01), y, z), 0.0040, face, seg=10))
    s = carve(join([s] + add), cut)
    for bank in m.banks:
        p = Piece("culasse_%d" % bank.index)
        p.light = 0.0009 if len(lines) < 13 else 0.0013
        p.put(pose(m, s, bank), refine=0.05)
        m.pieces[p.name] = p
    m.head_span, m.floor, m.towers = (z0, z1), floor, towers


def joint(m):
    """Joint de culasse : origine (fibre sombre, cercles de feu) et acier multicouche (bleuté)."""
    B, b = m.B, m.banks[0]
    z0, z1 = m.span(b)
    seg = 32
    for name, mat, ring in (("joint", "graphite", "usine"), ("joint_acier", "anodise", "poli")):
        w = 0.655 * B
        s = plate([(-w, z0 + 0.001), (w, z0 + 0.001), (w, z1 - 0.001), (-w, z1 - 0.001)], 0.0, 0.0012, mat, axis="y")
        holes = [drill((0, -0.01, z), (0, 0.01, z), B / 2 + 0.0024, mat, seg=seg) for z in b.zs] + [drill((u, -0.01, z), (u, 0.01, z), 0.0062, mat, seg=10) for u, z in m.bolts(b)]
        s = carve(s, holes)
        rings = [drill((0, -0.0001, z), (0, 0.0013, z), B / 2 + 0.0030, ring, seg=seg) - drill((0, -0.01, z), (0, 0.01, z), B / 2 + 0.0004, ring, seg=seg) for z in b.zs]
        for bank in m.banks:
            p = Piece("%s_%d" % (name, bank.index))
            q = pose(m, join([s] + rings), bank)
            c, s_ = fo.rot(bank.angle)
            p.put(q.translate((-s_ * 0.0006, -c * 0.0006, 0)), refine=0)
            m.pieces[p.name] = p


def goujons(m):
    """Vis de culasse : une seule maille, posée partout ; v = 0 au plan de joint."""
    p = Piece("goujon")
    top = max(m.floor - 0.004, 0.5 * m.B)
    p.lathe((0, 0, 0), [(0.0052, -0.045), (0.0052, top)], "acier_noir", axis="y", seg=10, caps=False)
    p.lathe((0, 0, 0), [(0.0106, top + 0.0002), (0.0106, top + 0.0028), (0.0062, top + 0.0030)], "usine", axis="y", seg=18)
    p.bolt((0, top + 0.0028, 0), (0, 1, 0), 0.0084, 0.0105, "acier_noir", washer=False)
    p.lathe((0, 0, 0), [(0.0050, top + 0.013), (0.0050, top + 0.0185), (0.0040, top + 0.0195)], "acier_noir", axis="y", seg=10)
    m.pieces["goujon"] = p
    m.info["goujons"] = [[round(float(q), 5) for q in spot(m, bank, u, 0, z)] + [bank.index] for bank in m.banks for u, z in m.bolts(m.banks[0])]


# --- soupapes ---------------------------------------------------------------------------------------------------------------
def soupapes(m):
    """Une maille par genre : siège à l'origine, queue vers le haut (y). Ressort et poussoir à part : ils ne bougent pas pareil."""
    B, lv = m.B, m.lv
    done = {}
    for dz, side, seat, d, rv, kind in m.valves:
        if kind in done:
            continue
        done[kind] = rv
        p = Piece("soupape_" + kind)
        rq = 0.0029
        mat = "usine" if kind == "a" else "acier_noir"
        p.lathe((0, 0, 0), [(0.0, -0.0016), (rv * 0.5, -0.0014), (rv * 0.5, -0.0014), (rv * 0.965, -0.0017), (rv, -0.0008), (rv, -0.0008), (rv, 0.0006), (rv, 0.0006), (rv * 0.855, 0.0034), (rv * 0.60, 0.0050), (rv * 0.36, 0.0095), (rq * 1.25, 0.021), (rq, 0.030)], mat, axis="y", seg=26, caps=False)
        p.lathe((0, 0, 0), [(rq, 0.030), (rq, lv - 0.0002), (rq * 0.7, lv)], "poli", axis="y", seg=10, caps=False)
        top = lv - 0.030 * B
        rr = 0.122 * B
        p.lathe((0, 0, 0), [(0.066 * B, top - 0.006), (0.066 * B, top - 0.0008), (rr, top - 0.0008), (rr, top - 0.0008), (rr, top + 0.0014), (rr, top + 0.0014), (0.062 * B, top + 0.0024), (0.062 * B, top + 0.0024), (rq, top - 0.0016)], "usine", axis="y", seg=20, caps=False)
        m.pieces["soupape_" + kind] = p
    long = top - 0.0012 - m.seat_t
    p = Piece("ressort")
    turns, n = 5.6, 15
    pts = []
    rc = 0.103 * B
    for i in range(int(turns * n) + 1):
        a = 2 * math.pi * i / n
        t = i / (turns * n)
        # spires jointives aux deux bouts
        y = 0.0021 + (long - 0.0042) * (0.0 if t < 0 else (0.5 - 0.5 * math.cos(math.pi * t)) * 0.18 + t * 0.82)
        pts.append((rc * math.cos(a), y, rc * math.sin(a)))
    p.sweep(pts, 0.0021, "ressort", sides=6, n=1)
    m.pieces["ressort"] = p
    m.info["ressort"] = [round(m.seat_t, 5), round(long, 5)]
    if m.train in ("dohc", "droit"):
        rk = m.rk
        s = drill((0, 0.003 - 0.27 * B, 0), (0, 0.003, 0), rk, "poli", seg=30) - drill((0, -0.3 * B, 0), (0, 0.0002, 0), rk - 0.0022, "usine", seg=26)
        p = Piece("poussoir")
        p.put(s, refine=0)
        m.pieces["poussoir"] = p
    rows = []
    for bank in m.banks:
        for i, c in enumerate(bank.cylinders):
            for dz, side, seat, d, rv, kind in m.valves:
                at = spot(m, bank, side * seat[0], seat[1], m.banks[0].zs[i] + dz)
                way = heading(bank, side * d[0], d[1])
                rows.append([c, 0 if kind == "a" else 1] + [round(float(q), 5) for q in (at.x, at.y, at.z, way.x, way.y)])
    m.info["soupapes"] = rows
    m.info["levee"] = round(m.lift, 5)
    m.info["queue"] = round(m.lv, 5)


# --- arbres à cames ------------------------------------------------------------------------------------------------------------
PEAK = {"a": 470.0, "e": 250.0}           # levée maximale, en degrés de vilebrequin après le point mort de combustion
SPREAD = {"a": 122.0, "e": 124.0}         # demi-durée d'ouverture
LAW = 1.32                                # levée = lift * (1 - x²)^LAW ; même loi dans motor_model.gd


def lobe(base, lift, spread, nose, n=36):
    """Contour d'une came à poussoir plat ; nose : direction de la pointe (degrés, du haut vers la droite)."""
    half = math.radians(spread / 2)
    out = []
    for i in range(n):
        a = -math.pi + 2 * math.pi * i / n
        if abs(a) < half:
            q = 1.0 - (a / half) ** 2
            h, dh = base + lift * q ** LAW, -2.0 * LAW * lift * a / half ** 2 * q ** (LAW - 1.0)
        else:
            h, dh = base, 0.0
        x, y = h * math.sin(a) + dh * math.cos(a), h * math.cos(a) - dh * math.sin(a)
        t = math.radians(nose)
        out.append((x * math.cos(t) + y * math.sin(t), -x * math.sin(t) + y * math.cos(t)))
    return out


def follower(m, kind, side, d):
    """Direction, vue du centre de l'arbre, où la came pousse (repère de la rangée)."""
    if m.train in ("dohc", "droit"):
        return (-side * d[0], -d[1])
    if m.train == "hemi":
        a = math.radians(42)
        return (side * math.sin(a), math.cos(a))
    return (-math.sin(math.radians(20)), math.cos(math.radians(20)))      # quatre : culbuteurs au-dessus de l'arbre


def cames(m):
    if m.train == "culbute":
        return
    B, b = m.B, m.banks[0]
    z0, z1 = m.head_span
    rj = m.rj
    front = m.zt + 0.010
    m.shafts = []
    for bank in m.banks:
        caps = Piece("chapeaux_cames_%d" % bank.index)
        m.pieces[caps.name] = caps
        dz = bank.zs[0] - b.zs[0]
        for k, (name, uc, vc) in enumerate(m.cams):
            at = spot(m, bank, uc, vc, 0.0)
            key = "arbre_%d%s" % (bank.index, name)
            p = Piece(key)
            solids = [drill((0, 0, z0 + dz + 0.004), (0, 0, z1 + dz - 0.016), 0.098 * B, "forge", seg=20)]
            lobes = []
            for i, c in enumerate(bank.cylinders):
                for dzv, side, seat, d, rv, kind in m.valves:
                    if name != "d" and kind != name:
                        continue
                    if m.train == "quatre":
                        if dzv < 0:
                            continue
                        dzv = 0.17 * B if kind == "a" else -0.17 * B
                    f = heading(bank, *follower(m, kind, side, d))
                    nose = math.degrees(math.atan2(f.x, f.y)) - (m.phase[c] + PEAK[kind]) / 2
                    pts = lobe(m.rbase, m.lift, SPREAD[kind], nose)
                    w = 0.066 * B if m.train != "droit" else 0.090 * B
                    z = b.zs[i] + dzv + dz
                    lobes.append(plate(pts, z - w, z + w, "poli", chamfer=0.0008))
            for z, w in [(q[1], q[2]) for q in m.towers if abs(q[0] - uc) < 1e-6]:
                solids.append(drill((0, 0, z + dz - w / 2 - 0.0015), (0, 0, z + dz + w / 2 + 0.0015), rj, "poli", seg=26))
            solids.append(drill((0, 0, z1 + dz - 0.022), (0, 0, z1 + dz + 0.004), rj, "poli", seg=26))
            solids.append(drill((0, 0, z1 + dz), (0, 0, max(front, z1 + dz + 0.02)), 0.0125, "usine", seg=18))
            p.put(join(solids + lobes), refine=0.05)
            m.pieces[key] = p
            m.shafts.append((bank.index, name, at.x, at.y))
        # chapeaux : demi-paliers vissés, une rangée par arbre
        for u, z, w in m.towers:
            r = rj + 0.0098
            s = plate([(-r - 0.006, 0.0003), (r + 0.006, 0.0003), (r + 0.006, 0.007), (r - 0.002, 0.0095), (0.5 * r, r + 0.001), (-0.5 * r, r + 0.001), (-r + 0.002, 0.0095), (-r - 0.006, 0.007)], z - w / 2 + 0.0005, z + w / 2 - 0.0005, "alu_fin", chamfer=0.0008).translate((u, m.vtop, 0))
            s = s - drill((u, m.vtop, z - w), (u, m.vtop, z + w), rj + 0.0004, "alu_fin", seg=26)
            caps.put(pose(m, s, bank), refine=0)
            for q in (-1, 1):
                caps.bolt(spot(m, bank, u + q * (r + 0.0005), m.vtop + 0.0072, z), heading(bank, 0, 1), 0.0040, 0.0060, "zinc", washer=False)
    m.info["arbres"] = [[a, k, round(float(x), 5), round(float(y), 5)] for a, k, x, y in m.shafts]


# --- culbuteurs ---------------------------------------------------------------------------------------------------------------
def culbuteurs(m):
    """Moteurs à un seul arbre : la came lève un bras, l'autre bout pousse la soupape. Origine à l'axe du culbuteur."""
    if m.train not in ("hemi", "quatre", "culbute"):
        return
    B, b = m.B, m.banks[0]
    rows, tubes = [], Piece("rampe_culbuteurs")
    shape = {}
    for dz, side, seat, d, rv, kind in m.valves:
        if m.train == "quatre" and dz < 0:
            continue
        tip = (side * (seat[0] + d[0] * m.lv), seat[1] + d[1] * m.lv)
        cam = (m.cams[0][1], m.cams[0][2]) if m.cams else None
        if m.train == "hemi":
            a = math.radians(42)
            pivot = (side * 0.36 * B, cam[1] + 0.225 * B)
            pad = (side * math.sin(a) * m.rbase, cam[1] + math.cos(a) * m.rbase)
            zp, zt = dz, dz
        elif m.train == "quatre":
            a = math.radians(-20)
            pivot = (0.43 * B, tip[1] + 0.20 * B)
            pad = (cam[0] + math.sin(a) * m.rbase, cam[1] + math.cos(a) * m.rbase)
            zp = zt = 0.17 * B if kind == "a" else -0.17 * B
        else:
            pivot = (0.31 * B, tip[1] + 0.055 * B)
            pad = (0.60 * B, tip[1] + 0.035 * B)
            zp = zt = dz
        out = tip[0] - pivot[0]
        q = lambda e, lift=0.0: (e[0] - pivot[0], e[1] - pivot[1] + lift, 0.0)
        w = 0.070 * B
        r = 0.052 * B
        mo = Moule((min(q(pad)[0], q(tip)[0]) - 0.02, -0.03 - 0.02, -0.02), (max(q(pad)[0], q(tip)[0]) + 0.02, 0.035, 0.02), 0.0013)
        mo.add(rod((0, 0, -w), (0, 0, w), 0.098 * B, edge=0.0015), 0)
        mo.add(path([q(pad, r), (0, 0.045 * B, 0)], [r, r * 1.35], 0.9), 0.006)
        mo.add(path([q(tip, 0.075 * B), (0, 0.045 * B, 0)], [r * 1.1, r * 1.35], 0.9), 0.006)
        s = mo.solid("forge", 0.0002) - drill((0, 0, -0.05), (0, 0, 0.05), 0.062 * B, "usine", seg=20)
        p = Piece("culbuteur_" + kind)
        p.put(s, refine=0)
        e = q(tip)
        p.lathe((e[0], e[1] + 0.0004, 0), [(0.0040, 0.0), (0.0040, 0.105 * B)], "usine", axis="y", seg=10)
        p.bolt((e[0], e[1] + 0.128 * B, 0), (0, 1, 0), 0.0066, 0.0045, "acier_noir", washer=False)
        m.pieces[p.name] = p
        shape[kind] = (pivot, zp, out)
    for kind, (pivot, zp, out) in shape.items():
        for i, c in enumerate(b.cylinders):
            at = spot(m, b, pivot[0], pivot[1], b.zs[i] + zp)
            rows.append([c, 0 if kind == "a" else 1] + [round(float(v), 5) for v in (at.x, at.y, at.z, out * -b.ex)])
    # rampes et leurs colonnes
    z0, z1 = m.head_span
    for u, v in sorted({v[0] for v in shape.values()}):
        s = drill((u, v, z0 + 0.012), (u, v, z1 - 0.012), 0.060 * B, "poli", seg=20)
        cols = [q[1] for q in m.towers if q[2] > 0.021] if m.towers else [z + e for z in b.zs for e in (0.0,)]
        for z in cols:
            s = s + block((u - 0.075 * B, m.vtop - 0.02 * B if m.train != "culbute" else m.floor, z - 0.055 * B), (u + 0.075 * B, v - 0.02 * B, z + 0.055 * B), "alu_fin") + drill((u, v, z - 0.055 * B), (u, v, z + 0.055 * B), 0.090 * B, "alu_fin", seg=20)
            tubes.bolt(spot(m, b, u, v + 0.092 * B, z), heading(b, 0, 1), 0.0062, 0.006, "zinc", washer=False)
        tubes.put(pose(m, s, b), refine=0)
    m.pieces[tubes.name] = tubes
    m.info["culbuteurs"] = rows
    m.high = max(v[0][1] for v in shape.values()) + 0.135 * B
    if m.train == "quatre":                # pontets : un culbuteur ouvre deux soupapes
        p = Piece("pontet")
        s = plate([(-0.30 * B, 0.0), (0.30 * B, 0.0), (0.30 * B, 0.05 * B), (0.12 * B, 0.09 * B), (-0.12 * B, 0.09 * B), (-0.30 * B, 0.05 * B)], -0.06 * B, 0.06 * B, "forge", chamfer=0.0008, axis="x")
        p.put(s, refine=0)
        m.pieces["pontet"] = p
        done = []
        for i, c in enumerate(b.cylinders):
            for dz, side, seat, d, rv, kind in m.valves:
                if dz > 0:
                    at = spot(m, b, side * (seat[0] + d[0] * m.lv), seat[1] + d[1] * m.lv, b.zs[i])
                    done.append([c, 0 if kind == "a" else 1] + [round(float(v), 5) for v in at])
        m.info["pontets"] = done
    if m.train == "culbute":               # arbre dans le bloc, poussoirs et tiges
        xc, yc = m.low_cam
        front = m.zt + 0.010
        solids = [drill((0, 0, m.zr + 0.01), (0, 0, m.zf - 0.005), 0.13 * B, "forge", seg=20), drill((0, 0, m.zf - 0.03), (0, 0, front), 0.0135, "usine", seg=18)]
        for z in m.mains[::2]:
            solids.append(drill((0, 0, max(z - 0.011, m.zr + 0.004)), (0, 0, min(z + 0.011, m.zf - 0.004)), 0.25 * B, "poli", seg=26))
        for i, c in enumerate(b.cylinders):
            for dz, side, seat, d, rv, kind in m.valves:
                nose = -(m.phase[c] + PEAK[kind]) / 2
                solids.append(plate(lobe(m.rbase * 0.9, m.lift * 0.95, SPREAD[kind], nose), b.zs[i] + dz - 0.07 * B, b.zs[i] + dz + 0.07 * B, "poli", chamfer=0.0008))
        p = Piece("arbre_0d")
        p.put(join(solids), refine=0.05)
        m.pieces["arbre_0d"] = p
        m.shafts = [(0, "d", xc, yc)]
        m.info["arbres"] = [[0, "d", round(xc, 5), round(yc, 5)]]
        foot = np.array([xc, yc + m.rbase * 0.9])
        head = np.array([0.60 * B, m.H + pivot[1] - 0.02 * B])
        long = float(np.linalg.norm(head - foot))
        m.info["inclinaison"] = round(math.degrees(math.atan2(head[0] - foot[0], head[1] - foot[1])), 3)
        p = Piece("tige")
        s = drill((0, 0, 0), (0, 0.34 * B, 0), 0.135 * B, "usine", seg=22) - drill((0, 0.05 * B, 0), (0, 0.4 * B, 0), 0.105 * B, "usine", seg=18)
        p.put(s, refine=0)
        p.lathe((0, 0, 0), [(0.0038, 0.05 * B), (0.0038, long - 0.004), (0.0052, long - 0.003), (0.0030, long)], "acier", axis="y", seg=10)
        m.pieces["tige"] = p
        m.info["tiges"] = [[c, 0 if kind == "a" else 1, round(xc, 5), round(yc + m.rbase * 0.9, 5), round(b.zs[i] + dz, 5)] for i, c in enumerate(b.cylinders) for dz, side, seat, d, rv, kind in m.valves]


# --- cache-culbuteurs ------------------------------------------------------------------------------------------------------------
def cache(m):
    B, b, look = m.B, m.banks[0], m.look
    z0, z1 = m.head_span
    vt, half = m.vtop, m.half
    style = look["cover"]
    mat = "cache_lisse" if "cache_lisse" in look["paint"] else "cache"
    if getattr(m, "high", None):
        top = m.high + 0.010
    else:
        top = m.vcam + m.rbase + m.lift + 0.0105
    top = max(top, vt + 0.022)
    wall = 0.0030 if style != "tole" else 0.0022
    out = half + 0.002
    mid, long = (z0 + z1) / 2, z1 - z0
    mo = Moule((-out - 0.012, vt - 0.001, z0 - 0.004), (out + 0.012, top + 0.030, z1 + 0.004), min(fo.STEP, 0.0020))
    inner = 0.515 * B - 0.0125
    shells = []
    if style in ("vallee", "jumelle"):
        for s in (-1, 1):
            a, c = inner - 0.0045, out
            w = c - a
            if style == "vallee":
                pts = [(a, vt), (c, vt), (c, vt + 0.55 * (top - vt)), (c - 0.24 * w, top), (a + 0.12 * w, top), (a, vt + 0.72 * (top - vt))]
            else:
                pts = [(a, vt), (c, vt)] + [((a + c) / 2 + w / 2 * math.cos(t), vt + 0.4 * (top - vt) + (0.6 * (top - vt)) * math.sin(t)) for t in np.linspace(0.0, math.pi, 9)]
            shells.append([(s * x, y) for x, y in pts])
    elif style == "plat":
        q = top - vt
        shells.append([(-out, vt), (out, vt), (out, vt + 0.62 * q), (out - 0.010, top - 0.002), (0.40 * out, top + 0.002), (-0.40 * out, top + 0.002), (-out + 0.010, top - 0.002), (-out, vt + 0.62 * q)])
    elif style == "simple":
        q = top - vt
        shells.append([(-out, vt), (out, vt), (out - 0.004, vt + 0.45 * q), (out - 0.30 * out, top), (-out + 0.30 * out, top), (-out + 0.004, vt + 0.45 * q)])
    else:
        q = top - vt
        w = out - 0.010 if m.train != "culbute" else out - 0.007
        a, c = (0.50, 0.55) if m.train != "culbute" else (0.74, 0.86)
        shells.append([(-w, vt), (w, vt), (w, vt + a * q), (c * w, top), (-c * w, top), (-w, vt + a * q)])
    soft = 0.006 if style != "tole" else 0.011
    ends = (z0 + 0.0005, z1 - 0.0005) if style != "tole" else (z0 + 0.008, z1 - 0.008)
    for pts in shells:
        mo.add(prism([(x, y - (0.02 if y <= vt + 1e-6 else 0)) for x, y in pts], ends[0], ends[1], soft), 0.004)
        xs = [q[0] for q in pts]
        mo.add(box(((min(xs) + max(xs)) / 2, vt + 0.0035, mid), (max(xs) - min(xs) + (0.007 if style != "tole" else 0.018), 0.007 if style != "tole" else 0.004, long - 0.001), 0.0015), 0.003)
    # relief : nervures, bossages des vis
    zs = b.zs
    screws = []
    for pts in shells:
        xs = [q[0] for q in pts]
        lo, hi = min(xs), max(xs)
        n = max(3, len(zs)) if style != "tole" else 3
        for z in np.linspace(z0 + 0.014, z1 - 0.014, n):
            for x, s in ((lo, -1), (hi, 1)):
                if style == "vallee" and abs(x) < out - 0.01:
                    continue
                e = x + s * (0.0015 if style != "tole" else 0.004)
                if style != "tole":
                    mo.add(rod((e - s * 0.004, vt, z), (e - s * 0.004, vt + 0.020, z), 0.0082, edge=0.0015), 0.005)
                    screws.append((e - s * 0.004, vt + 0.020, z))
                else:
                    screws.append((e, vt + 0.0042, z))
    if style in ("vallee", "plat", "simple"):
        for pts in shells:
            xs = [q[0] for q in pts if q[1] > vt + 0.8 * (top - vt)]
            lo, hi = min(xs), max(xs)
            if style == "simple":
                for x in np.linspace(lo + 0.010, hi - 0.010, 5):
                    mo.add(box((x, top + 0.0002, mid), (0.0042, 0.0060, long - 0.05), 0.0015), 0.003)
            elif style == "vallee":
                for x in (lo + 0.007, hi - 0.007):
                    mo.add(box((x, top, mid), (0.0040, 0.0050, long - 0.04), 0.0015), 0.003)
    if style == "plat":
        if look["text"] if "text" in look else False:
            for s in (-1, 1):
                for x in np.linspace(0.040, out - 0.016, 3)[1:]:
                    mo.add(box((s * x, top + 0.0008, z0 + 0.05), (0.0035, 0.0045, 0.070), 0.0012), 0.003)
    if style == "tole":
        for z in np.linspace(z0 + 0.05, z1 - 0.05, 3):
            mo.add(box((0, top - 0.0005, z), (0.9 * out, 0.0045, 0.010), 0.002), 0.006)
    # creux
    for pts in shells:
        p2 = np.array(pts)
        c = p2.mean(0)
        inside = [(c[0] + (x - c[0]) * (1 - wall / (abs(x - c[0]) + 1e-6)) if abs(x - c[0]) > wall else x, y - wall if y > vt + 1e-6 else vt - 0.02) for x, y in pts]
        mo.cut(prism(inside, ends[0] + wall, ends[1] - wall, max(soft - 0.002, 0.002)), 0.002)
    if style == "plat":                  # gorge centrale, où dorment les bobines ou les fils
        mo.add(both(box((0, top - 0.004, mid), (0.056 + 2 * wall, 0.018 + 2 * wall, long - 0.030 + 2 * wall), 0.005), prism(shells[0], z0, z1, soft)), 0.002)
        mo.cut(box((0, top + 0.004, mid), (0.056, 0.026, long - 0.030), 0.004), 0.003)
    wells = m.train in ("dohc", "quatre") or look["cover"] == "simple" and m.diesel
    if wells and style in ("plat", "simple"):
        for z in zs:
            mo.add(rod((0, vt - 0.003, z), (0, top - (0.0075 if style == "plat" else 0.004), z), 0.0168, edge=0.001), 0.002)
            mo.cut(rod((0, vt - 0.02, z), (0, top + 0.03, z), 0.0138, edge=0.001), 0)
    s = mo.solid(mat, 0.0003)
    s = s - block((-0.5, vt - 0.05, -1), (0.5, vt + 0.0002, 1), "alu_fin")
    if style == "vallee":                # platine centrale
        w = inner - 0.0055
        y = vt + 0.42 * (top - vt)
        s = s + plate([(-w, y - 0.006), (w, y - 0.006), (w, y), (w - 0.004, y + 0.003), (-w + 0.004, y + 0.003), (-w, y)], z0 + 0.006, z1 - 0.006, "cache_bis" if "cache_bis" in look["paint"] else mat)
        for z in np.linspace(z0 + 0.03, z1 - 0.03, 4):
            screws.append((0.0, y + 0.0032, z))
        m.plate = y + 0.003
    m.cover_top, m.cover_out = top, out
    for bank in m.banks:
        p = Piece("cache_%d" % bank.index)
        p.light = 0.0006
        p.put(pose(m, s, bank))
        up = heading(bank, 0, 1)
        for u, v, z in screws:
            p.bolt(spot(m, bank, u, v, z), up, 0.0046, 0.0050, "zinc" if style != "tole" else "acier_noir")
        # bouchon de remplissage et reniflard : une seule rangée les porte
        if bank.index == 0 or m.kind == "V":
            u = {"vallee": -(inner + out) / 2, "jumelle": (inner + out) / 2, "plat": 0.62 * out, "simple": -0.02, "tole": 0.0}[style]
            z = z1 - 0.052 if bank.index == 0 else z0 + 0.052
            rot = Vector((0, 0, 1)).rotation_difference(up).to_matrix()
            if bank.index == 0:
                p.lathe(spot(m, bank, u, top - 0.003, z), [(0.0205, 0.0), (0.0205, 0.005), (0.0250, 0.006), (0.0250, 0.006), (0.0250, 0.0165), (0.0235, 0.0185), (0.0, 0.0190)], "plastique", seg=26, rot=rot)
                p.slab([(-0.020, -0.0035), (0.020, -0.0035), (0.020, 0.0035), (-0.020, 0.0035)], 0.0, 0.007, "plastique", lambda i, j, h, bank=bank, u=u, z=z: spot(m, bank, u + i, top + 0.0150 + h, z + j), bevel=0.001)
            z2 = z0 + 0.045 if bank.index == 0 else z1 - 0.045
            p.lathe(spot(m, bank, u, top - 0.002, z2), [(0.0100, 0.0), (0.0100, 0.010), (0.0078, 0.012), (0.0078, 0.026), (0.0090, 0.028), (0.0078, 0.030)], "zinc", seg=16, rot=rot)
        text = look.get("text", "")
        if text:
            size = 0.017 if len(text) < 12 else 0.0145
            wide = size * 0.62 * len(text)
            size *= min(1.0, (long - 0.05) / max(wide, 1e-6))
            spot_u = {"vallee": (inner + out) / 2, "jumelle": -(inner + out) / 2, "plat": 0.66 * out, "simple": 0.0, "tole": 0.0}[style]
            high = top + (0.0005 if style != "simple" else 0.0034)
            r = Vector((0, 0, -1.0 if up.x > -0.1 else 1.0))      # se lit du dehors, sur chaque rangée
            p.text(text, spot(m, bank, spot_u, high, mid), size, r, up.cross(r), mat="lettres" if mat == "cache" else "usine", depth=0.0016)
        m.pieces[p.name] = p


# --- distribution ------------------------------------------------------------------------------------------------------------------
def wrap(circles, n=11):
    """Courroie tendue autour de poulies [(x, y, rayon, sens)] parcourues en sens antihoraire ; sens -1 : galet au dos."""
    k = len(circles)
    away, near = [], []
    for i in range(k):
        x0, y0, r0, s0 = circles[i]
        x1, y1, r1, s1 = circles[(i + 1) % k]
        dx, dy = x1 - x0, y1 - y0
        d = math.hypot(dx, dy)
        t = math.atan2(dy, dx) - math.asin(max(-1.0, min(1.0, (s1 * r1 - s0 * r0) / d)))
        nx, ny = -math.sin(t), math.cos(t)
        away.append((x0 - s0 * r0 * nx, y0 - s0 * r0 * ny))
        near.append((x1 - s1 * r1 * nx, y1 - s1 * r1 * ny))
    pts = []
    for i in range(k):
        x, y, r, s = circles[i]
        a = near[i - 1]
        b = away[i]
        a0, a1 = math.atan2(a[1] - y, a[0] - x), math.atan2(b[1] - y, b[0] - x)
        turn = (a1 - a0) * s % (2 * math.pi)
        if turn > 1.9 * math.pi:
            turn = 0.0
        steps = max(2, int(math.ceil(turn / math.pi * n)) + 1)
        for q in range(steps):
            g = a0 + s * turn * q / (steps - 1)
            pts.append((x + r * math.cos(g), y + r * math.sin(g)))
    return pts


def ribbon(p, pts, z, width, thick, mat):
    """Bande fermée : dessus, dessous et tranches ; le dépliage compte les mètres (défilement dans le jeu)."""
    n = len(pts)
    run = [0.0]
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        run.append(run[-1] + math.hypot(b[0] - a[0], b[1] - a[1]))
    total = run[-1]
    snap = round(total / 0.016) * 0.016 / total               # un nombre entier de maillons
    rows = []
    for i in range(n + 1):
        a, b, c = pts[(i - 1) % n], pts[i % n], pts[(i + 1) % n]
        tx, ty = c[0] - a[0], c[1] - a[1]
        l = math.hypot(tx, ty) or 1.0
        nx, ny = ty / l, -tx / l                               # vers l'extérieur
        rows.append(((b[0] + nx * thick, b[1] + ny * thick), b, run[i] * snap))
    for face in range(4):
        verts, uv, faces = [], [], []
        for (o, q, s) in rows:
            e = {0: ((o, 1), (o, -1)), 1: ((q, -1), (q, 1)), 2: ((q, 1), (o, 1)), 3: ((o, -1), (q, -1))}[face]
            for j, (xy, side) in enumerate(e):
                verts.append((xy[0], xy[1], z + side * width / 2))
                uv.append((s, j * 1.0 if face < 2 else (0.02 if face == 2 else 0.98)))
        for i in range(n):
            faces.append((2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2))
        p.add(verts, faces, mat, uv=uv)
    return total * snap


def pignon(p, r, width, bore, chain, mat="usine", hub=None, spokes=5, bolts=0):
    """Roue dentée pleine d'évidements ; dents taillées dans la masse."""
    teeth = max(12, int(round(2 * math.pi * r / 0.008)))
    pts = []
    for i in range(teeth):
        for f, h in (((0.0, 0.0), (0.28, 0.0014), (0.62, 0.0014), (0.90, 0.0)) if not chain else ((0.0, -0.0022), (0.36, 0.0022), (0.56, 0.0022), (0.92, -0.0022))):
            a = 2 * math.pi * (i + f) / teeth
            pts.append(((r + h - 0.0014) * math.cos(a), (r + h - 0.0014) * math.sin(a)))
    s = plate(pts, -width / 2, width / 2, mat)
    if r > 0.034:
        s = s - drill((0, 0, width * 0.18), (0, 0, width), r - 0.010, mat, seg=36) - drill((0, 0, -width), (0, 0, -width * 0.18), r - 0.010, mat, seg=36)
        s = s + drill((0, 0, -width / 2 - 0.004), (0, 0, width / 2), 0.021, mat, seg=26)
        gap = (r - 0.010 - 0.021)
        for i in range(spokes):
            a = 2 * math.pi * i / spokes
            c = 0.021 + gap / 2
            s = s - drill((c * math.cos(a), c * math.sin(a), -0.05), (c * math.cos(a), c * math.sin(a), 0.05), min(gap * 0.44, c * math.sin(math.pi / spokes) * 0.78), mat, seg=20)
    if hub:                               # poulie réglable : moyeu rapporté, trous allongés et vis
        s = s + (drill((0, 0, width / 2 - 0.002), (0, 0, width / 2 + 0.0035), min(0.030, r - 0.012), hub, seg=36))
    s = s - drill((0, 0, -0.05), (0, 0, 0.05), bore, mat, seg=20)
    p.put(s, refine=0)
    if hub:
        for i in range(bolts):
            a = 2 * math.pi * (i + 0.5) / bolts
            p.bolt((0.0245 * math.cos(a), 0.0245 * math.sin(a), width / 2 + 0.0035), (0, 0, 1), 0.0042, 0.0042, "acier_noir")
    p.bolt((0, 0, width / 2 + (0.0035 if hub else 0.0)), (0, 0, 1), 0.0088, 0.0085, "zinc")


def galet(p, x, y, z, r, width, mat="poulie"):
    s = drill((x, y, z - width / 2), (x, y, z + width / 2), r, mat, seg=32) - drill((x, y, z + width / 2 - 0.004), (x, y, z + 0.05), r - 0.005, mat, seg=28)
    p.put(s, refine=0)
    p.lathe((x, y, z + width / 2 - 0.004), [(0.0105, 0.0), (0.0105, 0.0035)], "usine", seg=20)
    p.bolt((x, y, z + width / 2 - 0.0005), (0, 0, 1), 0.0078, 0.0065, "zinc")
    p.lathe((x, y, m_floor(z)), [(0.012, 0.0), (0.012, z - width / 2 - m_floor(z))], "acier_noir", seg=16)


def m_floor(z):
    return z - 0.026


def distribution(m):
    chain = m.spec["drive"] != "courroie"
    B, zt = m.B, m.zt
    w = 0.026 if not chain else 0.011
    pitch = 0.008
    p = Piece("distribution")
    snout = 0.165 * B
    # rayons : l'arbre à cames tourne deux fois moins vite
    if len(m.cams) == 2:
        both_ = m.ucam >= 0.047
        big = min(0.060, m.ucam - 0.0035) if both_ else 0.056
    else:
        both_, big = True, 0.050 if m.train != "culbute" else 0.046
    teeth = 2 * int(big * 2 * math.pi / pitch / 2)
    big = teeth * pitch / (2 * math.pi)
    small = big / 2
    if small < snout + 0.003:
        small = snout + 0.003
    m.cam_wheel, m.crank_wheel = big, small
    driven = [q for q in m.shafts if both_ or q[1] in ("a", "d")]
    m.info["roues"] = [round(big, 5), round(small, 5), round(zt, 5), 1 if both_ else 0]
    m.driven = driven
    spot_of = {(a, k): (x, y) for a, k, x, y in m.shafts}
    loops = []
    if m.kind == "L":
        top = [(x, y, big, 1) for a, k, x, y in sorted(driven, key=lambda q: -q[2])]
        r_id = 0.026
        xr, yr = top[0][0], top[0][1]
        xl, yl = top[-1][0], top[-1][1]
        left = ((xl - big - small) / 2 - r_id + 0.011, yl * 0.50, r_id, -1)
        right = ((xr + big + small) / 2 - r_id + 0.007, yr * 0.40, r_id, 1)
        loops.append(([(0, 0, small, 1), right] + top + [left], zt))
    elif m.kind == "V" and not chain:
        rows = {}
        for a, k, x, y in driven:
            rows.setdefault(1 if x > 0 else -1, []).append((x, y))
        r = sorted(rows[1], key=lambda q: q[1])
        l = sorted(rows[-1], key=lambda q: -q[1])
        line = min(r[-1][1], l[0][1]) + big
        rc = 0.028
        loops.append(([(0, 0, small, 1), (small + 0.040, 0.066, 0.024, -1)] + [(x, y, big, 1) for x, y in r] + [(0, line - 0.030 + rc, rc, -1)] + [(x, y, big, 1) for x, y in l] + [(-small - 0.040, 0.066, 0.024, -1)], zt))
    elif m.kind == "H" and not chain:
        r = sorted([(x, y) for a, k, x, y in driven if x > 0], key=lambda q: q[1])
        l = sorted([(x, y) for a, k, x, y in driven if x < 0], key=lambda q: -q[1])
        loops.append(([(0, 0, small, 1), (small + 0.036, -0.028, 0.022, -1)] + [(x, y, big, 1) for x, y in r] + [(x, y, big, 1) for x, y in l] + [(-small - 0.036, -0.028, 0.022, -1)], zt))
    else:
        for i, s in enumerate((1, -1)):
            row = [(x, y) for a, k, x, y in driven if x * s > 0]
            c = np.array([[0.0, 0.0]] + row)
            mid = c.mean(0)
            order = sorted(row, key=lambda q: math.atan2(q[1], q[0]) if s > 0 else (math.atan2(q[1], q[0]) % (2 * math.pi)))
            loops.append(([(0, 0, small, 1)] + [(x, y, big, 1) for x, y in order], zt - i * 0.014))
    lengths = []
    for circles, z in loops:
        lengths.append(ribbon(p, wrap(circles), z, w, 0.0032 if not chain else 0.0050, "courroie" if not chain else "chaine"))
        for x, y, r, s in circles:
            if (abs(x) > 1e-6 or abs(y) > 1e-6) and not any(abs(x - q[2]) < 1e-6 and abs(y - q[3]) < 1e-6 for q in m.shafts):
                galet(p, x, y, z, r, w - 0.002)
        if chain:                        # guides de chaîne le long des brins
            pts = wrap(circles)
            for i in range(len(pts)):
                a, c = np.array(pts[i]), np.array(pts[(i + 1) % len(pts)])
                d = np.linalg.norm(c - a)
                if d > 0.09:
                    t = (c - a) / d
                    nrm = np.array([t[1], -t[0]])
                    q0, q1 = a + t * d * 0.16, a + t * d * 0.84
                    out = [q0 + nrm * 0.0056, q0 + nrm * 0.013, (q0 + q1) / 2 + nrm * 0.018, q1 + nrm * 0.013, q1 + nrm * 0.0056]
                    p.put(plate([tuple(v) for v in out], z - 0.007, z + 0.007, "plastique_gris"), refine=0)
    m.loops = loops
    m.pieces["distribution"] = p
    # roues dentées
    q = Piece("pignon_vilo")
    for i, (circles, z) in enumerate(loops):
        teeth_ring = Piece("x")
        pignon(teeth_ring, small, w, snout + 0.0002, chain)
        for v, f, mats, heat in teeth_ring.sheets:
            v = v.copy()
            v[:, 2] += z - zt
            q.sheets.append((v, f, mats, heat))
    m.pieces["pignon_vilo"] = q
    q = Piece("pignon")
    pignon(q, big, w, 0.0126, chain)
    m.pieces["pignon"] = q
    q = Piece("pignon_reglable")
    pignon(q, big, w, 0.0126, chain, mat="alu_fin", hub="anodise", bolts=5)
    m.pieces["pignon_reglable"] = q
    if not both_:                        # le second arbre est mené par une paire d'engrenages
        q = Piece("engrenage")
        pignon(q, m.ucam - 0.0002, 0.010, 0.0126, True)
        m.pieces["engrenage"] = q
    carter_distribution(m, chain)


def carter_distribution(m, chain):
    """Devant la distribution : carter d'aluminium (chaîne) ou demi-cache en plastique (courroie)."""
    zt, zf = m.zt, m.zf
    p = Piece("carter_distribution")
    circles = []
    if chain:
        for loop, z in m.loops:
            circles += [(x, y, r + 0.016) for x, y, r, s in loop]
        circles += [(0, 0, 0.062), (m.W * 0.8, m.sk + 0.012, 0.012), (-m.W * 0.8, m.sk + 0.012, 0.012)] if m.kind != "H" else [(0, 0, 0.066)]
        circles += [(q[2], q[3], 0.043) for q in m.shafts]      # les arbres menés par engrenage aussi
        mat, wall, z0, z1 = "alu", 0.0040, zf + 0.0005, zt + 0.021
        low = m.sk if m.kind != "H" else -1
    else:
        high = 0.42 * max(q[3] for q in m.shafts) if m.kind != "H" else 0.05
        circles = [(0, 0, m.crank_wheel + 0.020)] + [(x, min(y, high), r + 0.012) for x, y, r, s in m.loops[0][0] if y < 1.4 * high and abs(x) < 0.11]
        mat, wall, z0, z1 = "plastique", 0.0026, zt - 0.017, zt + 0.019
        low = m.sk + 0.004 if m.kind != "H" else -1
    out = [(x, max(y, low)) for x, y in hull(circles, 40)]
    mo = Moule((min(q[0] for q in out) - 0.014, min(q[1] for q in out) - 0.004, z0 - 0.002), (max(q[0] for q in out) + 0.014, max(q[1] for q in out) + 0.014, z1 + 0.010), 0.0024)
    mo.add(prism(out, z0 - 0.004, z1, 0.006), 0)
    if chain:
        mo.add(rod((0, 0, z1 - 0.004), (0, 0, z1 + 0.006), 0.034, edge=0.002), 0.004)
        for x, y, r, s in {(round(q[0], 4), round(q[1], 4), round(q[2], 4), q[3]) for loop, z in m.loops for q in loop}:
            if abs(x) + abs(y) > 0.01:
                mo.add(rod((x, y, z1 - 0.004), (x, y, z1 + 0.0035), r * 0.86, edge=0.003), 0.006)
                mo.add(path([(0, 0, z1), (x, y, z1)], 0.0045), 0.005)
    mo.cut(prism(out, z0 - 0.05, z1 - wall, 0.005, grow=-wall), 0.002)
    s = mo.solid(mat, 0.0004)
    s = s - block((-1, -1, z0 - 0.05), (1, 1, z0), mat) - drill((0, 0, z0), (0, 0, z1 + 0.05), 0.165 * m.B + 0.0015, "durite", seg=32)
    p.light = 0.0008
    p.put(s)
    n = len(out)
    per = [0.0]
    for i in range(n):
        per.append(per[-1] + math.dist(out[i], out[(i + 1) % n]))
    c = np.mean(out, 0)
    count = int(per[-1] / 0.075)
    for i in range(count):
        d = per[-1] * i / count
        k = next(j for j in range(n) if per[j + 1] >= d)
        a, b = np.array(out[k]), np.array(out[(k + 1) % n])
        q = a + (b - a) * (d - per[k]) / max(per[k + 1] - per[k], 1e-9)
        q = q + (c - q) / np.linalg.norm(c - q) * 0.0075
        if q[1] < low + 0.02 and chain:
            continue
        p.bolt((q[0], q[1], z1 - 0.0005), (0, 0, 1), 0.0044, 0.0045, "zinc" if chain else "acier_noir")
    m.pieces["carter_distribution"] = p


def build(m):
    """Tout le haut du moteur."""
    culasse(m)
    joint(m)
    goujons(m)
    soupapes(m)
    cames(m)
    culbuteurs(m)
    cache(m)
    distribution(m)
