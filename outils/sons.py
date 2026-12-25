"""Fabrique tous les bruitages du jeu : moteurs, pneus, chocs, outils, ambiances.

Usage : python3 sons.py <dossier> [groupe …]     groupes : moteurs route chocs atelier ambiance interface pneus verre police orage feu
Tout est calculé (aucun enregistrement) : impulsions d'échappement filtrées par un tuyau, résonances de tôle,
frottements modulés… Les boucles sont périodiques, donc sans clic au raccord.
"""
import os
import struct
import sys

import numpy as np

SR = 32000
TAU = 2 * np.pi


def write(path, x, loop=False, peak=0.89, sr=SR):
    x = np.asarray(x, float)
    x = x - x.mean()
    top = np.abs(x).max()
    if peak and top > 0:
        x = x * peak / top
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    chunks = b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, sr, sr * 2, 2, 16) + b"data" + struct.pack("<I", len(data)) + data
    if loop:
        body = struct.pack("<IIIIIIIII", 0, 0, int(1e9 / sr), 60, 0, 0, 0, 1, 0) + struct.pack("<IIIIII", 0, 0, 0, len(x) - 1, 0, 0)
        chunks += b"smpl" + struct.pack("<I", len(body)) + body
    with open(path, "wb") as f:
        f.write(b"RIFF" + struct.pack("<I", 4 + len(chunks)) + b"WAVE" + chunks)


def spectrum(x, gain):
    """Filtre circulaire : gain(fréquences) appliqué au spectre (garde la périodicité)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) * gain(f), len(x))


def oneshot(x, gain):
    n = len(x)
    pad = np.concatenate([x, np.zeros(n)])
    return spectrum(pad, gain)[:n]


def low(fc, order=2):
    return lambda f: 1 / (1 + (f / fc) ** (2 * order)) ** 0.5


def high(fc, order=2):
    return lambda f: (f / fc) ** order / (1 + (f / fc) ** (2 * order)) ** 0.5


def band(lo, hi, order=2):
    a, b = high(lo, order), low(hi, order)
    return lambda f: a(f) * b(f)


def peak_at(fc, q, gain):
    return lambda f: 1 + (gain - 1) / (1 + (q * (f / fc - fc / np.maximum(f, 1e-3))) ** 2)


def noise(n, rng):
    return rng.standard_normal(n)


def rms(x):
    return np.sqrt(np.mean(x ** 2)) + 1e-12


# ---------------------------------------------------------------------------
# Moteurs
# ---------------------------------------------------------------------------

ENGINES = {
    # ordre d'allumage régulier ; « corps » : graves ; « meca » : bruits de soupapes ; « claque » : diesel
    "petit4": dict(cyl=4, corps=1.0, tube=2.7, silencieux=430, meca=0.50, claque=0.0, admission=0.55, ecart=0.10, rpms=(850, 1500, 2400, 3500, 4800, 6300)),
    "gros4": dict(cyl=4, corps=1.25, tube=3.2, silencieux=390, meca=0.42, claque=0.0, admission=0.60, ecart=0.08, rpms=(850, 1500, 2400, 3500, 4800, 6400)),
    "turbo4": dict(cyl=4, corps=1.30, tube=3.0, silencieux=360, meca=0.45, claque=0.0, admission=0.35, ecart=0.07, rpms=(900, 1600, 2600, 3800, 5200, 7000)),
    "six": dict(cyl=6, corps=1.15, tube=3.1, silencieux=470, meca=0.32, claque=0.0, admission=0.60, ecart=0.05, rpms=(800, 1500, 2400, 3600, 5000, 6600)),
    "diesel": dict(cyl=4, corps=1.10, tube=2.8, silencieux=420, meca=0.60, claque=1.0, admission=0.30, ecart=0.12, rpms=(850, 1400, 2100, 3000, 3900, 4800)),
}
EXHAUSTS = {"std": dict(fc=1.0, fuite=0.05, reson=0.45), "sport": dict(fc=2.1, fuite=0.16, reson=0.62), "perce": dict(fc=4.2, fuite=0.55, reson=0.30)}


def pulses(t, cycles, offsets, amount, shape, rng, jitter, spread):
    """Somme d'impulsions périodiques, une par combustion."""
    out = np.zeros(len(t))
    for k, o in enumerate(offsets):
        own = 1 + spread * [0.9, -0.6, 0.35, -1.0, 0.5, -0.2][k % 6]
        for c in range(cycles):
            at = c + o + rng.normal(0, jitter)
            d = (t - at) % cycles
            m = d < 0.75
            out[m] += amount * own * (1 + rng.normal(0, 0.05)) * shape(d[m] * 720.0)
    return out


