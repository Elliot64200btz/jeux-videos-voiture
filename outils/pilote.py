"""Combinaison de pilote et casque intégral, pour les deux sexes. La combinaison est taillée sur la peau (mêmes os, mêmes
curseurs), un peu plus loin d'elle, puis le tissu est simulé (plis.py). Le casque est une coque calculée, tenue par la tête.

Usage : python3 pilote.py <dossier des personnages> <dossier des simulations> [--sans-simuler]
Sorties : tenues/<sexe>_pilote.glb, textures/pilote_<sexe>.jpg, pilote_<sexe>_nor.jpg, casque.jpg
"""
import glob
import math
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import gaussian_filter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cheveux as ch
import plis

smooth, unit = ch.smooth, ch.unit
SHEET = 2048
DARK = np.array([0.5, 0.985])                       # coin toujours noir de la texture du casque : joints et garniture


def clip(m, f):
    """Garde la partie f >= 0 d'un maillage, en coupant net les triangles à cheval."""
    T, s = m["T"], f >= 0
    n = s[T].sum(1)
    cuts = []
    for count, lone in ((1, True), (2, False)):
        t = T[n == count]
        j, r = (s[t] == lone).argmax(1), np.arange(len(t))
        cuts.append((lone, t[r, j], t[r, (j + 1) % 3], t[r, (j + 2) % 3]))
    pairs = np.concatenate([np.stack([a, q], 1) for _, a, b, c in cuts for q in (b, c)])
    u, inv = np.unique(np.sort(pairs, 1), axis=0, return_inverse=True)
    inv = inv.ravel() + len(f)
    k = (f[u[:, 0]] / (f[u[:, 0]] - f[u[:, 1]]))[:, None]
    faces, at = [T[n == 3]], 0
    for lone, a, b, c in cuts:
        ab, ac = inv[at:at + len(a)], inv[at + len(a):at + 2 * len(a)]
        at += 2 * len(a)
        faces += [np.stack([a, ab, ac], 1)] if lone else [np.stack([ab, b, c], 1), np.stack([ab, c, ac], 1)]
    T = np.concatenate(faces)
    used, back = np.unique(T, return_inverse=True)
    mix = lambda v: np.concatenate([v, v[u[:, 0]] * (1 - k) + v[u[:, 1]] * k])[used]
    out = {key: mix(v) for key, v in m.items() if key not in ("T", "M")}
    out["T"] = back.reshape(-1, 3)
    out["M"] = {key: mix(v) for key, v in m.get("M", {}).items()}
    return out


def bones4(W):
    """Les quatre os qui comptent le plus."""
    J = np.argsort(-W, 1)[:, :4]
    w = np.take_along_axis(W, J, 1)
    return J, w / np.maximum(w.sum(1, keepdims=True), 1e-9)


