"""Découpe d'une carrosserie : vitres, portes, ailes, capot, coffre, feux, boucliers."""
import numpy as np

from carrosserie import Shell, outline, smax, smin

X = lambda p: p[..., 0]
Y = lambda p: p[..., 1]
Z = lambda p: p[..., 2]


def rect(cu, cv, w, h):
    return [(cu - w / 2, cv - h / 2), (cu + w / 2, cv - h / 2), (cu + w / 2, cv + h / 2), (cu - w / 2, cv + h / 2)]


def band(f, w):
    """Bande étroite de part et d'autre de f = 0."""
    return [lambda p: f(p) - w, lambda p: -f(p) - w]


def edge_line(spec):
    """Bord presque vertical : (y à 60 cm du sol, inclinaison)."""
    return lambda p: spec[0] + spec[1] * (Z(p) - 0.6)


def carve(b, grid=None):
    c, k = b.c, b.c["cuts"]
    sh = Shell(b, b.grid() if grid is None else grid)
    fa, ra = b.axles

    # Bas de caisse et passages de roues
    sh.cut(lambda p: b.sill(Y(p)) - Z(p))
    sh.drop(lambda p: Z(p) < b.sill(Y(p)))
    for i in (0, 1):
        near = lambda p, i=i: (np.abs(Y(p) - b.axles[i]) < 0.62) & (X(p) > 0.45) & (Z(p) < 0.85)
        sh.cut(lambda p, i=i: b.arch(p, i), near)
        sh.drop(lambda p, i=i: near(p) & (b.arch(p, i) < 0))

    # Lignes de maillage le long des reliefs : haut des boucliers, lèvres d'arches
    for bz, way, start in ((c["bump_f"]["z"], 1, fa + 0.20), (c["bump_r"]["z"], -1, 0.20 - ra)):
        edge = lambda p: (way * Y(p) > start) & (np.abs(Z(p) - bz) < 0.024)
        sh.refine(edge, 0.036, 1)
        for dz in (0.014, 0.008, 0.002, -0.004, -0.010):
            sh.cut(lambda p: Z(p) - bz - dz, lambda p: (way * Y(p) > start) & (np.abs(Z(p) - bz) < 0.06))
    for i in (0, 1):
        for d in (0.006, 0.016, 0.028, 0.042):
            sh.cut(lambda p: b.arch(p, i) - d, lambda p: (b.arch(p, i) < 0.09) & (X(p) > 0.5) & (Z(p) < 0.85))

    # Vitrage
    ws_top, bl_top = c["windshield"]["top"][0], c["backlight"]["top"][0]
    screen = lambda p: smax(smax(b.sd(p) + k["a_pillar"], b.rf(p) + k["header"], 0.05), 0.021 - b.lo(p), 0.04)
    sh.claim("windshield", screen, lambda p: (np.abs(b.ws(p)) < 0.20) & (Y(p) > ws_top - 0.15) & (b.lo(p) > -0.01),
             gap=0, mat="glass", rim=("frit", 0.017), fine=0.030)
    low = (lambda p: k["back_low"] - b.over(p)) if k["back_low"] is not None else (lambda p: 0.019 - b.lo(p))
    rear = lambda p: smax(smax(b.sd(p) + k["back_side"], b.rf(p) + k["back_top"], 0.05), low(p), 0.05)
    sh.claim("backlight", rear, lambda p: (np.abs(b.bl(p)) < 0.20) & (Y(p) < bl_top + 0.15) & (b.over(p) > -0.02),
             gap=0, mat="glass", rim=("frit", 0.015), fine=0.022)
    side = lambda p: (np.abs(b.sd(p)) < 0.035) & (b.over(p) > -0.03) & (X(p) > 0.25)
    lead = k["a_pillar"] + 0.008
    glass_f = lambda p: smax(smax(smax(b.ws(p) + lead, b.rf(p) + k["rail"], 0.04), k["win_low"] - b.over(p), 0.03),
                             k["win_front"][0] - Y(p), 0.03)
    glass_r = lambda p: smax(smax(smax(b.bl(p) + k["c_pillar"], b.rf(p) + k["rail"], 0.05),
                                  k["win_low"] - b.over(p), 0.03), Y(p) - k["win_rear"][1], 0.03)
    sh.claim("win_f", glass_f, side, gap=0, mat="glass", rim=("trim", 0.011), fine=0.024)
    sh.claim("win_r", glass_r, side, gap=0, mat="glass", rim=("trim", 0.011), fine=0.024)

    # Avant : phares, calandre, prise d'air, antibrouillards
    nose = lambda p: Y(p) > fa + 0.18
    lamp = outline(k["headlight"], 0.020)
    if k.get("round"):
        lamp = lambda x, z: np.min([np.hypot(x - xc, z - zc) - r for xc, zc, r in k["round"]], axis=0)
    front_wrap = c["nose"] - k.get("wrap_f", 0.215)
    sh.claim("headlight", lambda p: smax(lamp(X(p), Z(p)), front_wrap - Y(p), 0.03), nose, gap=0.005, mat="lens",
             fine=0.017)
    if k.get("modern"):                              # le clignotant n'est plus qu'un filet au bord de l'aile
        low = min(q[1] for q in k["headlight"][-2:]) + 0.030
        sh.paint([lambda p: k["indicator"] - X(p), lambda p: Z(p) - low - 0.10 * (X(p) - k["indicator"])], "indicator", ["headlight"])
    elif not k.get("round"):
        sh.paint(lambda p: k["indicator"] - X(p), "indicator", ["headlight"])
        sh.paint(band(lambda p: X(p) - k["indicator"], 0.003), "trim", ["headlight"])
    if k.get("grille"):
        mouth = outline(k["grille"], 0.014)
        sh.claim("grille", lambda p: mouth(X(p), Z(p)), nose, gap=0, mat="liner", rim=(k.get("grille_rim", k["slat_mat"]), 0.009),
                 fine=0.017)
    intake = outline(k["intake"], 0.022)
    sh.claim("intake", lambda p: intake(X(p), Z(p)), nose, gap=0, mat="liner", fine=0.024)
    if k.get("fog"):
        fx, fz, fr = k["fog"]
        sh.claim("fog", lambda p: np.hypot(X(p) - fx, Z(p) - fz) - fr, nose, gap=0, mat="lamp_white",
                 rim=("trim", 0.008), fine=0.016)

    if k.get("blinker"):
        flash = outline(k["blinker"], 0.012)       # clignotants logés dans le bouclier
        sh.claim("blinker", lambda p: flash(X(p), Z(p)), nose, gap=0, mat="trim" if k.get("modern") else "indicator",
                 rim=("trim", 0.006), fine=0.016)

    # Arrière : feux
    tail = lambda p: Y(p) < ra - 0.18
    lamp_r = outline(k["taillight"], 0.018)
    if k.get("round_tail"):
        lamp_r = lambda x, z: np.min([np.hypot(x - xc, z - zc) - r for xc, zc, r in k["round_tail"]], axis=0)
    rear_wrap = c["tail"] + k.get("wrap_r", 0.190)
    sh.claim("taillight", lambda p: smax(lamp_r(X(p), Z(p)), Y(p) - rear_wrap, 0.03), tail, gap=0.005,
             mat="taillight", fine=0.010 if k.get("round_tail") else 0.017)
    for axis, at, mat in k["tail_split"]:
        if axis == "z":
            way = 1 if at > 0.7 else -1
            sh.paint(lambda p: way * (at - Z(p)), mat, ["taillight"])
        elif axis == "x":
            sh.paint(lambda p: at - X(p), mat, ["taillight"])
        else:
            sh.paint(lambda p: smax(Z(p) - at[0], X(p) - at[1], 0.004), mat, ["taillight"])
    for axis, at, mat in k["tail_split"]:
        if axis == "z":
            sh.paint(band(lambda p: at - Z(p), 0.0025), "trim", ["taillight"])
        elif axis == "x":
            sh.paint(band(lambda p: at - X(p), 0.0025), "trim", ["taillight"])
        else:
            sh.paint(band(lambda p: smax(Z(p) - at[0], X(p) - at[1], 0.004), 0.0025), "trim", ["taillight"])

    for xc, zc, r, mat in k.get("tail_core", ()):
        sh.refine(lambda p, xc=xc, zc=zc, r=r: (np.hypot(X(p) - xc, Z(p) - zc) < r * 1.35) & tail(p), 0.011, 3)
        sh.paint(lambda p, xc=xc, zc=zc, r=r: np.hypot(X(p) - xc, Z(p) - zc) - r, mat, ["taillight"])

    # Boucliers
    front_low = c["bump_f"]["z"] + 0.020
    rear_low = c["bump_r"]["z"] + 0.020
    sh.claim("bumper_f", lambda p: Z(p) - front_low, lambda p: Y(p) > fa + 0.16, gap=0.004, mat=k["bumper"])
    sh.claim("bumper_r", lambda p: Z(p) - rear_low, lambda p: Y(p) < ra - 0.16, gap=0.004, mat=k["bumper"])

    # Capot et grille d'auvent
    hood = lambda p: smax(smax(b.sd(p) + k["hood_side"], b.fr(p) + k["hood_front"], 0.05),
                          k["hood_gap"] - b.ws(p), 0.03)
    base = c["windshield"]["base"][0]
    top = lambda p: (np.abs(b.lo(p)) < 0.20) & (b.fr(p) < 0.0) & (Y(p) > base - 0.30) & (b.ws(p) > -0.02)
    sh.claim("hood", hood, top, gap=0.005)
    sh.claim("cowl", lambda p: smax(b.sd(p) + 0.062, b.ws(p) - 0.080, 0.02),
             lambda p: top(p) & (b.lo(p) < 0.022) & (Y(p) < base + 0.15), gap=0.003, mat="black_plastic")

    # Coffre ou hayon
    behind = lambda p: Y(p) < bl_top + 0.10
    upper = lambda p: smax(k["lid_high"] - Z(p), b.sd(p) + k["lid_side"], 0.03)
    lid = lambda p: smax(smin(upper(p), X(p) - k["lid_x"], 0.03), k["lid_low"] - Z(p), 0.03)
    if k["lid_top"] is not None:
        full = lambda p: smax(lid(p), b.rf(p) + k["lid_top"], 0.04)
        zone = behind
    else:
        full = lambda p: smax(lid(p), 0.050 - b.bl(p), 0.03)
        zone = lambda p: behind(p) & (b.bl(p) > -0.01) & (b.lo(p) < 0.03)
    sh.claim("trunk", full, zone, gap=0.005, fine=0.032)

    # Poignées, trappe à essence, portes
    flank = lambda p: (X(p) > 0.25) & (np.abs(b.sd(p)) < 0.06)
    for key in ("handle", "handle2"):
        if k.get(key):
            yh, dz = k[key]
            pull = outline(rect(yh, float(b.belt(yh)) + dz, 0.165, 0.052), 0.020)
            sh.claim(key, lambda p: pull(Y(p), Z(p)), flank, gap=0, mat="paint" if k.get("modern") else "trim", fine=0.016)
    if k.get("fuel"):
        yf, zf = k["fuel"]
        flap = outline(rect(yf, zf, 0.165, 0.165), 0.030)
        sh.claim("fuel", lambda p: flap(Y(p), Z(p)), flank, gap=0.004, fine=0.024)
    df, dr = edge_line(k["door_front"]), edge_line(k["door_rear"])
    fr_ = k["frame"]
    top_f = lambda p: smax(b.ws(p) + lead - fr_, b.rf(p) + k["rail"] - fr_, 0.04)
    door_f = lambda p: smax(smax(top_f(p), smax(Y(p) - df(p), dr(p) - Y(p), 0.02), 0.03), k["door_low"] - Z(p), 0.05)
    sh.claim("door_f", door_f, flank, gap=0.005)
    if k.get("door2_rear"):
        d2 = edge_line(k["door2_rear"])
        top_r = lambda p: smax(b.bl(p) + k["c_pillar"] - fr_, b.rf(p) + k["rail"] - fr_, 0.05)
        back = lambda p: smax(d2(p) - Y(p), 0.050 - b.arch(p, 1), 0.04)
        door_r = lambda p: smax(smax(top_r(p), smax(Y(p) - dr(p), back(p), 0.02), 0.03), k["door_low"] - Z(p), 0.05)
        sh.claim("door_r", door_r, flank, gap=0.005)

    # Ailes avant
    pillar = lambda p: smax(-b.over(p) - 0.004, b.ws(p) - 0.030, 0.01)
    wing = lambda p: np.maximum(df(p) - Y(p), -pillar(p))
    ahead = lambda p: (Y(p) > k["door_front"][0] - 0.06) & (X(p) > 0.40)
    front_face = lambda p: ahead(p) & (b.fr(p) > -0.075) & (Z(p) < 0.80)
    sh.claim("fender", lambda p: np.where(front_face(p), np.maximum(wing(p), k["nose_x"] - X(p)), wing(p)), ahead, gap=0.004)

    # Montant central noir, baguettes, liserés
    if k.get("b_trim"):
        y0, y1 = k["b_trim"]
        high = k["rail"] - 0.011
        sh.paint([lambda p: y0 - Y(p), lambda p: Y(p) - y1, lambda p: 0.012 - b.over(p), lambda p: b.rf(p) + high],
                 "trim", ["door_f", "door_r", ""],
                 lambda p: (X(p) > 0.25) & (np.abs(b.sd(p)) < 0.05) & (Y(p) > y0 - 0.08) & (Y(p) < y1 + 0.08)
                 & (b.over(p) > -0.05))
    if k.get("moulding"):
        zm = k["moulding"]
        sh.paint(band(lambda p: Z(p) - zm, 0.022) + [lambda p: 0.030 - b.arch(p, 0), lambda p: 0.030 - b.arch(p, 1)],
                 "moulding", ["door_f", "door_r", "fender", ""],
                 lambda p: (X(p) > 0.5) & (Y(p) < fa) & (Y(p) > ra) & (np.abs(Z(p) - zm) < 0.09))
    if k.get("arch_trim"):
        # élargisseurs d'ailes en plastique noir
        for i in (0, 1):
            sh.paint([lambda p, i=i: b.arch(p, i) - k["arch_trim"]], "moulding", ["door_f", "door_r", "fender", "bumper_f", "bumper_r", ""],
                     lambda p, i=i: (X(p) > 0.5) & (b.arch(p, i) < 0.12) & (Z(p) < 0.85))
    if k.get("two_tone"):
        # bas de caisse noir, façon « panda »
        sh.paint([lambda p: Z(p) - k["two_tone"]], "trim", ["door_f", "door_r", "fender", "fuel", ""], lambda p: (X(p) > 0.4) & (np.abs(Z(p) - k["two_tone"]) < 0.4))
    if k.get("skirt"):
        # bas de caisse, lèvre avant et diffuseur en plastique noir
        side_z, front_z, rear_z = k["skirt"]
        sh.paint([lambda p: Z(p) - side_z], "trim", ["door_f", "door_r", "fender", ""], lambda p: (X(p) > 0.4) & (Z(p) < side_z + 0.12) & (Y(p) < fa) & (Y(p) > ra))
        sh.paint([lambda p: Z(p) - front_z], "trim", ["bumper_f"], lambda p: Z(p) < front_z + 0.08)
        diffuser = lambda p: smax(Z(p) - rear_z, X(p) - 0.62 + 0.55 * (Z(p) - 0.25), 0.03)
        sh.paint([diffuser], "trim", ["bumper_r"], lambda p: Z(p) < rear_z + 0.08)
    if k.get("tail_band"):
        z0, z1, mat = k["tail_band"]
        sh.paint([lambda p: z0 - Z(p), lambda p: Z(p) - z1], mat, ["trunk"], lambda p: tail(p) & (np.abs(Z(p) - (z0 + z1) / 2) < 0.2))
    if k.get("strip"):
        sh.paint(band(lambda p: Z(p) - k["strip"], 0.017 if not k.get("strip_mat") else 0.009), k.get("strip_mat", "moulding"), ["bumper_f", "bumper_r"])
    sh.region = [r or "body" for r in sh.region]
    return sh