def engine_loop(name, rpm, loaded, exhaust, seed=1):
    e, x = ENGINES[name], EXHAUSTS[exhaust]
    rng = np.random.default_rng(seed + int(rpm) + (7 if loaded else 0))
    period = 120.0 / rpm
    cycles = max(10, int(round(1.35 / period)))
    n = int(round(cycles * period * SR))
    t = np.arange(n) / n * cycles
    offsets = [k / e["cyl"] for k in range(e["cyl"])]
    force = 1.0 if loaded else 0.30
    sharp = 5.0 if loaded else 12.0

    # bouffée d'échappement : ouverture brutale de la soupape, puis chasse du piston
    def puff(a):
        return (1 - np.exp(-a / sharp)) * np.exp(-a / 46.0) + 0.30 * np.where(a < 180, np.sin(np.pi * np.clip(a, 0, 180) / 180) ** 2, 0)

    raw = pulses(t, cycles, offsets, force, puff, rng, 0.0025 if loaded else 0.005, e["ecart"] * (1 if loaded else 2.2))
    flow = noise(n, rng) * np.clip(raw, 0, None) ** 1.2 * (0.55 if loaded else 0.30)
    source = raw - raw.mean() + flow * 0.55

    def pipes(f):
        h = np.ones(len(f), complex)
        for length, c, r in ((0.42, 520, 0.35), (1.25, 470, x["reson"] * 0.7), (e["tube"], 420, x["reson"])):
            loss = r * np.exp(-f / 1900)
            h = h / (1 + loss * np.exp(-1j * TAU * f * 2 * length / c))
        return h

    fc = e["silencieux"] * x["fc"] * (0.85 + 0.35 * rpm / 6000)
    muffler = lambda f: low(fc, 1)(f) * low(fc * 3.6, 1)(f) + x["fuite"] * low(5200, 1)(f)
    # la sortie d'échappement rayonne mieux les médiums que les graves : c'est ce qui donne le timbre
    air = lambda f: f / (f + (300 if exhaust == "std" else 520)) * (1 + 0.5 * e["corps"] * np.exp(-((f - 140) / 70) ** 2))
    out = spectrum(source, lambda f: pipes(f) * muffler(f) * high(45, 1)(f) * air(f) * peak_at(480, 1.6, 1.7)(f) * peak_at(1150, 2.2, 1.6)(f))
    out = out / rms(out)

    # admission : souffle grave et rauque pied au plancher
    if loaded:
        suck = pulses(t, cycles, [o + 0.52 for o in offsets], 1.0, lambda a: np.where(a < 200, np.sin(np.pi * np.clip(a, 0, 200) / 200), 0), rng, 0.002, 0.1)
        suck = spectrum((suck - suck.mean()) * (1 + 0.5 * noise(n, rng)), lambda f: band(90, 900, 1)(f) * peak_at(230, 2.2, 3.0)(f) * peak_at(560, 3.0, 2.0)(f))
        out = out + suck / rms(suck) * e["admission"] * (0.35 + 0.4 * rpm / 6000)

    # mécanique : soupapes, courroie, engrenages
    env = np.zeros(n)
    for v in range(e["cyl"] * 2):
        d = ((t + 0.03 + v / (e["cyl"] * 2) + 0.004 * np.sin(v * 5.1)) % 1.0) * period
        env += np.exp(-d / 0.0016) * (0.7 + 0.3 * np.sin(v * 2.3))
    tick = spectrum(noise(n, rng) * env, lambda f: band(1700, 6500, 1)(f) * peak_at(3100, 4, 2.5)(f))
    out += tick / rms(tick) * e["meca"] * 0.23 * (0.75 if loaded else 1.1)
    rev = rpm / 60.0
    order = round(n / SR * rev * 23) / (n / SR)
    out += 0.012 * np.sin(TAU * order * np.arange(n) / SR) * (1 + 0.4 * np.sin(TAU * t * 2 / 1.0))
    if e["claque"] > 0:
        env = np.zeros(n)
        for k, o in enumerate(offsets):
            d = ((t - o) % 1.0) * period
            env += np.exp(-d / 0.0028) * (0.8 + 0.2 * np.sin(k * 2.1))
        knock = spectrum(noise(n, rng) * env, lambda f: band(900, 4200, 1)(f) * peak_at(1650, 5, 3)(f) * peak_at(2700, 6, 2)(f))
        out += knock / rms(knock) * e["claque"] * (0.75 if rpm < 1600 else 0.5) * (1.0 if loaded else 0.7)
    if exhaust == "sport" and not loaded and rpm > 2200:
        # pétarades au lever de pied
        pops = np.zeros(n)
        for _ in range(int(3 + rpm / 1500)):
            i = rng.integers(0, n)
            m = np.arange(int(0.035 * SR))
            pops[(i + m) % n] += rng.uniform(0.5, 1.0) * np.exp(-m / (0.006 * SR)) * rng.standard_normal(len(m))
        pops = spectrum(pops, band(120, 2600, 1))
        out += pops / (np.abs(pops).max() + 1e-9) * 2.4
    out = out / rms(out)
    out = np.tanh(out * (0.62 if loaded else 0.42)) / 0.75
    return out / rms(out) * 0.20


def make_engines(out):
    for name, e in ENGINES.items():
        for exhaust in EXHAUSTS:
            for i, rpm in enumerate(e["rpms"]):
                for loaded in (True, False):
                    if not loaded and i in (0,):
                        continue
                    y = engine_loop(name, rpm, loaded, exhaust)
                    write(f"{out}/moteur_{name}_{exhaust}_{i}{'c' if loaded else 'd'}.wav", y, True, peak=None)
    rng = np.random.default_rng(3)
    # sifflement du turbo
    n = SR
    t = np.arange(n) / SR
    y = sum(a * np.sin(TAU * f * t + 0.9 * np.sin(TAU * r * t)) for f, a, r in ((3400, 1, 7), (3411, 0.5, 5), (6805, 0.25, 9)))
    y += spectrum(noise(n, rng), band(2600, 6000, 2)) * 1.4
    write(f"{out}/turbo.wav", y, True, 0.5)
    # soupape de décharge
    m = int(0.55 * SR)
    t = np.arange(m) / SR
    y = oneshot(noise(m, rng), band(900, 7000, 1)) * np.exp(-t / 0.10) * (1 - np.exp(-t / 0.006)) * (1 + 0.45 * np.sin(TAU * (38 - 30 * t) * t))
    write(f"{out}/decharge.wav", y, peak=0.6)
    # démarreur : moteur électrique qui peine à chaque compression
    for label, secs, tired in (("demarreur", 0.95, 0.0), ("demarreur_faible", 1.7, 1.0)):
        m = int(secs * SR)
        t = np.arange(m) / SR
        rate = 9.0 * (1 - 0.45 * tired * t / secs)
        phase = np.cumsum(rate * (1 - 0.30 * np.sin(TAU * np.cumsum(rate) / SR))) / SR
        load = 0.55 + 0.45 * np.sin(TAU * phase)
        gear = np.cumsum((430 - 150 * tired * t / secs) * (1 - 0.20 * load)) / SR
        y = sum(np.sin(TAU * gear * h + h) / h for h in (1, 2, 3, 5)) * (0.5 + 0.5 * load)
        y += oneshot(noise(m, rng), band(300, 3000, 1)) * (0.25 + 0.6 * load)
        y = oneshot(y, lambda f: band(140, 3600, 1)(f) * peak_at(620, 2, 2)(f)) * np.minimum(1, t / 0.02) * np.minimum(1, (secs - t) / 0.05)
        write(f"{out}/{label}.wav", y, peak=0.7)