def font(size):
    files = [f for f in glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../projet/assets/**/*.ttf"), recursive=True)]
    files.sort(key=lambda f: (("bold" not in f.lower()) + ("black" not in f.lower()), f))
    return ImageFont.truetype(files[0], size) if files else ImageFont.load_default(size)


def stamp(text, u, v, wide):
    """Écriture posée sur la surface : u et v en mètres depuis son centre (v vers le haut), « wide » : sa largeur."""
    f = font(160)
    box = f.getbbox(text)
    w, h = box[2] - box[0], box[3] - box[1]
    img = Image.new("L", (w + 20, h + 20), 0)
    ImageDraw.Draw(img).text((10 - box[0], 10 - box[1]), text, fill=255, font=f)
    a = np.asarray(img, np.float32) / 255
    k = a.shape[1] / wide
    x, y = (u * k + a.shape[1] / 2).astype(int), (a.shape[0] / 2 - v * k).astype(int)
    ok = (x >= 0) & (x < a.shape[1]) & (y >= 0) & (y < a.shape[0])
    return np.where(ok, a[np.clip(y, 0, a.shape[0] - 1), np.clip(x, 0, a.shape[1] - 1)], 0.0)


def cut_suit(folder, gender):
    """La combinaison, taillée sur la peau : du col aux poignets et aux chevilles."""
    head = ch.Head(folder, gender)
    model = head.model
    bone = plis.joints(model)
    size = head.eye[1] / 1.675
    body = model.mesh("body")
    m = {"X": body["X"], "N": body["N"], "UV": body["UV"].astype(float), "T": body["T"], "W": plis.weights(model, "body"), "M": body["M"]}
    back = lambda X: smooth(0.03, -0.05, X[:, 2] - bone["Neck"][2])
    m = clip(m, head.chin - (0.062 - 0.030 * back(m["X"]) - 0.95 * np.maximum(np.abs(m["X"][:, 0]) / size - 0.052, 0)) * size - m["X"][:, 1])
    for side in ("Left", "Right"):
        wrist = bone[side + "Hand"]
        d = unit(wrist - bone[side + "ForeArm"])
        X = m["X"]
        m = clip(m, np.where(X[:, 0] * wrist[0] > 0.30 * size * abs(wrist[0]), (wrist - X) @ d + 0.010, 1.0))
    m = clip(m, m["X"][:, 1] - 0.080 * size)
    m["M"] = {k: v for k, v in m["M"].items() if np.abs(v).max() > 0.0008}
    m["UV"] = np.stack([(m["UV"][:, 0] - 0.375) / 0.625, m["UV"][:, 1]], 1)
    first, inv = plis.weld(m["X"])
    X, t = m["X"][first], inv[m["T"]]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    n = unit(plis.relax(plis.normals(X, t), t, 6))
    y = X[:, 1] / size
    names = [model.doc["nodes"][j]["name"] for j in model.doc["skins"][0]["joints"]]
    part = lambda *keys: m["W"][:, [i for i, b in enumerate(names) if any(k in b for k in keys)]].sum(1)
    arm, leg = part("Arm", "Hand", "Finger", "Thumb"), part("UpLeg", "Leg", "Foot", "Toe")
    off = (0.017 + 0.005 * leg[first] + 0.006 * smooth(0.46, 0.20, y) - 0.005 * arm[first] - 0.012 * np.exp(-((y - 1.035) / 0.026) ** 2)
           - 0.011 * smooth(1.42, 1.47, y) - 0.008 * smooth(0.13, 0.085, y))
    S = plis.relax(X + n * (off * size)[:, None], t, 5)
    S += n * np.maximum(off * size * 0.80 - ch.dot(S - X, n)[:, 0], 0)[:, None]
    m["X"], m["N"] = S[inv], plis.normals(S, t)[inv]
    m["arm"], m["leg"] = arm[:, None], leg[:, None]
    return head, m, size


def paint_suit(P, N, arm, leg, size, metre):
    """Dessin de la combinaison, d'après la place de chaque point sur le corps : deuxième couleur, parties sombres, coutures (hauteur)."""
    x, y, z = (P[..., k] / size for k in range(3))
    e = 0.0011
    band = lambda v, a, b: smooth(a - e, a + e, v) * smooth(b + e, b - e, v)
    over = lambda v, a: smooth(a - e, a + e, v)
    side = np.sign(x)
    arms, legs = arm > 0.5, leg > 0.5
    torso = ~arms & ~legs
    front = N[..., 2] > 0.15
    second = over(y, 1.365 + 0.05 * np.abs(x)) * (torso | arms)
    second = np.maximum(second, smooth(0.86, 0.90, N[..., 0] * side * 0.55 + N[..., 1] * 0.83) * arms)
    second = np.maximum(second, smooth(0.925, 0.945, N[..., 0] * side) * legs * (y < 0.98))
    second = np.maximum(second, band(y, 1.208, 1.250) * torso)
    ink = band(y, 1.016, 1.054) * ~arms
    ink = np.maximum(ink, smooth(0.93, 0.95, N[..., 0] * side) * band(y, 1.062, 1.200) * torso * 0.8)
    ink = np.maximum(ink, over(y, 1.446) * (np.abs(x) < 0.10))
    ink = np.maximum(ink, over(-y, -0.112) * legs)
    ink = np.maximum(ink, band(y, 1.198, 1.206) * torso)
    ink = np.maximum(ink, band(y, 1.252, 1.260) * torso)
    ink = np.maximum(ink, over(-np.abs(x), -0.0036) * front * band(y, 0.86, 1.45))
    buckle = band(y, 1.019, 1.051) * (np.abs(x) < 0.024) * front
    ink = ink * (1 - buckle)
    second = np.maximum(second, buckle)
    dash = over(np.abs(np.abs(x) - 0.017), 0.0) * over(-np.abs(np.abs(x) - 0.017), -0.0011) * front * band(y, 0.88, 1.44) * ((y / 0.0052) % 1 < 0.62)
    ink = np.maximum(ink, dash * 0.55)
    sign = stamp("ROUILLE & GOMME", np.where(front, 9, -x), y - 1.305, 0.25) * torso
    plate = torso * front * band(x, 0.050, 0.135) * band(y, 1.288, 1.330)
    label = stamp("GOMME +", x - 0.0925, y - 1.309, 0.068) * torso * front
    second = np.maximum(second * (1 - sign), np.maximum(sign, plate))
    ink = np.maximum(ink * (1 - np.maximum(sign, plate)), label)
    # coutures : un creux au bord de chaque pièce, matelassage aux épaules et aux genoux
    edge = sum(np.hypot(*np.gradient(gaussian_filter(k, 1.0))) for k in (np.where(sign + label > 0, 0, second), np.where(ink > 0.7, 1.0, 0.0)))
    height = -0.0011 * np.clip(gaussian_filter(edge, 1.1) * 3.0, 0, 1)
    quilt = np.clip(1 - np.abs(((y + np.abs(x) * 0.5) / 0.017) % 1 - 0.5) * 9, 0, 1) * (y > 1.385) * (torso | arms)
    quilt = np.maximum(quilt, np.clip(1 - np.abs((y / 0.017) % 1 - 0.5) * 9, 0, 1) * legs * (N[..., 2] > 0.45) * band(y, 0.42, 0.565))
    ribs = np.clip(1 - np.abs((y / 0.0085) % 1 - 0.5) * 4, 0, 1) * smooth(0.93, 0.95, N[..., 0] * side) * band(y, 1.062, 1.200) * torso
    height = height - 0.0009 * gaussian_filter(quilt, 0.8) - 0.0006 * ribs
    return second, ink, height


def suit(folder, sims, gender, simulated):
    head, m, size = cut_suit(folder, gender)
    if not simulated:
        plis.simulate(folder, gender, "pilote", sims, 30, m)
        return None
    sim = np.load(f"{sims}/{gender}_pilote.npz")
    a = m["X"][m["T"]]
    b = m["UV"][m["T"]]
    real = np.linalg.norm(np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]), axis=1).sum() / 2
    flat = np.abs((b[:, 1, 0] - b[:, 0, 0]) * (b[:, 2, 1] - b[:, 0, 1]) - (b[:, 1, 1] - b[:, 0, 1]) * (b[:, 2, 0] - b[:, 0, 0])).sum() / 2
    scale = math.sqrt(real / flat)
    L, N, slope, shade, mask = plis.bake(sim, m, SHEET, scale)
    rest, seen = plis.spread(m["T"], m["UV"], np.concatenate([m["X"], m["N"], m["arm"], m["leg"]], 1), SHEET)
    print("[pilote]", gender, len(m["T"]), "triangles, %.2f m par unité, recouvrement %.2f" % (scale, flat * SHEET ** 2 / seen.sum()), flush=True)
    second, ink, height = paint_suit(rest[..., :3], unit(rest[..., 3:6]), rest[..., 6], rest[..., 7], size, scale / SHEET)
    gy, gx = np.gradient(height * mask)
    slope = slope + np.stack([-gx, gy], 2) / (scale / SHEET)
    shade = shade * (1 - 0.35 * np.clip(-height / 0.0009, 0, 1))
    img = plis.bleed(np.stack([second, shade, ink], 2).astype(np.float32), mask)
    Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(f"{folder}/textures/pilote_{gender}.jpg", quality=94)
    slope = np.clip(plis.bleed(slope, mask) / 1.25, -0.99, 0.99)
    img = np.dstack([slope, np.sqrt(np.clip(1 - (slope ** 2).sum(2), 0.05, 1))]) * 0.5 + 0.5
    Image.fromarray((img * 255 + 0.5).clip(0, 255).astype(np.uint8)).save(f"{folder}/textures/pilote_{gender}_nor.jpg", quality=93)
    J, W = bones4(m["W"])
    out = {"outfit_pilote": {"X": L, "N": N, "UV": m["UV"], "T": m["T"], "J": J, "W": W, "M": m["M"], "role": "suit"}}
    out.update(helmet(head))
    ch.write_model(f"{folder}/tenues/{gender}_pilote.glb", head.model, out)
    print("[pilote]", gender, {k: len(v["T"]) for k, v in out.items()}, flush=True)
    return out


