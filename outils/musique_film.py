"""Compose la musique du film d'ouverture, calée sur le montage (originale, entièrement calculée).

Usage : python3 musique_film.py <reperes.json> <dossier de sortie>
reperes.json vient de tests/_film.tscn en lecture sans image : début de chaque plan, heure de chaque choc.
"""
import json
import sys

import numpy as np

from musique import (SR, TAU, Song, additive, clap, echo, env, epiano, filt, finish, hat, hp, hz, kick, lp, midi, pluck, reverb, saw, snare, square)

BPM = 126
marks = json.load(open(sys.argv[1]))
BAR = 60 / BPM * 4
at_bar = lambda name: next(p[0] for p in marks["plans"] if p[1] == name) / BAR
BARS = marks["duree"] / BAR
TAIL = 2
s = Song(BPM, int((BARS + TAIL) * 4), 21)
r = s.rng

RACE, PASS, DRIFT, SLOW, SMOKE, STORM, CRASH = (at_bar(n) for n in ("grille", "epingle", "entree", "ralenti", "fumee", "orage", "a fond"))
POP_SHOT, FLIP, SPIN, TOWARD, HUSH, FIRE, TITLE = (at_bar(n) for n in ("le pneu eclate", "bascule", "en l'air", "vers nous", "silence", "le feu", "titre"))
HIT = TITLE + 0.5


def noise_sweep(bars, f0, f1, up=True):
    n = int(bars * BAR * SR)
    t = np.arange(n) / n
    x = r.standard_normal((n, 2))
    out = np.zeros((n, 2))
    # bandes successives : le bruit monte (ou descend) dans l'aigu
    edges = np.linspace(0, n, 17).astype(int)
    for k in range(16):
        f = f0 * (f1 / f0) ** (k / 15)
        y = filt(x, lambda q, f=f: hp(f * 0.6, 1)(q) * lp(f * 1.7, 1)(q))
        w = np.clip(1 - np.abs(np.arange(n) - (edges[k] + edges[k + 1]) / 2) / (n / 16), 0, 1)
        out += y * w[:, None]
    return out * ((t ** 2.2 if up else (1 - t) ** 1.6)[:, None])


def wide(bus, bar, y, gain):
    i = int(bar * BAR * SR)
    b = s.bus(bus)
    m = min(len(y), len(b) - i)
    b[i:i + m] += y[:m] * gain


def boom(secs=2.6, f0=88, f1=31, dirt=1.6):
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.11)
    y = np.tanh(np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / (secs * 0.30)) * dirt)
    return y + filt(r.standard_normal(n), lp(900, 1)) * np.exp(-t / 0.09) * 0.8