# ---------------------------------------------------------------------------
# Route : pneus, roulement, vent, pluie
# ---------------------------------------------------------------------------

def wander(n, rate, rng):
    """Bruit lent et périodique entre -1 et 1."""
    f = np.fft.rfftfreq(n, 1 / SR)
    s = np.fft.rfft(rng.standard_normal(n)) * (1 / (1 + (f / rate) ** 4))
    s[0] = 0
    y = np.fft.irfft(s, n)
    return y / np.abs(y).max()


def make_road(out):
    rng = np.random.default_rng(11)
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    # crissement : la gomme accroche et lâche plusieurs centaines de fois par seconde
    y = np.zeros(n)
    for f0, a in ((760, 1.0), (905, 0.7), (1130, 0.45)):
        f = round(f0 * n / SR) / (n / SR)
        drift = wander(n, 9, rng) * 26 + wander(n, 45, rng) * 14
        ph = TAU * (f * t + np.cumsum(drift - drift.mean()) / SR)
        y += a * (np.sin(ph) + 0.45 * np.sin(2 * ph + 0.6) + 0.22 * np.sin(3 * ph)) * (0.65 + 0.35 * wander(n, 16, rng))
    rough = spectrum(noise(n, rng), lambda f: band(420, 3800, 1)(f) * peak_at(900, 2, 2.4)(f))
    y = np.tanh(y * 0.8) + rough / rms(rough) * 0.42
    write(f"{out}/crissement.wav", spectrum(y, band(330, 5200, 1)), True, 0.8)
    # roulement sur bitume
    y = spectrum(noise(n, rng), lambda f: high(60, 1)(f) * low(700, 2)(f) * peak_at(190, 1.4, 2.2)(f) * peak_at(780, 2.0, 1.6)(f)) * (1 + 0.18 * wander(n, 5, rng))
    write(f"{out}/roulement.wav", y, True, 0.7)
    # herbe et terre : frottement et petits cailloux
    y = spectrum(noise(n, rng), band(120, 1500, 1)) * (1 + 0.35 * wander(n, 11, rng))
    y /= rms(y)
    stones = np.zeros(n)
    for _ in range(260):
        i, m = rng.integers(0, n), np.arange(int(0.012 * SR))
        stones[(i + m) % n] += rng.uniform(0.2, 1) ** 2 * np.exp(-m / (rng.uniform(0.6, 2.2) * 1e-3 * SR)) * np.sin(TAU * rng.uniform(900, 3800) * m / SR)
    write(f"{out}/gravier.wav", y * 0.5 + stones * 2.2, True, 0.8)
    # vent autour de la caisse
    n = int(3.6 * SR)
    y = spectrum(noise(n, rng), lambda f: high(120, 1)(f) * low(950, 2)(f) * peak_at(480, 1.2, 1.8)(f)) * (1 + 0.30 * wander(n, 1.6, rng))
    write(f"{out}/vent.wav", y, True, 0.6)
    # pluie dehors, puis sur la tôle
    y = spectrum(noise(n, rng), lambda f: high(900, 1)(f) * low(9000, 1)(f)) * (1 + 0.10 * wander(n, 2, rng))
    y /= rms(y)
    drops = np.zeros(n)
    for _ in range(900):
        i, m = rng.integers(0, n), np.arange(int(0.010 * SR))
        drops[(i + m) % n] += rng.uniform(0.1, 1) ** 2 * np.exp(-m / (1.1e-3 * SR)) * np.sin(TAU * rng.uniform(1800, 6500) * m / SR)
    write(f"{out}/pluie.wav", y * 0.35 + drops * 1.6, True, 0.55)
    y = spectrum(noise(n, rng), band(200, 1600, 1))
    y = y / rms(y) * 0.25
    for _ in range(420):
        i, m = rng.integers(0, n), np.arange(int(0.05 * SR))
        f0 = rng.uniform(280, 1150)
        hit = np.exp(-m / (rng.uniform(4, 11) * 1e-3 * SR)) * np.sin(TAU * f0 * m / SR) + 0.6 * np.exp(-m / (1e-3 * SR)) * rng.standard_normal(len(m))
        y[(i + m) % n] += rng.uniform(0.15, 1) ** 2 * hit * 1.6
    write(f"{out}/pluie_toit.wav", spectrum(y, low(3800, 1)), True, 0.6)


# ---------------------------------------------------------------------------
# Chocs, portes, outils
# ---------------------------------------------------------------------------

def modes(n, freqs, decays, amps, rng):
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f, d, a in zip(freqs, decays, amps):
        y += a * np.exp(-t / d) * np.sin(TAU * f * t + rng.uniform(0, TAU))
    return y