# --- casque -----------------------------------------------------------------
TILT, TALL, WIDE = -0.085, 0.350, 1.17              # ouverture du casque, vue du centre de la tête (radians)


def radius(d):
    """Distance du centre à la coque, dans chaque direction (mètres, pour une tête d'homme)."""
    x, y, z = np.abs(d[..., 0]), d[..., 1], d[..., 2]
    low = smooth(0.05, -0.60, y)
    b, c = np.where(y > 0, 0.150, 0.235), np.where(z > 0, 0.151 + 0.030 * low, 0.158)
    n = 2.35
    r = ((x / 0.130) ** n + (np.abs(y) / b) ** n + (np.abs(z) / c) ** n) ** (-1 / n)
    return r + 0.009 * np.exp(-((y - 0.50) / 0.13) ** 2) * smooth(-0.55, -0.85, z)


def toward(az, el):
    return np.stack([np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el)], -1)


def opening(az, el, more=0.0):
    return (np.abs(az) / (WIDE + more)) ** 3.0 + (np.abs(el - TILT) / (TALL + more * 0.55)) ** 3.0 - 1


def hem(X):
    """Hauteur au-dessus du bord bas du casque."""
    return X[..., 1] + 0.172 + 0.020 * X[..., 2] / 0.15


def globe(az, el, r):
    """Morceau de coque : grille d'azimuts et de hauteurs."""
    a, e = np.meshgrid(az, el)
    d = toward(a, e)
    X = (d * r(d)[..., None]).reshape(-1, 3)
    k, w = np.arange((len(el) - 1) * len(az)).reshape(len(el) - 1, len(az))[:, :-1].ravel(), len(az)
    T = np.concatenate([np.stack([k, k + 1, k + w + 1], 1), np.stack([k, k + w + 1, k + w], 1)])
    area = np.linalg.norm(np.cross(X[T[:, 1]] - X[T[:, 0]], X[T[:, 2]] - X[T[:, 0]]), axis=1)
    uv = np.stack([a / (2 * math.pi) + 0.5, 0.5 - e / math.pi], -1).reshape(-1, 2)
    return {"X": X, "UV": uv, "A": np.stack([a, e], -1).reshape(-1, 2), "T": T[area > 1e-10]}