def sheet(f=170, secs=2.2, seed=1):
    """Coup dans une grande tôle : partiels désaccordés qui traînent."""
    g = np.random.default_rng(seed)
    n = int(secs * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k in range(26):
        ratio = 1 + k * 0.61 + g.uniform(-0.2, 0.2)
        y += np.sin(TAU * f * ratio * t + g.uniform(0, TAU) + 0.5 * np.sin(TAU * g.uniform(3, 8) * t)) * np.exp(-t * (0.9 + k * 0.34)) / (1 + k * 0.16)
    return y / 6 + filt(g.standard_normal(n), hp(1800, 1)) * np.exp(-t / 0.03) * 0.5


def crash(secs=2.4, dec=0.6):
    n = int(secs * SR)
    t = np.arange(n) / SR
    return filt(r.standard_normal(n), hp(3800, 2)) * np.exp(-t / dec) * 0.5


def cowbell(note, secs=0.30):
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = hz(note)
    y = np.sign(np.sin(TAU * f * t)) + np.sign(np.sin(TAU * f * 1.482 * t))
    y = filt(y, lambda q: hp(f * 0.8, 2)(q) * lp(f * 4.2, 1)(q))
    return np.tanh(y * 1.4) * (0.65 * np.exp(-t / 0.045) + 0.35 * np.exp(-t / 0.16)) * env(n, 0.001, 9, 1, 0.02)


def sub808(note, secs, slide=None):
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = np.full(n, hz(note)) * (1 + 1.6 * np.exp(-t / 0.018))
    if slide:
        k = np.clip((t - secs * 0.55) / (secs * 0.2), 0, 1)
        f = f * (hz(slide) / hz(note)) ** k
    y = np.sin(TAU * np.cumsum(f) / SR)
    return np.tanh(y * 2.6) * env(n, 0.003, secs * 0.9, 0.2, 0.04)


def voices(notes, secs, attack=0.8):
    """Chœur lointain : harmoniques filtrées en « a », vibrato propre à chacun."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for i, note in enumerate(notes):
        for k in range(3):
            g = np.random.default_rng(i * 10 + k)
            f = hz(note) * (1 + g.uniform(-0.004, 0.004)) * (1 + 0.0045 * np.sin(TAU * g.uniform(4.4, 5.6) * t + g.uniform(0, 6)))
            ph = TAU * np.cumsum(f) / SR
            y = np.zeros(n)
            for h in range(1, 22):
                q = hz(note) * h
                a = np.exp(-((q - 720) / 260) ** 2) + 0.55 * np.exp(-((q - 1180) / 240) ** 2) + 0.22 * np.exp(-((q - 2700) / 500) ** 2) + (0.5 if h == 1 else 0)
                y += a * np.sin(ph * h)
            pan = (k - 1) * 0.7
            out[:, 0] += y * np.cos((pan + 1) * np.pi / 4)
            out[:, 1] += y * np.sin((pan + 1) * np.pi / 4)
    e = np.minimum(1, t / attack) * np.minimum(1, (secs - t) / 0.5).clip(0)
    return out * e[:, None] / (len(notes) * 3)


K, SN, H, HO = kick(1.2, 0.32, 48, 175), snare(r, 190, 1.0, 0.32, 0.09), hat(r, 0.03), hat(r, 0.13, 0.32)
CL = clap(r)
CR = crash()
guitar = {}


def power(note, beats, at, fifth=True, mute=False):
    """Accord de puissance joué par deux guitares, à gauche et à droite."""
    root = midi(note)
    for side in (-1, 1):
        key = (root, beats, side, fifth, mute)
        if key not in guitar:
            g = np.random.default_rng(root * 7 + side + 3)
            secs = beats * s.beat + 0.03
            y = sum(pluck(root + up, secs, 0.75, g, 0.9975 if not mute else 0.965) * v for up, v in (((0, 1), (7, .9), (12, .8)) if fifth else ((0, 1), (12, .6))))
            guitar[key] = y * env(int(secs * SR), 0.002, 5 if not mute else 0.10, 1 if not mute else 0.1, 0.03)
        s.put("guitare_g" if side < 0 else "guitare_d", at + r.uniform(0, 0.010), guitar[key], 1.0)


def bass(note, beats, at, gain=0.6):
    secs = beats * s.beat
    y = additive(hz(note), secs, saw, 2.5, 22)
    s.put("basse", at, y * env(len(y), 0.004, 0.7, 0.35, 0.03), gain)


def lead(note, at, ln, gain=1.0):
    y = pluck(midi(note), ln * s.beat + 0.06, 0.85, r, 0.9987)
    s.put("solo", at, y * env(len(y), 0.002, 4, 1, 0.04), gain)


def beat(bar, busy=True, fill=False, half=False):
    b0 = bar * 4
    if half:
        s.put("batterie", b0, K, 1.05)
        s.put("batterie", b0 + 1.5, K, 0.8)
        s.put("batterie", b0 + 2, SN, 1.05)
        s.put("batterie", b0 + 2, CL, 0.7)
    else:
        for b in range(4):
            s.put("batterie", b0 + b, K if b % 2 == 0 else SN, 1.0)
            if b % 2 == 0:
                s.put("batterie", b0 + b + (0.5 if b == 2 else 0.75), K, 0.85)
    for q in range(8 if not busy else 16):
        step = q * (0.5 if not busy else 0.25)
        s.put("batterie", b0 + step, H, (0.40, 0.16, 0.28, 0.18)[q % 4] if busy else (0.36, 0.26)[q % 2], 0.25)
    if fill:
        for q in range(8):
            s.put("batterie", b0 + 2 + q / 4, SN, 0.40 + 0.08 * q, 0.1 * (-1) ** q)


# --- Éveil : bourdon, vent, quelques notes perdues, un cœur qui bat --------------------------------
n = int((RACE + 0.2) * BAR * SR)
t = np.arange(n) / SR
swell = np.minimum(1, t / 3.0) * (1 - np.clip((t - (RACE - 0.06) * BAR) / 0.05, 0, 1))
drone = sum(np.sin(TAU * f * t + p) * a * (1 + 0.25 * np.sin(TAU * w * t + p)) for f, a, w, p in ((36.71, 1.0, 0.11, 0), (73.42, 0.55, 0.07, 1), (110.0, 0.30, 0.13, 2), (146.83, 0.16, 0.09, 3), (110.4, 0.28, 0.05, 4)))
wide("bourdon", 0, np.stack([drone, np.roll(drone, 900)], 1) * swell[:, None], 0.30)
air = filt(r.standard_normal((n, 2)), lambda f: hp(250, 1)(f) * lp(900, 1)(f)) * (0.6 + 0.4 * np.sin(TAU * 0.13 * t))[:, None] * swell[:, None]
wide("bourdon", 0, air, 0.10)
for note, at, ln, v in (("D4", 0.5, 4, .8), ("F4", 0.75, 4, .7), ("A4", 1.0, 5, .9), ("G4", 1.75, 4, .7), ("D5", 2.0, 4, .8), ("C5", 2.5, 4, .6), ("A4", 3.0, 5, .8), ("F4", 3.5, 3, .6), ("G4", 4.0, 4, .8), ("E4", 4.5, 4, .7)):
    s.put("piano", at * 4, epiano(note, ln * s.beat, v), 0.55, 0.3 * np.sin(at * 9))
for k, bar in enumerate((2.0, 3.0, 4.0, 5.0)):
    s.put("tole", bar * 4, sheet(150 + 23 * k, 2.4, k + 2), 0.42, (-0.4, 0.4, -0.2, 0.1)[k])
    s.put("impact", bar * 4, boom(2.0, 70, 33, 1.1), 0.34)
for bar in np.arange(3, 5.75, 0.5):
    v = 0.25 + (bar - 3) * 0.13
    s.put("batterie", bar * 4, filt(kick(0.9, 0.34, 44, 100), lp(500, 1)), v)
    s.put("batterie", bar * 4 + 0.45, filt(kick(0.8, 0.34, 42, 90), lp(400, 1)), v * 0.7)
wide("montee", RACE - 1, noise_sweep(1, 300, 7000), 0.55)
for q in range(8):
    s.put("batterie", RACE * 4 - 2 + q / 4, SN, 0.18 + 0.085 * q if q < 7 else 0.0)

# --- Course : guitares et batterie droite ------------------------------------------------------------
riff = ([("D2", 0, .75), ("D2", .75, .75), ("F2", 1.5, .5), ("G2", 2, 1), ("D2", 3, .5), ("C3", 3.5, .5)],
        [("D2", 0, .75), ("D2", .75, .75), ("A2", 1.5, .5), ("G2", 2, 1), ("F2", 3, .5), ("C2", 3.5, .5)])
high = ([("A#1", 0, 2), ("C2", 2, 2)], [("D2", 0, 2), ("F2", 2, 2)], [("A#1", 0, 2), ("C2", 2, 2)], [("D2", 0, 3), ("C2", 3, 1)])
song = {0: [("A4", 0, 1), ("D5", 1, 1), ("F5", 2, 1.5), ("E5", 3.5, .5)], 1: [("D5", 0, 1.5), ("C5", 1.5, .5), ("A4", 2, 2)], 2: [("A#4", 0, 1), ("D5", 1, 1), ("G5", 2, 1.5), ("F5", 3.5, .5)], 3: [("E5", 0, 1), ("F5", 1, 1), ("A5", 2, 2)]}
for bar in np.arange(RACE, DRIFT):
    k = int(round(bar - RACE))
    part = riff[k % 2] if bar < PASS else high[int(round(bar - PASS)) % 4]
    beat(bar, True, fill=bar in (PASS - 1, DRIFT - 1))
    for note, at, ln in part:
        power(note, ln, bar * 4 + at)
        for q in np.arange(0, ln, 0.25 if bar >= PASS else ln):
            bass(note, min(0.25, ln) if bar >= PASS else ln, bar * 4 + at + q)
    if bar in (RACE, PASS, RACE + 2):
        s.put("batterie", bar * 4, CR, 0.55, 0.2)
    if bar >= PASS:
        for note, at, ln in song[int(round(bar - PASS)) % 4]:
            lead(note, bar * 4 + at, ln)
s.put("impact", RACE * 4, boom(1.6, 95, 36), 0.7)

# --- Drift : demi-tempo, basse saturée, cloches ------------------------------------------------------
s.put("impact", DRIFT * 4, boom(2.4, 100, 30, 2.2), 0.85)
bells = ([("D5", 0), ("D5", .75), ("F5", 1.5), ("D5", 2), ("A5", 2.5), ("G5", 3), ("F5", 3.5)], [("D5", 0), ("D5", .75), ("C5", 1.5), ("D5", 2), ("F5", 2.5), ("E5", 3), ("C5", 3.5)],
         [("D5", 0), ("D5", .75), ("F5", 1.5), ("D5", 2), ("A5", 2.5), ("C6", 3), ("A5", 3.5)], [("G5", 0), ("F5", .75), ("E5", 1.5), ("F5", 2), ("D5", 2.5), ("C5", 3), ("D5", 3.5)])
low = (("D2", "D2"), ("A#1", None), ("G1", None), ("A1", "C2"))
for bar in np.arange(DRIFT, STORM):
    k = int(round(bar - DRIFT))
    slow = SLOW - 0.01 <= bar + 0.5 < SMOKE - 0.01
    if not slow:
        beat(bar, True, fill=bar == STORM - 1, half=True)
    note, slide = low[k % 4]
    s.put("sub", bar * 4, sub808(note, 1.4 * s.beat), 0.85)
    s.put("sub", bar * 4 + 1.5, sub808(note, 1.0 * s.beat), 0.7)
    s.put("sub", bar * 4 + 2.5, sub808(note, 1.5 * s.beat, slide), 0.8)
    for bell, at in bells[k % 4]:
        s.put("cloches_loin" if slow else "cloches", bar * 4 + at, cowbell(bell), 0.55, 0.25 * np.sin(at * 5))
        if not slow and k >= 2:
            s.put("cloches", bar * 4 + at, cowbell(bell[:-1] + str(int(bell[-1]) - 1)), 0.30, -0.2)
s.put("batterie", SMOKE * 4, CR, 0.6)
s.put("impact", SMOKE * 4, boom(1.8, 100, 33, 2.0), 0.8)
wide("montee", SMOKE - 0.5, noise_sweep(0.5, 500, 8000), 0.45)
wide("montee", STORM - 1, noise_sweep(1, 400, 9000), 0.50)

# --- Survie : cordes tremblées, guitares étouffées, tout se resserre ---------------------------------
s.put("impact", STORM * 4, boom(3.2, 80, 27, 2.0), 1.0)
s.put("batterie", STORM * 4, CR, 0.7)
steps = ("D2", "D2", "D#2", "D2", "F2", "F2", "F#2", "A2")
for bar in np.arange(STORM, POP_SHOT - 0.01, 1.0):
    k = int(round(bar - STORM))
    root = steps[k % 8]
    beat(bar, True, fill=k % 4 == 3)
    if k >= 4:
        for q in range(4):
            s.put("batterie", bar * 4 + q + 0.25, SN, 0.30, 0.2)
    for q in range(16):
        if q % 4 != 3 or k % 2:
            power(root, 0.25, bar * 4 + q / 4, True, True)
        bass(root, 0.25, bar * 4 + q / 4, 0.45 + 0.15 * (q % 4 == 0))
    m = int(1.02 * BAR * SR)
    tt = np.arange(m) / SR
    chord = [midi(root) + 24, midi(root) + 27, midi(root) + 31, midi(root) + 36]
    y = sum(additive(hz(c), 1.02 * BAR, saw, 0, 16, d, p)[:m] for c in chord for d, p in ((-0.003, 0), (0.003, 2)))
    shiver = 0.55 + 0.45 * np.sign(np.sin(TAU * tt * 4 / s.beat / 1.0))
    s.put("cordes", bar * 4, filt(y * shiver * env(m, 0.02, 9, 1, 0.03), lp(3200, 1)), 0.075 + 0.006 * k, 0.0)
wide("montee", POP_SHOT - 2, noise_sweep(2, 250, 9000), 0.60)
for q in range(16):
    s.put("batterie", (POP_SHOT - 1) * 4 + q / 4, SN, 0.25 + 0.04 * q, 0.15 * (-1) ** q)

# --- Accident : la musique s'arrête, reste un souffle, puis un chœur au ralenti -----------------------
n = int((HUSH - POP_SHOT) * BAR * SR)
t = np.arange(n) / SR
low_ = (np.sin(TAU * 36.71 * t) + 0.5 * np.sin(TAU * 55 * t + 1)) * np.minimum(1, t / 0.2) * np.minimum(1, (t[-1] - t) / 0.6)
wide("bourdon", POP_SHOT, np.stack([low_, low_], 1), 0.32)
for at in np.arange(POP_SHOT, FLIP, 0.5):
    s.put("impact", at * 4, filt(kick(1.0, 0.4, 40, 90), lp(420, 1)), 0.8)
    s.put("impact", at * 4 + 0.45, filt(kick(0.9, 0.4, 38, 80), lp(360, 1)), 0.55)
pop = next(c[0] for c in marks["chocs"] if c[1] == "pneu")
ring = int(2.8 * SR)
t = np.arange(ring) / SR
s.put("souffle", pop / s.beat, np.sin(TAU * 5200 * t) * np.exp(-t / 0.9) * np.minimum(1, t / 0.03), 0.045)
wide("choeur", FLIP, voices(["D3", "A3", "D4", "F4", "A4"], (SPIN - FLIP + 0.3) * BAR, 0.5), 0.9)
wide("choeur", SPIN, voices(["A#2", "F3", "D4", "F4", "C5"], (TOWARD - SPIN + 0.3) * BAR, 0.4), 1.0)
wide("choeur", TOWARD, voices(["G2", "D3", "A#3", "D4", "A4"], (HUSH - TOWARD) * BAR, 0.3), 1.0)
last = 0.0
for when, kind, force, who in marks["chocs"]:
    if kind == "choc" and when > (FLIP - 0.6) * BAR and when - last > 0.25:
        power_ = min(1.0, 0.45 + force * 0.045) * (1.0 if who == 0 else 0.6)
        s.put("impact", when / s.beat, boom(3.0, 95, 27, 2.4), power_)
        s.put("tole", when / s.beat, sheet(120 + 9 * force, 2.6, int(force * 7)), 0.38 * power_, 0.2)
        last = when
wide("montee", TOWARD, noise_sweep(HUSH - TOWARD - 0.15, 200, 6000), 0.42)

# --- Le feu, puis le titre ---------------------------------------------------------------------------
for note, at, ln, v in (("D4", 0.0, 4, .8), ("F4", 0.5, 4, .75), ("A4", 1.0, 4, .9), ("G4", 1.5, 5, .8), ("D4", 2.0, 3, .5)):
    s.put("piano", (FIRE + at) * 4, epiano(note, ln * s.beat, v), 0.62)
wide("montee", HIT - 0.75, noise_sweep(0.74, 300, 8000), 0.45)
s.put("impact", HIT * 4, boom(5.0, 105, 27, 2.8), 1.25)
s.put("batterie", HIT * 4, CR, 0.9)
s.put("tole", HIT * 4, sheet(110, 4.0, 9), 0.6)
for k, (note, ln) in enumerate((("D2", 4), ("F2", 4), ("A#1", 2), ("C2", 2), ("D2", 5))):
    at = HIT * 4 + (0, 4, 8, 10, 12)[k]
    power(note, ln, at)
    bass(note, ln, at, 0.7)
    s.put("batterie", at, K, 1.0)
    s.put("impact", at, boom(1.8, 80, 31, 1.6), 0.6)
for bar in range(3):
    beat(HIT + bar, False, half=True)
for note, at, ln in (("D4", 0, 1.5), ("F4", 1.5, .5), ("A4", 2, 2), ("G4", 4, 1.5), ("F4", 5.5, .5), ("C5", 6, 2), ("D5", 8, 1.5), ("F5", 9.5, .5), ("E5", 10, 2), ("D5", 12, 4)):
    lead(note, HIT * 4 + at, ln, 1.0)
wide("choeur", HIT, voices(["D3", "A3", "D4", "F4", "A4"], 2 * BAR, 0.1), 0.7)
wide("choeur", HIT + 2, voices(["A#2", "F3", "D4", "G4", "C5"], 1 * BAR, 0.1), 0.7)
wide("choeur", HIT + 3, voices(["D3", "A3", "D4", "F#4", "A4"], 1.6 * BAR, 0.1), 0.8)

# --- Mélange -------------------------------------------------------------------------------------------
cab = lambda f: hp(95, 2)(f) * lp(4300, 3)(f) * (1 + 0.8 * np.exp(-((f - 2400) / 900) ** 2))
for name, pan in (("guitare_g", -0.72), ("guitare_d", 0.72), ("solo", 0.08)):
    x = s.bus(name).sum(1)
    x = np.tanh(filt(x / (np.percentile(np.abs(x[x != 0]), 99.5) + 1e-9), hp(130, 1)) * (6 if name != "solo" else 9))
    x = filt(x, cab)
    s.tracks[name] = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1)
s.tracks["solo"] = echo(s.bus("solo"), s.beat * 0.75, 0.34, 3)
s.tracks["solo"] += reverb(s.bus("solo"), 1.6) * 0.25
s.tracks["cloches"] = echo(s.bus("cloches"), s.beat * 0.75, 0.25, 2)
s.tracks["cloches_loin"] = reverb(filt(s.bus("cloches_loin"), lp(1500, 2)), 3.0, 2500) * 1.3 + filt(s.bus("cloches_loin"), lp(900, 2)) * 0.5
s.tracks["sub"] = filt(s.bus("sub"), lp(1900, 1))
s.tracks["batterie"] += reverb(s.bus("batterie"), 0.7, 5000) * 0.14
s.tracks["piano"] += reverb(s.bus("piano"), 3.4, 3200) * 0.65
s.tracks["tole"] = s.bus("tole") * 0.7 + reverb(s.bus("tole"), 3.0, 4200) * 0.8
s.tracks["choeur"] += reverb(s.bus("choeur"), 3.5, 3600) * 0.55
s.tracks["cordes"] += reverb(s.bus("cordes"), 1.4) * 0.3
# la basse et les cordes s'effacent un instant sous chaque grosse caisse
mix = {"bourdon": 0.8, "piano": 0.85, "tole": 0.75, "impact": 0.95, "batterie": 1.15, "montee": 0.7, "guitare_g": 0.34, "guitare_d": 0.34, "basse": 0.80, "solo": 0.34, "sub": 0.85,
       "cloches": 0.60, "cloches_loin": 0.9, "cordes": 1.1, "choeur": 0.75, "souffle": 0.8}
finish(s, mix, sys.argv[2] + "/film", "Ouverture", 0.93)
if len(sys.argv) > 3:
    for name in mix:
        x = s.bus(name) * mix[name]
        rms = [np.sqrt(np.mean(x[int(a * BAR * SR):int((a + 2) * BAR * SR)] ** 2)) for a in range(0, int(BARS), 2)]
        print("%-12s" % name, " ".join("%4d" % (20 * np.log10(v + 1e-6)) for v in rms))