def crunch(secs, size, glass, rng):
    """Tôle froissée : grappe de petits claquements résonnants, coup sourd, puis verre brisé."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    thud = modes(n, (58, 83, 121, 170), (0.10, 0.08, 0.06, 0.05), (1.0, 0.9, 0.6, 0.4), rng) * size
    thud += oneshot(noise(n, rng), low(260, 1)) * np.exp(-t / 0.05) * 4 * size
    y = thud * 1.1
    count = int(10 + 60 * size)
    for _ in range(count):
        at = int(min(rng.exponential(0.075 + 0.09 * size), secs * 0.7) * SR)
        m = min(n - at, int(0.16 * SR))
        base = rng.uniform(240, 1500)
        f = base * np.array([1, 1.41, 1.93, 2.72, 3.6]) * rng.uniform(0.96, 1.05, 5)
        burst = modes(m, f, rng.uniform(0.006, 0.035, 5), rng.uniform(0.2, 1, 5) / np.arange(1, 6) ** 0.5, rng)
        burst += rng.standard_normal(m) * np.exp(-np.arange(m) / (0.004 * SR)) * 0.7
        y[at:at + m] += burst * rng.uniform(0.15, 0.7) * np.exp(-at / SR / (0.16 + 0.2 * size))
    scrape = oneshot(noise(n, rng), lambda f: band(500, 4200, 1)(f) * peak_at(1700, 3, 2)(f)) * np.exp(-t / (0.10 + 0.2 * size)) * (1 - np.exp(-t / 0.02))
    y += scrape * 1.6 * size
    if glass > 0:
        for _ in range(int(70 * glass)):
            at = int((0.03 + rng.exponential(0.20)) * SR)
            if at >= n - 200:
                continue
            m = min(n - at, int(0.13 * SR))
            f = rng.uniform(2600, 9500) * np.array([1, 1.62, 2.3])
            y[at:at + m] += modes(m, np.minimum(f, SR * 0.46), rng.uniform(0.005, 0.045, 3), (0.5, 0.3, 0.2), rng) * rng.uniform(0.2, 0.9) * glass
    fade = np.minimum(1, (secs - t) / 0.08)
    return np.tanh(y * 0.75) * fade


def shatter(secs, dice, rng):
    """Vitre trempée : claquement sec, puis des centaines de petits dés qui tintent en tombant."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    y = oneshot(noise(n, rng), high(1400, 1)) * np.exp(-t / 0.011) * 2.6
    y += oneshot(noise(n, rng), band(2400, 9000, 1)) * np.exp(-t / 0.075) * (1 - np.exp(-t / 0.003)) * 1.7
    y += modes(n, (420, 910, 1630), (0.018, 0.014, 0.010), (0.7, 0.6, 0.4), rng)
    for k in range(dice):
        # une première gerbe, puis la chute au sol une demi-seconde plus tard
        at = rng.exponential(0.085) if k < dice * 0.45 else 0.30 + abs(rng.normal(0.10, 0.15)) + rng.exponential(0.09)
        at = int(at * SR)
        if at >= n - 300:
            continue
        m = min(n - at, int(0.10 * SR))
        f = rng.uniform(3000, 9800) * np.array([1, 1.47, 2.09])
        hit = modes(m, np.minimum(f, SR * 0.47), rng.uniform(0.003, 0.022, 3), (0.6, 0.35, 0.2), rng)
        hit[: int(0.0006 * SR)] += rng.standard_normal(int(0.0006 * SR)) * 0.5
        y[at:at + m] += hit * rng.uniform(0.08, 0.55) ** 1.4 * 1.5
    return np.tanh(y * 0.8) * np.minimum(1, (secs - t) / 0.10)


def clunk(freqs, decays, amps, secs, rng, body=0.5, click=0.4, tail=0.0):
    n = int(secs * SR)
    t = np.arange(n) / SR
    y = modes(n, freqs, decays, amps, rng)
    y += oneshot(noise(n, rng), low(700, 1)) * np.exp(-t / 0.018) * body * 3
    y += oneshot(noise(n, rng), high(1800, 1)) * np.exp(-t / 0.004) * click
    if tail:
        y += oneshot(noise(n, rng), band(300, 2400, 1)) * np.exp(-t / tail) * 0.25
    return y * np.minimum(1, (secs - t) / 0.02)


def make_crashes(out):
    rng = np.random.default_rng(23)
    for i in range(3):
        write(f"{out}/choc_leger_{i}.wav", crunch(0.7, 0.22 + 0.05 * i, 0.0, rng), peak=0.75)
        write(f"{out}/choc_moyen_{i}.wav", crunch(1.1, 0.55 + 0.06 * i, 0.25, rng), peak=0.85)
        write(f"{out}/choc_fort_{i}.wav", crunch(1.7, 1.0, 1.0, rng), peak=0.92)
    # frottement de tôle contre un mur
    n = int(1.6 * SR)
    y = spectrum(noise(n, rng), lambda f: band(350, 5200, 1)(f) * peak_at(1450, 5, 3)(f) * peak_at(2650, 7, 2.6)(f)) * (1 + 0.6 * wander(n, 22, rng))
    write(f"{out}/frottement.wav", y, True, 0.7)
    write(f"{out}/morceau.wav", clunk((410, 655, 1040, 1730, 2480), (0.07, 0.06, 0.04, 0.03, 0.02), (1, .8, .6, .4, .3), 0.5, rng, 0.4, 0.5, 0.05), peak=0.6)