def shade_normals(m):
    first, inv = plis.weld(m["X"])
    m["N"] = plis.normals(m["X"][first], inv[m["T"]])[inv]
    return m


def helmet(head):
    s = (head.top - head.chin) / 0.262
    C = np.array([0.0, head.eye[1] + 0.015 * s, head.eye[2] - 0.092 * s])
    az, el = np.linspace(-math.pi, math.pi, 57), np.linspace(-1.25, math.pi / 2, 33)
    shell = globe(az, el, radius)
    for f in (lambda m: opening(m["A"][:, 0], m["A"][:, 1]), lambda m: hem(m["X"])):
        shell = clip(shell, f(shell))
    shell = shade_normals(shell)
    # bords : la coque a une épaisseur, garnie d'un joint
    first, inv = plis.weld(shell["X"])
    t = inv[shell["T"]]
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    _, at, many = np.unique(np.sort(e, 1), axis=0, return_index=True, return_counts=True)
    e = e[at[many == 1]]
    P = shell["X"][first]
    k = np.arange(len(e))[:, None] * 4
    rim = {"X": np.stack([P[e[:, 0]], P[e[:, 1]], P[e[:, 1]] * 0.89, P[e[:, 0]] * 0.89], 1).reshape(-1, 3), "T": np.concatenate([k + [1, 0, 3], k + [1, 3, 2]])}
    rim["UV"] = np.tile(DARK, (len(rim["X"]), 1))
    shade_normals(rim)
    lining = globe(az[::2], el[::2], lambda d: radius(d) * 0.89)
    for f in (lambda m: opening(m["A"][:, 0], m["A"][:, 1]), lambda m: hem(m["X"] / 0.89)):
        lining = clip(lining, f(lining))
    lining["T"] = lining["T"][:, ::-1]
    shade_normals(lining)
    lining["UV"] = np.tile(DARK, (len(lining["X"]), 1))
    parts, base = [], 0
    for m in (shell, rim, lining):
        parts.append({"X": m["X"], "N": m["N"], "UV": m["UV"], "T": m["T"] + base})
        base += len(m["X"])
    full = {k: np.concatenate([p[k] for p in parts]) for k in ("X", "N", "UV", "T")}
    glass = globe(np.linspace(-1.40, 1.40, 31), np.linspace(TILT - 0.47, TILT + 0.47, 15), lambda d: radius(d) + 0.0045)
    glass = shade_normals(clip(glass, -opening(glass["A"][:, 0], glass["A"][:, 1], 0.13)))
    a = math.radians(-62)
    turn = np.array([[1, 0, 0], [0, math.cos(a), -math.sin(a)], [0, math.sin(a), math.cos(a)]])
    X = glass["X"] @ turn.T
    far = np.linalg.norm(X, axis=1)
    up = {"X": X / far[:, None] * np.maximum(far, radius(X / far[:, None]) + 0.008)[:, None], "UV": glass["UV"], "T": glass["T"]}
    shade_normals(up)
    out = {}
    for name, m, role in (("casque", full, "helmet"), ("casque_visiere", glass, "visor"), ("casque_visiere_haute", up, "visor")):
        k = len(m["X"])
        out[name] = {"X": m["X"] * s + C, "N": unit(m["N"]), "UV": m["UV"], "T": m["T"], "role": role,
                     "J": np.tile(np.array([head.bone["Head"], 0, 0, 0]), (k, 1)), "W": np.tile(np.array([1.0, 0, 0, 0]), (k, 1))}
    return out


def paint_helmet(path, w=2048, h=1024):
    az, el = np.meshgrid((np.arange(w) + 0.5) / w * 2 * math.pi - math.pi, math.pi / 2 - (np.arange(h) + 0.5) / h * math.pi)
    d = toward(az, el)
    X = d * radius(d)[..., None]
    e = 0.0007
    over = lambda v, a: smooth(a - e, a + e, v)
    band = lambda v, a, b: over(v, a) * over(-v, -b)
    x, y, z = np.abs(X[..., 0]), X[..., 1], X[..., 2]
    gate = opening(az, el)
    top = (el > 0.1) | (z < 0)
    second = np.maximum(band(x, -1, 0.026), band(x, 0.033, 0.038)) * top
    wave = y + 0.052 - 0.085 * smooth(0.10, -0.15, z)
    second = np.maximum(second * over(wave, 0.010), over(-wave, 0.0))
    ink = band(wave, 0.0, 0.0045)
    ink = np.maximum(ink, over(-gate, -0.17))
    ink = np.maximum(ink, over(-hem(X), -0.008))
    for k in (-1, 0, 1):                                              # prises d'air du menton et du front
        ink = np.maximum(ink, band(az, k * 0.17 - 0.065, k * 0.17 + 0.065) * band(el, -0.72, -0.665))
    ink = np.maximum(ink, over(-np.hypot((x - 0.060) / 1.0, (el - 0.72) * 0.35), -0.011) * (z > 0))
    hinge = np.hypot((np.abs(az) - 1.40) * 0.13, (el - TILT) * 0.13)
    ink = np.maximum(ink * over(hinge, 0.015), band(hinge, 0.0118, 0.0148))
    for side in (-1, 1):
        word = stamp("GOMME +", (az - side * 2.12) * 0.135, (el - 0.17) * 0.14, 0.085)
        second = np.maximum(second, word)
    ink = np.where((el < -1.25), 1.0, ink)
    shade = 1 - 0.35 * smooth(0.45, 0.17, gate) * (gate > 0)
    Image.fromarray((np.clip(np.stack([second, shade, ink], 2), 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, quality=95)


if __name__ == "__main__":
    folder, sims = [a.rstrip("/") for a in sys.argv[1:3]]
    if "--une" in sys.argv:                                            # un sexe, dans son propre processus (Blender)
        suit(folder, sims, sys.argv[sys.argv.index("--une") + 1], False)
        sys.exit()
    if not "--sans-simuler" in sys.argv:
        jobs = [subprocess.Popen([sys.executable, __file__, folder, sims, "--une", g]) for g in ("male", "female")]
        for job in jobs:
            job.wait()
    paint_helmet(f"{folder}/textures/casque.jpg")
    for g in ("male", "female"):
        suit(folder, sims, g, True)