def make_glass(out):
    rng = np.random.default_rng(61)
    for i in range(3):
        write(f"{out}/verre_{i}.wav", shatter(1.35, 230 + 40 * i, rng), peak=0.85)
    # arrachage de l'herbe et de la mousse
    n = int(1.5 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k in range(5):
        a = np.clip((t - 0.26 * k - 0.03) / 0.05, 0, 1) * np.exp(-np.maximum(0, t - 0.26 * k - 0.08) / 0.055)
        y += oneshot(noise(n, rng), band(900 + 150 * k, 5200, 1)) * a * (1 + 0.8 * wander(n, 90, rng)) * rng.uniform(0.7, 1.1)
    write(f"{out}/arracher.wav", y * np.minimum(1, (1.5 - t) / 0.1), peak=0.6)


def make_workshop(out):
    rng = np.random.default_rng(31)
    write(f"{out}/porte_ouvre.wav", np.concatenate([clunk((190, 420, 860), (0.03, 0.02, 0.012), (0.6, .5, .4), 0.11, rng, 0.3, 0.7),
                                                    clunk((120, 260, 520), (0.05, 0.03, 0.02), (0.5, .3, .2), 0.35, rng, 0.25, 0.1, 0.06)]), peak=0.55)
    write(f"{out}/porte_ferme.wav", clunk((74, 128, 212, 395, 720), (0.075, 0.055, 0.04, 0.03, 0.015), (1.2, 1, .7, .35, .2), 0.5, rng, 0.9, 0.35, 0.05), peak=0.8)
    write(f"{out}/capot_ouvre.wav", np.concatenate([clunk((330, 690, 1240), (0.03, 0.02, 0.015), (0.7, .5, .3), 0.16, rng, 0.3, 0.8),
                                                    clunk((95, 178, 340), (0.10, 0.07, 0.05), (0.5, .4, .3), 0.5, rng, 0.3, 0.1, 0.12)]), peak=0.55)
    write(f"{out}/capot_ferme.wav", clunk((88, 164, 305, 540, 980, 1610), (0.16, 0.12, 0.09, 0.06, 0.04, 0.03), (1, 1, .8, .5, .3, .2), 0.8, rng, 0.9, 0.6, 0.10), peak=0.85)

    def clicks(rate, secs, freqs, level, fall=0.0):
        n = int(secs * SR)
        y = np.zeros(n)
        at = 0.02
        k = 0
        while at < secs - 0.05:
            m = min(n - int(at * SR), int(0.05 * SR))
            y[int(at * SR):int(at * SR) + m] += modes(m, np.array(freqs) * rng.uniform(0.98, 1.02), (0.006, 0.005, 0.004, 0.003), (1, .8, .6, .5), rng) * level * rng.uniform(0.8, 1)
            y[int(at * SR):int(at * SR) + m] += rng.standard_normal(m) * np.exp(-np.arange(m) / (0.0012 * SR)) * 0.6
            at += 1 / rate * rng.uniform(0.94, 1.06) * (1 + fall * k / 20)
            k += 1
        return y
    # clé à cliquet : deux mouvements de poignet
    a = clicks(27, 0.36, (1850, 2900, 4300, 6100), 1.0)
    write(f"{out}/cliquet.wav", np.concatenate([a, np.zeros(int(0.10 * SR)), clicks(29, 0.32, (1850, 2900, 4300, 6100), 1.0)]), peak=0.5)
    write(f"{out}/tournevis.wav", clicks(16, 0.55, (900, 1500, 2300, 3500), 0.5) + oneshot(noise(int(0.55 * SR), rng), band(700, 3500, 1)) * 0.12, peak=0.35)
    write(f"{out}/vis_tombe.wav", np.concatenate([clunk((3200, 5100, 7600), (0.05, 0.035, 0.02), (1, .7, .5), 0.13, rng, 0.0, 0.4), clunk((3350, 5300, 7900), (0.04, 0.03, 0.02), (.5, .4, .3), 0.09, rng, 0.0, 0.2),
                                                  clunk((3400, 5350, 8000), (0.05, 0.03, 0.02), (.3, .25, .2), 0.25, rng, 0.0, 0.1)]), peak=0.35)
    # marteau de carrossier
    write(f"{out}/marteau.wav", np.concatenate([clunk((420, 910, 1530, 2650, 4100), (0.09, 0.07, 0.05, 0.03, 0.02), (1, .9, .7, .5, .3), 0.30, rng, 0.5, 0.8) * g for g in (1, .8, .95)]), peak=0.75)
    # clé à chocs pneumatique
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    env = np.zeros(n)
    for at in np.arange(0.12, 0.72, 1 / 24):
        d = t - at
        env += np.where(d > 0, np.exp(-d / 0.008), 0)
    y = oneshot(noise(n, rng), band(700, 5200, 1)) * (env * 1.4 + 0.25) + modes(n, (95,), (9,), (0.0,), rng)
    y += np.sin(TAU * np.cumsum(180 + 90 * np.minimum(1, t / 0.15)) / SR) * 0.35 * (t < 0.78)
    write(f"{out}/cle_choc.wav", y * np.minimum(1, t / 0.02) * np.minimum(1, (0.9 - t) / 0.12), peak=0.7)
    # pistolet à peinture, bombe
    n = int(1.5 * SR)
    t = np.arange(n) / SR
    y = oneshot(noise(n, rng), lambda f: band(1500, 9500, 1)(f) * peak_at(4200, 2, 1.6)(f)) * np.minimum(1, t / 0.03) * np.minimum(1, (1.5 - t) / 0.08) * (1 + 0.12 * wander(n, 8, rng))
    write(f"{out}/peinture.wav", y, peak=0.4)
    # soudure à l'arc
    y = oneshot(noise(n, rng) * (np.abs(np.sin(TAU * 50 * t)) ** 2 * 0.8 + 0.2), band(500, 8500, 1)) * (0.6 + 0.4 * (wander(n, 60, rng) > -0.1)) * np.minimum(1, t / 0.02) * np.minimum(1, (1.5 - t) / 0.05)
    write(f"{out}/soudure.wav", y, peak=0.5)
    # pompe à essence
    n = int(2.0 * SR)
    t = np.arange(n) / SR
    y = 0.6 * np.sin(TAU * 100 * t) + 0.4 * np.sin(TAU * 150 * t + 1) + spectrum(noise(n, rng), lambda f: band(250, 2400, 1)(f) * peak_at(700, 2, 2)(f)) * 1.3 * (1 + 0.3 * wander(n, 12, rng))
    write(f"{out}/pompe.wav", y, True, 0.5)


# ---------------------------------------------------------------------------
# Ambiances et interface
# ---------------------------------------------------------------------------

def bird(kind, rng):
    if kind == 0:      # mésange : deux notes répétées
        notes = [(4200, 4100, 0.11), (3300, 3250, 0.12)] * int(rng.integers(2, 5))
        gap = 0.045
    elif kind == 1:    # moineau : piaillements
        notes = [(rng.uniform(3000, 4200), rng.uniform(3800, 5600), rng.uniform(0.04, 0.08)) for _ in range(int(rng.integers(3, 8)))]
        gap = 0.10
    elif kind == 2:    # merle : phrase sifflée
        notes = [(rng.uniform(1700, 2900), rng.uniform(1700, 3100), rng.uniform(0.09, 0.26)) for _ in range(int(rng.integers(4, 7)))]
        gap = 0.03
    else:              # tourterelle
        notes = [(560, 530, 0.20), (690, 610, 0.45), (560, 520, 0.24)]
        gap = 0.10
    parts = []
    for a, b, d in notes:
        m = int(d * SR)
        t = np.linspace(0, 1, m)
        f = a + (b - a) * t + (70 * np.sin(TAU * t * 3) if kind == 2 else 0)
        ph = TAU * np.cumsum(f) / SR
        env = np.sin(np.pi * t) ** 0.7
        parts += [np.sin(ph) * env + 0.15 * np.sin(2 * ph) * env, np.zeros(int(gap * SR * rng.uniform(0.8, 1.3)))]
    return np.concatenate(parts)


def make_ambience(out):
    rng = np.random.default_rng(47)
    n = int(24 * SR)
    y = spectrum(noise(n, rng), lambda f: band(90, 800, 1)(f)) * (1 + 0.45 * wander(n, 0.35, rng))
    y = y / rms(y) * 0.030
    leaves = spectrum(noise(n, rng), band(1800, 7000, 1)) * np.clip(wander(n, 0.5, rng), 0, 1)
    y += leaves / rms(leaves) * 0.010
    for _ in range(26):
        b = bird(int(rng.choice([0, 1, 1, 2, 2, 3])), rng)
        i = int(rng.integers(0, n))
        far = rng.uniform(0.02, 0.16)
        idx = (i + np.arange(len(b))) % n
        y[idx] += b * far
        for d, g in ((0.09, 0.25), (0.17, 0.15)):
            y[(idx + int(d * SR)) % n] += b * far * g
    write(f"{out}/ambiance_jour.wav", y, True, 0.6)
    y = spectrum(noise(n, rng), lambda f: band(80, 600, 1)(f)) * (1 + 0.4 * wander(n, 0.3, rng))
    y = y / rms(y) * 0.030
    t = np.arange(n) / SR
    for f0, rate, level, on in ((4350, 28, 0.030, 0.6), (4780, 31, 0.018, 0.5), (3900, 24, 0.014, 0.7)):
        f = round(f0 * n / SR) / (n / SR)
        r = round(rate * n / SR) / (n / SR)
        chirp = np.clip(np.sin(TAU * r * t), 0, 1) ** 1.5 * (wander(n, 1.1, rng) > -on * 0.4)
        chirp = spectrum(chirp, low(150, 1))
        y += level * np.sin(TAU * f * t) * chirp
    for _ in range(3):
        i = int(rng.integers(0, n))
        m = int(0.5 * SR)
        q = np.linspace(0, 1, m)
        owl = np.sin(TAU * np.cumsum(395 - 25 * q) / SR) * np.sin(np.pi * q) ** 0.6
        for d in (0, 0.9, 1.25):
            y[(i + int(d * SR) + np.arange(m)) % n] += owl * 0.045
    write(f"{out}/ambiance_nuit.wav", y, True, 0.5)
    # pas
    for ground, lo, hi, dec, grit in (("bitume", 250, 2600, 0.020, 0.25), ("herbe", 300, 3800, 0.045, 0.6), ("beton", 180, 3200, 0.016, 0.15)):
        for i in range(4):
            n1 = int(0.26 * SR)
            t = np.arange(n1) / SR
            heel = oneshot(noise(n1, rng), band(lo * 0.5, hi * 0.6, 1)) * np.exp(-t / dec) + modes(n1, (rng.uniform(85, 120),), (0.03,), (1.0,), rng) * (0.5 if ground != "herbe" else 0.2)
            toe = np.roll(oneshot(noise(n1, rng), band(lo, hi, 1)) * np.exp(-t / (dec * 1.3)), int(rng.uniform(0.07, 0.10) * SR)) * 0.6
            toe[:int(0.06 * SR)] = 0
            rub = oneshot(noise(n1, rng), band(1500, 6500, 1)) * np.exp(-((t - 0.06) / 0.05) ** 2) * grit * 0.5
            write(f"{out}/pas_{ground}_{i}.wav", (heel + toe + rub) * np.minimum(1, (0.26 - t) / 0.03), peak=0.45)


def make_interface(out):
    rng = np.random.default_rng(53)

    def tone(freqs, secs, decay, shape=1.0):
        n = int(secs * SR)
        t = np.arange(n) / SR
        return sum(np.sin(TAU * f * t) * a for f, a in freqs) * np.exp(-t / decay) * np.minimum(1, t / 0.003) * np.minimum(1, (secs - t) / 0.01) * shape
    write(f"{out}/ui_clic.wav", clunk((1500, 2700), (0.010, 0.006), (1, .5), 0.06, rng, 0.05, 0.25), peak=0.30)
    write(f"{out}/ui_survol.wav", clunk((2300, 3900), (0.005, 0.004), (1, .4), 0.03, rng, 0.0, 0.1), peak=0.12)
    write(f"{out}/ui_refus.wav", np.concatenate([tone([(233, 1), (466, .3)], 0.12, 0.07), tone([(196, 1), (392, .3)], 0.2, 0.09)]), peak=0.35)
    write(f"{out}/ui_succes.wav", np.concatenate([tone([(587, 1), (1174, .25)], 0.10, 0.10), tone([(740, 1), (1480, .25)], 0.10, 0.10), tone([(880, 1), (1760, .25), (440, .3)], 0.6, 0.20)]), peak=0.4)
    write(f"{out}/ui_argent.wav", np.concatenate([clunk((2900, 4700, 6900), (0.05, 0.04, 0.03), (1, .7, .5), 0.07, rng, 0.0, 0.5), clunk((3500, 5600, 8200), (0.09, 0.06, 0.04), (1, .7, .5), 0.35, rng, 0.0, 0.4)]), peak=0.35)
    write(f"{out}/bip.wav", tone([(660, 1), (1320, .2)], 0.22, 0.4), peak=0.45)
    write(f"{out}/bip_depart.wav", tone([(1056, 1), (2112, .2)], 0.6, 0.5), peak=0.5)
    # klaxon : deux trompes à membrane, riches en harmoniques
    n = int(1.0 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for f in (415, 520):
        ph = TAU * f * t
        y += np.tanh(2.6 * np.sin(ph) + 0.8 * np.sin(2 * ph + 0.5)) + 0.25 * np.sin(5 * ph) + 0.15 * np.sin(7 * ph)
    write(f"{out}/klaxon.wav", spectrum(y, lambda f: band(300, 5200, 1)(f) * peak_at(1900, 1.5, 1.8)(f)), True, 0.6)
    write(f"{out}/clignotant_tic.wav", clunk((1250, 2350, 3900), (0.008, 0.006, 0.004), (1, .7, .5), 0.07, rng, 0.1, 0.35), peak=0.3)
    write(f"{out}/clignotant_tac.wav", clunk((980, 1900, 3100), (0.008, 0.006, 0.004), (1, .7, .5), 0.07, rng, 0.1, 0.30), peak=0.25)
    # grésillement entre deux stations
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    y = oneshot(noise(n, rng), band(700, 5200, 1)) + 0.5 * np.sin(TAU * np.cumsum(900 + 1800 * np.sin(TAU * 1.4 * t)) / SR)
    write(f"{out}/radio_change.wav", y * np.minimum(1, t / 0.02) * np.minimum(1, (0.45 - t) / 0.10), peak=0.25)


def make_police(out):
    """Déclic et décharge du flash, sifflet à roulette."""
    rng = np.random.default_rng(77)
    n = int(0.9 * SR)
    t = np.arange(n) / SR
    click = clunk((900, 2100, 4300), (0.012, 0.008, 0.005), (1, .7, .5), 0.9, rng, 0.2, 0.6)[:n]
    whine = np.sin(TAU * np.cumsum(5200 + 3800 * (1 - np.exp(-t / 0.28))) / SR) * np.minimum(1, t / 0.05) * np.exp(-t / 0.35) * 0.10
    y = np.zeros(n)
    y[:len(click)] += click / max(1e-9, np.abs(click).max())
    write(f"{out}/flash.wav", y + whine, peak=0.5)
    n = int(0.75 * SR)
    t = np.arange(n) / SR
    roll = 0.62 + 0.38 * np.sign(np.sin(TAU * 33 * t)) * (0.6 + 0.4 * np.sin(TAU * 7 * t))
    f = 2750 + 130 * np.sin(TAU * 33 * t)
    ph = TAU * np.cumsum(f) / SR
    air = oneshot(rng.standard_normal(n), band(1900, 5200))
    y = (np.sin(ph) + 0.35 * np.sin(1.42 * ph) + 0.10 * air / max(1e-9, np.abs(air).max())) * roll
    y *= np.minimum(1, t / 0.02) * np.minimum(1, (0.75 - t) / 0.06)
    write(f"{out}/sifflet.wav", y, peak=0.55)


def make_thunder(out):
    """Tonnerre : craquement, puis roulement qui s'éloigne."""
    rng = np.random.default_rng(77)
    n = int(7.0 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k in range(26):
        at = rng.exponential(1.3) if k else 0.0
        d = rng.uniform(0.25, 0.9)
        env = np.where(t > at, np.exp(-(t - at) / d) * (1 - np.exp(-(t - at) / 0.03)), 0)
        y += oneshot(noise(n, rng), band(18, rng.uniform(70, 230), 1)) * env * rng.uniform(0.4, 1.0) * np.exp(-at / 2.4) * 5
    y += oneshot(noise(n, rng), band(300, 3000, 1)) * np.exp(-t / 0.10) * (1 - np.exp(-t / 0.004)) * 1.1
    write(f"{out}/tonnerre.wav", np.tanh(y * 0.8) * np.minimum(1, (7.0 - t) / 1.5), peak=0.85)


def make_tires(out):
    """Pneu qui éclate, puis pneu à plat qui claque à chaque tour de roue."""
    rng = np.random.default_rng(91)
    n = int(1.7 * SR)
    t = np.arange(n) / SR
    y = oneshot(noise(n, rng), low(900, 1)) * np.exp(-t / 0.020) * 9
    y += modes(n, (74, 118, 196), (0.075, 0.050, 0.030), (1.6, 1.1, 0.6), rng) * 2.2
    y += oneshot(noise(n, rng), high(1500, 1)) * np.exp(-t / 0.007) * 2.6
    # l'air qui s'échappe : souffle de plus en plus sourd
    for lo, hi, d, a in ((2600, 9000, 0.16, 1.1), (1100, 5200, 0.42, 0.75), (420, 2200, 0.60, 0.40)):
        y += oneshot(noise(n, rng), band(lo, hi, 1)) * np.exp(-t / d) * (1 - np.exp(-t / 0.012)) * a
    write(f"{out}/pneu_eclate.wav", np.tanh(y * 0.7) * np.minimum(1, (1.7 - t) / 0.25), peak=0.9)
    turns = 4                                # quatre tours de roue par boucle, tous un peu différents
    n = int(1.2 * SR)
    y = np.zeros(n)
    for k in range(turns):
        for shift, force in ((0.0, 1.0), (0.13, 0.55), (0.52, 0.30)):
            at = int((k + shift + rng.uniform(-0.012, 0.012)) / turns * n)
            m = np.arange(int(0.16 * SR))
            s = m / SR
            hit = np.sin(TAU * 68 * s) * np.exp(-s / 0.036) * 1.5 + np.sin(TAU * 131 * s) * np.exp(-s / 0.022) * 0.8
            slap = oneshot(rng.standard_normal(len(m)), band(260, 1700, 1)) * np.exp(-s / 0.016) * 2.4
            y[(at + m) % n] += (hit + slap) * force * rng.uniform(0.8, 1.1)
    rub = spectrum(noise(n, rng), band(140, 900, 1))
    y += rub / rms(rub) * 0.10 * (1 + 0.8 * np.sin(TAU * turns * np.arange(n) / n))
    write(f"{out}/pneu_plat.wav", y, True, 0.8)


def scatter(y, count, rng, lo, hi, short, long_, power=3.0):
    """Sème des petits claquements secs dans une boucle ; beaucoup de faibles, quelques forts."""
    n = len(y)
    for _ in range(count):
        at = rng.integers(0, n)
        for k in range(1 if rng.random() < 0.7 else rng.integers(2, 6)):      # un craquement en entraîne d'autres
            i = at + int(k * rng.uniform(0.004, 0.05) * SR)
            d = rng.uniform(short, long_)
            m = np.arange(int(d * 7 * SR) + 8)
            s = m / SR
            hit = np.exp(-s / d) * (0.55 * np.sin(TAU * rng.uniform(lo, hi) * s + rng.uniform(0, TAU)) + 0.6 * rng.standard_normal(len(m)) * np.exp(-s / (d * 0.4)))
            y[(i + m) % n] += hit * rng.uniform(0.12, 1.0) ** power
    return y


def make_fire(out):
    """Feu de voiture : départ, ronflement et crépitement en boucle, extincteur, toux, cliquetis d'un moteur mal réglé."""
    rng = np.random.default_rng(47)
    # départ : l'essence s'enflamme d'un coup, un souffle grave qui gonfle, puis le ronflement
    secs = 2.6
    n = int(secs * SR)
    t = np.arange(n) / SR
    flap = 1 + 0.45 * wander(n, 13, rng) + 0.25 * wander(n, 31, rng)
    y = oneshot(noise(n, rng), low(95, 1)) * (1 - np.exp(-t / 0.045)) * np.exp(-t / 0.42) * 13
    y += oneshot(noise(n, rng), band(90, 420, 1)) * (1 - np.exp(-t / 0.07)) * np.exp(-t / 0.50) * 5.0 * flap
    y += oneshot(noise(n, rng), band(400, 2600, 1)) * (1 - np.exp(-t / 0.10)) * np.exp(-t / 0.62) * 1.5 * flap
    y += np.sin(TAU * np.cumsum(46 + 40 * np.exp(-t / 0.10)) / SR) * (1 - np.exp(-t / 0.02)) * np.exp(-t / 0.20) * 1.5
    write(f"{out}/feu_depart.wav", np.tanh(y * 0.55) * np.minimum(1, (secs - t) / 0.7), peak=0.9)
    # boucle : l'air aspiré ronfle, les flammes claquent comme un drap, plastiques et ressorts craquent
    n = int(9.0 * SR)
    flap = np.clip(1 + 0.55 * wander(n, 6, rng) + 0.45 * wander(n, 15, rng), 0.1, 2.5)
    y = spectrum(noise(n, rng), lambda f: high(32, 1)(f) * low(150, 1)(f))
    y = y / rms(y) * (0.75 + 0.35 * wander(n, 1.3, rng)) * flap ** 0.5
    mid = spectrum(noise(n, rng), lambda f: band(170, 900, 1)(f) * peak_at(330, 1.1, 1.8)(f))
    y += mid / rms(mid) * 0.52 * flap
    hiss = spectrum(noise(n, rng), band(1500, 7000, 1))
    y += hiss / rms(hiss) * 0.085 * flap
    crack = scatter(np.zeros(n), 330, rng, 1500, 7500, 0.0006, 0.0035)
    crack = scatter(crack, 34, rng, 320, 1300, 0.004, 0.013, 2.0)
    write(f"{out}/feu_boucle.wav", np.tanh((y * 0.42 + crack * 2.3) * 0.7), True, 0.85)
    # extincteur : jet de poudre, souffle large et rauque
    n = int(2.2 * SR)
    jet = spectrum(noise(n, rng), lambda f: band(700, 9500, 1)(f) * peak_at(2300, 1.3, 1.9)(f))
    jet = jet / rms(jet) * (1 + 0.22 * wander(n, 28, rng) + 0.10 * wander(n, 5, rng))
    rumble = spectrum(noise(n, rng), band(80, 420, 1))
    write(f"{out}/extincteur.wav", np.tanh((jet + rumble / rms(rumble) * 0.35) * 0.5), True, 0.72)
    # le cliquetis : des billes d'acier dans une boîte, à chaque combustion qui part trop tôt
    n = int(1.6 * SR)
    y = np.zeros(n)
    beats = 144
    for k in range(beats):
        force = max(0.0, rng.normal(0.35, 0.42)) * (1.5 if k % 4 == 1 else 0.8)
        at = int((k + rng.uniform(-0.12, 0.12)) / beats * n)
        m = np.arange(int(0.009 * SR))
        s = m / SR
        y[(at + m) % n] += force * (np.exp(-s / 0.0016) * np.sin(TAU * rng.uniform(5700, 6900) * s) + 0.7 * np.exp(-s / 0.0011) * np.sin(TAU * rng.uniform(2900, 3600) * s))
    write(f"{out}/cliquetis.wav", spectrum(y, band(2200, 9000, 1)), True, 0.5)
    # toux : trois formants excités par un souffle, puis un peu de voix ; étouffée par la main
    for i, pitch in enumerate((118, 104)):
        secs = 1.5
        n = int(secs * SR)
        t = np.arange(n) / SR
        y = np.zeros(n)
        for at, force in (((0.02, 1.0), (0.42, 0.8), (0.74, 0.45)) if i == 0 else ((0.02, 0.8), (0.50, 1.0))):
            s = np.clip(t - at, 0, None)
            blow = noise(n, rng) * (np.exp(-s / 0.020) * 1.5 + 0.55 * np.exp(-s / 0.085)) * (t > at)
            ph = TAU * np.cumsum(pitch * (1.0 + 0.5 * np.exp(-s / 0.05))) / SR
            voice = (np.mod(ph / TAU, 1.0) - 0.5) * (1 - np.exp(-s / 0.03)) * np.exp(-s / 0.10) * (1 + 0.4 * wander(n, 60, rng)) * (t > at)
            y += (blow + voice * 1.1) * force
        y = oneshot(y, lambda f: high(170, 1)(f) * low(3400, 1)(f) * peak_at(640, 3, 3.4)(f) * peak_at(1180, 4, 2.6)(f) * peak_at(2500, 5, 1.8)(f))
        write(f"{out}/toux_{i}.wav", np.tanh(y / np.abs(y).max() * 1.6) * np.minimum(1, (secs - t) / 0.2), peak=0.62)


GROUPS = {"feu": make_fire, "pneus": make_tires, "verre": make_glass, "police": make_police, "orage": make_thunder, "moteurs": make_engines, "route": make_road, "chocs": make_crashes, "atelier": make_workshop, "ambiance": make_ambience, "interface": make_interface}

if __name__ == "__main__":
    folder = sys.argv[1]
    os.makedirs(folder, exist_ok=True)
    for g in sys.argv[2:] or GROUPS:
        GROUPS[g](folder)
        print(g, "terminé", flush=True)
