"""Compose et joue les morceaux de l'autoradio (musique originale, entièrement calculée).

Usage : python3 musique.py <dossier> [morceau …]
"""
import subprocess
import sys
import wave

import numpy as np

SR = 44100
TAU = 2 * np.pi
NAMES = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def hz(note):
    if isinstance(note, str):
        note = NAMES[note[:-1]] + 12 * (int(note[-1]) + 1)
    return 440.0 * 2 ** ((note - 69) / 12)


def midi(note):
    return NAMES[note[:-1]] + 12 * (int(note[-1]) + 1)


class Song:
    def __init__(self, bpm, beats, seed=1, swing=0.0):
        self.beat = 60.0 / bpm
        self.n = int(round(beats * self.beat * SR))
        self.tracks = {}
        self.rng = np.random.default_rng(seed)
        self.swing = swing

    def bus(self, name):
        return self.tracks.setdefault(name, np.zeros((self.n, 2)))

    def put(self, bus, at, y, gain=1.0, pan=0.0):
        """Pose un son à un temps donné ; ce qui dépasse revient au début (morceau en boucle)."""
        frac = (at * 2) % 1.0
        if abs(frac - 0.5) < 0.01:
            at += self.swing * 0.5
        i = int(at * self.beat * SR)
        out = self.bus(bus)
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        idx = (i + np.arange(len(y))) % self.n
        np.add.at(out, (idx, 0), y * gain * left)
        np.add.at(out, (idx, 1), y * gain * right)


def env(n, a=0.004, d=0.3, s=0.0, r=0.03):
    t = np.arange(n) / SR
    e = np.minimum(1, t / a) * (s + (1 - s) * np.exp(-t / d))
    k = min(n, int(r * SR))
    e[n - k:] *= np.linspace(1, 0, k)
    return e


def filt(x, gain):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = gain(np.maximum(f, 1e-3))
    if x.ndim == 2:
        return np.stack([np.fft.irfft(np.fft.rfft(x[:, c]) * g, len(x)) for c in (0, 1)], 1)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


lp = lambda fc, o=2: (lambda f: 1 / np.sqrt(1 + (f / fc) ** (2 * o)))
hp = lambda fc, o=2: (lambda f: 1 / np.sqrt(1 + (fc / f) ** (2 * o)))


def additive(freq, secs, shape, dark=0.0, n_max=40, detune=0.0, phase=0.0):
    """Onde riche dont les harmoniques aigus s'éteignent plus vite (corde pincée, basse)."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for h in range(1, n_max + 1):
        f = freq * h * (1 + detune)
        if f > 12000:
            break
        a = shape(h)
        if a:
            y += a * np.sin(TAU * f * t + phase * h) * (np.exp(-t * dark * h) if dark else 1)
    return y


saw = lambda h: 1 / h
square = lambda h: 1 / h if h % 2 else 0
tri = lambda h: ((-1) ** ((h - 1) // 2)) / h ** 2 if h % 2 else 0


def kick(punch=1.0, secs=0.34, f1=47, f0=150):
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.028)
    return np.tanh(np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / 0.13) * 1.6 * punch) + np.exp(-t / 0.002) * 0.25


def snare(rng, tone=185, bright=1.0, secs=0.26, dec=0.075):
    n = int(secs * SR)
    t = np.arange(n) / SR
    y = filt(rng.standard_normal(n), lambda f: hp(900, 1)(f) * lp(9000 * bright, 1)(f)) * np.exp(-t / dec) * 0.6
    return y + (np.sin(TAU * tone * t) + 0.5 * np.sin(TAU * tone * 1.6 * t)) * np.exp(-t / 0.05) * 0.55


def clap(rng):
    n = int(0.28 * SR)
    t = np.arange(n) / SR
    e = sum(np.where(t >= d, np.exp(-(t - d) / 0.007), 0) for d in (0, 0.011, 0.023)) + np.where(t > 0.03, np.exp(-(t - 0.03) / 0.075), 0) * 0.7
    return filt(rng.standard_normal(n), lambda f: hp(700, 2)(f) * lp(5200, 1)(f)) * e * 0.6


def hat(rng, dec=0.03, secs=0.10):
    n = int(secs * SR)
    t = np.arange(n) / SR
    return filt(rng.standard_normal(n), hp(7200, 3)) * np.exp(-t / dec) * 0.5


def epiano(note, secs, vel=1.0):
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = hz(note)
    mod = np.sin(TAU * f * t) * 1.1 * vel * np.exp(-t / 0.5) + np.sin(TAU * f * 14 * t) * 0.16 * vel * np.exp(-t / 0.04)
    trem = 1 + 0.10 * np.sin(TAU * 4.6 * t)
    return np.sin(TAU * f * t + mod) * env(n, 0.003, 1.3, 0.0, 0.06) * trem * 0.5


def pluck(note, secs, bright=0.5, rng=None, decay=0.996):
    """Corde grattée (Karplus-Strong, calcul par blocs d'une période)."""
    f = hz(note)
    p = max(2, int(round(SR / f)))
    n = int(secs * SR)
    b = rng.standard_normal(p)
    k = np.array([bright * 0.5 + 0.25, 0.5 - bright * 0.25 + 0.0, 0.25 - bright * 0.25])
    k = k / k.sum() * decay
    out = np.zeros(n + p)
    b = b - b.mean()
    for i in range(0, n, p):
        out[i:i + p] = b[:min(p, n + p - i)]
        b = k[0] * b + k[1] * np.roll(b, 1) + k[2] * np.roll(b, 2)
    return out[:n]


def reverb(x, secs=1.4, dark=3500, seed=5, pre=0.012):
    rng = np.random.default_rng(seed)
    n = int(secs * SR)
    t = np.arange(n) / SR
    out = np.zeros_like(x)
    for c in (0, 1):
        ir = rng.standard_normal(n) * np.exp(-t * 6.9 / secs)
        ir = np.concatenate([np.zeros(int(pre * SR)), ir])
        full = np.zeros(len(x))
        m = min(len(ir), len(x))
        full[:m] = ir[:m]
        y = np.fft.irfft(np.fft.rfft(x[:, c]) * np.fft.rfft(full), len(x))
        out[:, c] = y
    out = filt(out, lambda f: lp(dark, 1)(f) * hp(220, 1)(f))
    return out / (np.abs(out).max() + 1e-9) * np.abs(x).max()


def echo(x, delay, feedback=0.4, times=4):
    y = x.copy()
    d = int(delay * SR)
    for k in range(1, times + 1):
        r = np.roll(x, d * k, 0) * feedback ** k
        y += r[:, ::-1] if k % 2 else r
    return y


def duck(song, amount=0.65, every=1.0):
    t = np.arange(song.n) / SR / song.beat
    ph = (t % every) / every
    return (1 - amount * np.exp(-ph / 0.16))[:, None]


def finish(song, mix, path, title, loud=0.92):
    x = sum(song.bus(k) * g for k, g in mix.items())
    x = filt(x, hp(28, 2))
    x = x / (np.sqrt(np.mean(x ** 2)) + 1e-9) * 0.17
    x = np.tanh(x * 1.25)
    x = x / np.abs(x).max() * loud
    raw = path + ".wav"
    with wave.open(raw, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-c:a", "libvorbis", "-q:a", "4", "-metadata", f"title={title}", path + ".ogg"], check=True)
    subprocess.run(["rm", raw], check=True)
    print(title, "%.0f s" % (len(x) / SR), flush=True)


# ---------------------------------------------------------------------------

def nationale(path):
    """House filtrée à la française."""
    bars = 32
    s = Song(122, bars * 4, 2)
    r = s.rng
    k, c, h1, h2 = kick(1.0), clap(r), hat(r), hat(r, 0.12, 0.3)
    chords = [("A2", ["G3", "C4", "E4", "B4"]), ("D2", ["F3", "C4", "E4", "A4"]), ("F2", ["E3", "A3", "C4", "G4"]), ("E2", ["D3", "G#3", "B3", "F4"])]
    stab = {}
    for i, (_, notes) in enumerate(chords):
        for secs in (0.22, 0.55):
            y = sum(additive(hz(n), secs, saw, 3.2, 26, d) for n in notes for d in (-0.003, 0.003))
            stab[i, secs] = y * env(len(y), 0.003, 0.35 if secs > 0.3 else 0.12, 0.0, 0.03) * 0.12
    for bar in range(bars):
        ch = (bar // 1) % 4
        root = midi(chords[ch][0])
        for b in range(4):
            at = bar * 4 + b
            if not 14 <= bar % 32 < 16:
                s.put("batterie", at, k, 1.0)
            if b % 2 and bar >= 4:
                s.put("batterie", at, c, 0.55)
            if bar >= 2:
                s.put("batterie", at + 0.5, h2, 0.42, 0.15)
                for q in (0.25, 0.75):
                    s.put("batterie", at + q, h1, 0.30 * r.uniform(0.7, 1), -0.2)
        if bar >= 4:
            for at, up, ln in ((0, 0, .4), (0.75, 0, .2), (1.5, 12, .25), (2.25, 0, .2), (2.5, 7, .3), (3.25, 10, .2), (3.5, 12, .3)):
                y = additive(hz(root + up), ln * 1.15 * s.beat + 0.05, saw, 5.5, 24)
                s.put("basse", bar * 4 + at, y * env(len(y), 0.004, 0.22, 0.15, 0.03), 0.62)
        if bar >= 8:
            for at, secs in ((0, .55), (0.75, .22), (1.5, .22), (2.5, .55), (3.25, .22)):
                s.put("accords", bar * 4 + at, stab[ch, secs], 1.0, 0.0)
        if bar >= 16 and bar % 8 < 6:
            line = [("E5", 0, .5), ("G5", .75, .25), ("A5", 1.5, .75), ("E5", 2.5, .25), ("D5", 3, .5), ("C5", 3.5, .4)] if bar % 2 == 0 else [("D5", 0, .5), ("E5", .75, .5), ("C5", 1.5, .5), ("A4", 2.25, 1.2)]
            for note, at, ln in line:
                n = int((ln * s.beat + 0.1) * SR)
                t = np.arange(n) / SR
                y = np.sign(np.sin(TAU * hz(note) * t + 0.10 * np.sin(TAU * 5.4 * t))) * 0.35 + np.sin(TAU * hz(note) * t)
                s.put("solo", bar * 4 + at, y * env(n, 0.01, 0.5, 0.4, 0.05), 0.20)
    # filtre qui s'ouvre et se ferme sur les accords
    x = s.bus("accords")
    t = np.arange(s.n) / s.n
    dull = filt(x, lp(650, 2))
    sweep = np.clip(0.5 - 0.5 * np.cos(TAU * t * 2), 0, 1)[:, None]
    s.tracks["accords"] = (dull * (1 - sweep) * 1.4 + x * sweep) * duck(s)
    s.tracks["accords"] += reverb(s.bus("accords"), 1.2) * 0.25
    s.tracks["basse"] = filt(s.bus("basse"), lp(1400, 1)) * duck(s, 0.5)
    s.tracks["solo"] = echo(filt(s.bus("solo"), lp(3800, 1)), s.beat * 0.75, 0.42)
    finish(s, {"batterie": 1.0, "basse": 1.0, "accords": 1.5, "solo": 0.8}, path, "Nationale 7")


def fauve(path):
    """Synthwave de fin de nuit."""
    bars = 32
    s = Song(104, bars * 4, 4)
    r = s.rng
    k, h1 = kick(1.1, 0.4, 45), hat(r, 0.025)
    prog = [("F#2", ["F#3", "A3", "C#4"]), ("D2", ["F#3", "A3", "D4"]), ("A2", ["E3", "A3", "C#4"]), ("E2", ["E3", "G#3", "B3"])]
    n = int(0.34 * SR)
    t = np.arange(n) / SR
    gated = filt(r.standard_normal(n), lambda f: hp(350, 1)(f) * lp(7500, 1)(f)) * np.where(t < 0.24, 0.75, 0.75 * np.exp(-(t - 0.24) / 0.012)) * 0.5 + np.sin(TAU * 170 * t) * np.exp(-t / 0.06) * 0.7
    for bar in range(bars):
        root, notes = prog[(bar // 2) % 4]
        for b in range(4):
            at = bar * 4 + b
            if bar >= 4:
                if b % 2 == 0:
                    s.put("batterie", at, k, 1.0)
                    if b == 2 and bar % 2:
                        s.put("batterie", at + 0.5, k, 0.8)
                else:
                    s.put("batterie", at, gated, 0.75)
            for q in range(4):
                if bar >= 2:
                    s.put("batterie", at + q / 4, h1, (0.34, 0.16, 0.26, 0.16)[q])
        for q in range(8):
            y = sum(additive(hz(midi(root) + (12 if q in (3, 6) else 0)), 0.30, saw, 4.0, 22, d) for d in (-0.004, 0.004))
            s.put("basse", bar * 4 + q / 2, y * env(len(y), 0.004, 0.25, 0.2, 0.04), 0.42)
        if bar % 2 == 0:
            for i, note in enumerate(notes + [notes[0][:-1] + "4" if notes[0][-1] == "3" else notes[0]]):
                y = sum(additive(hz(note), 8 * s.beat + 0.4, saw, 0, 14, d, p) for d, p in ((-0.0035, 0), (0.0, 1), (0.0035, 2)))
                s.put("nappe", bar * 4, y * env(len(y), 0.5, 9, 1, 0.6), 0.06, (i - 1.5) * 0.4)
        if bar >= 8:
            arp = [midi(x) + 12 for x in notes] + [midi(notes[1]) + 24]
            for q in range(16):
                note = arp[(q * 3) % 4] + (12 if q % 8 == 6 else 0)
                y = additive(hz(note), 0.20, square, 7.0, 18)
                s.put("arpege", bar * 4 + q / 4, y * env(len(y), 0.003, 0.09, 0, 0.02), 0.26, 0.5 * (-1) ** q)
        if 16 <= bar < 32 and bar % 8 < 7:
            mel = {0: [("C#5", 0, 1.5), ("A4", 1.5, .5), ("B4", 2, 1), ("C#5", 3, 1)], 1: [("F#5", 0, 2.5), ("E5", 3, .9)], 2: [("D5", 0, 1.5), ("C#5", 1.5, .5), ("A4", 2, 1.8)], 3: [("B4", 0, 1), ("A4", 1, 1), ("F#4", 2, 1.8)],
                   4: [("C#5", 0, 1.5), ("E5", 1.5, .5), ("A5", 2, 1.8)], 5: [("G#5", 0, 1), ("E5", 1, 1), ("C#5", 2, 1.8)], 6: [("B4", 0, 3.6)]}[bar % 8]
            for note, at, ln in mel:
                n = int((ln * s.beat + 0.25) * SR)
                t = np.arange(n) / SR
                vib = 0.006 * np.sin(TAU * 5.2 * t) * np.minimum(1, t / 0.35)
                ph = TAU * np.cumsum(hz(note) * (1 + vib)) / SR
                y = sum(np.sin(ph * h) / h for h in range(1, 12))
                s.put("solo", bar * 4 + at, y * env(n, 0.03, 2.0, 0.6, 0.22), 0.17)
    s.tracks["batterie"] += reverb(s.bus("batterie"), 0.7, 5000) * 0.16
    s.tracks["nappe"] = filt(s.bus("nappe"), lp(1900, 1)) * duck(s, 0.35, 2.0)
    s.tracks["solo"] = echo(filt(s.bus("solo"), lp(3200, 1)), s.beat * 0.75, 0.38)
    s.tracks["solo"] += reverb(s.bus("solo"), 1.8) * 0.3
    s.tracks["arpege"] = echo(s.bus("arpege"), s.beat * 0.75, 0.3, 3)
    finish(s, {"batterie": 1.0, "basse": 0.95, "nappe": 1.3, "arpege": 0.7, "solo": 0.95}, path, "Fauve")


def tole(path):
    """Rock de garage."""
    bars = 32
    s = Song(148, bars * 4, 6)
    r = s.rng
    k, sn, h1 = kick(1.2, 0.3, 52, 190), snare(r, 200, 1.0, 0.3, 0.09), hat(r, 0.035)
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    crash = filt(r.standard_normal(n), hp(4200, 2)) * np.exp(-t / 0.45) * 0.5
    riff = [("E2", 0, 1.5), ("E2", 1.5, .5), ("G2", 2, 1), ("A2", 3, 1)], [("E2", 0, 1.5), ("E2", 1.5, .5), ("D2", 2, 1), ("G2", 3, 1)]
    verse = [("A2", 0, 2), ("A2", 2, 1), ("C3", 3, 1)], [("G2", 0, 2), ("D2", 2, 2)]
    chorus = [("C3", 0, 2), ("G2", 2, 2)], [("D3", 0, 2), ("A2", 2, 2)]
    cache = {}
    for bar in range(bars):
        part = riff if bar % 16 < 8 else (verse if bar % 16 < 12 else chorus)
        if bar % 8 == 0:
            s.put("batterie", bar * 4, crash, 0.5, 0.2)
        fill = bar % 8 == 7
        for b in range(4):
            at = bar * 4 + b
            if b % 2 == 0:
                s.put("batterie", at, k, 1.0)
                if b == 2:
                    s.put("batterie", at + 0.5, k, 0.85)
            else:
                s.put("batterie", at, sn, 0.95)
            if fill and b >= 2:
                for q in range(4):
                    s.put("batterie", at + q / 4, sn, 0.45 + 0.12 * q)
            for q in (0, .5):
                s.put("batterie", at + q, h1, 0.38 if q == 0 else 0.26, 0.25)
        for note, at, ln in part[bar % 2]:
            root = midi(note)
            for side in (-1, 1):
                key = (root, ln, side)
                if key not in cache:
                    rr = np.random.default_rng(root * 7 + side + 3)
                    secs = ln * s.beat + 0.03
                    cache[key] = sum(pluck(root + up, secs, 0.75, rr, 0.9975) * g for up, g in ((0, 1), (7, .9), (12, .8))) * env(int(secs * SR), 0.002, 5, 1, 0.03)
                s.put("guitare_g" if side < 0 else "guitare_d", bar * 4 + at + r.uniform(0, 0.012), cache[key], 1.0, 0.0)
            secs = ln * s.beat
            y = additive(hz(root - 12 if root > 40 else root), secs, saw, 2.5, 20)
            s.put("basse", bar * 4 + at, y * env(len(y), 0.004, 0.8, 0.3, 0.03), 0.6)
        if bar >= 16 and bar % 16 < 8:
            lick = [("B4", 0, .5), ("D5", .5, .5), ("E5", 1, 1), ("G5", 2, .5), ("E5", 2.5, .5), ("D5", 3, .5), ("B4", 3.5, .5)] if bar % 2 == 0 else [("A4", 0, .5), ("B4", .5, 1), ("G4", 1.5, .5), ("E4", 2, 1.9)]
            for note, at, ln in lick:
                y = pluck(midi(note), ln * s.beat + 0.05, 0.85, r, 0.9985)
                s.put("solo", bar * 4 + at, y * env(len(y), 0.002, 3, 1, 0.03), 1.0)
    cab = lambda f: hp(95, 2)(f) * lp(4300, 3)(f) * (1 + 0.8 * np.exp(-((f - 2400) / 900) ** 2))
    for name, pan in (("guitare_g", -0.7), ("guitare_d", 0.7), ("solo", 0.1)):
        x = s.bus(name).sum(1)
        x = np.tanh(filt(x / (np.abs(x).max() + 1e-9), hp(130, 1)) * (9 if name != "solo" else 12))
        x = filt(x, cab)
        s.tracks[name] = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], 1)
    s.tracks["solo"] = echo(s.bus("solo"), 0.31, 0.3, 3)
    s.tracks["batterie"] += reverb(s.bus("batterie"), 0.6, 5000) * 0.14
    finish(s, {"batterie": 1.35, "basse": 0.85, "guitare_g": 0.42, "guitare_d": 0.42, "solo": 0.40}, path, "Tôle froissée")


def pluie(path):
    """Lo-fi tranquille."""
    bars = 20
    s = Song(78, bars * 4, 8, swing=0.16)
    r = s.rng
    k, sn, h1 = filt(kick(0.8, 0.35, 50, 110), lp(1800, 1)), filt(snare(r, 175, 0.5, 0.22, 0.055), lp(3600, 1)), filt(hat(r, 0.025), lp(9000, 1))
    prog = [("B1", ["A3", "D4", "F#4", "C#5"]), ("E2", ["G3", "B3", "D4", "F#4"]), ("A1", ["G3", "C#4", "F#4", "B4"]), ("D2", ["F#3", "A3", "C#4", "E4"])]
    tune = [[("F#5", .5, .5), ("E5", 1, .5), ("D5", 1.5, 1), ("B4", 3, .8)], [("D5", .5, 1), ("B4", 2, .5), ("A4", 2.5, 1.2)], [("C#5", 0, .5), ("D5", .5, .5), ("E5", 1, 1.5), ("C#5", 3, .8)], [("A4", .5, 2.4)]]
    for bar in range(bars):
        root, notes = prog[bar % 4]
        for i, note in enumerate(notes):
            s.put("piano", bar * 4 + i * 0.03 + r.uniform(0, 0.02), epiano(note, 3.6 * s.beat, r.uniform(0.6, 0.9)), 0.42, (i - 1.5) * 0.3)
            if bar % 2:
                s.put("piano", bar * 4 + 2.5 + i * 0.02, epiano(note, 1.3 * s.beat, 0.5), 0.26, (i - 1.5) * 0.3)
        for at, up, ln in ((0, 0, 1.4), (1.75, 0, .4), (2.5, 7, 1.2)):
            y = additive(hz(midi(root) + up), ln * s.beat, tri, 0.8, 9) + 0.3 * additive(hz(midi(root) + up), ln * s.beat, saw, 6, 8)
            s.put("basse", bar * 4 + at, y * env(len(y), 0.012, 0.9, 0.3, 0.08), 0.75)
        if bar >= 2:
            for at, v in ((0, 1), (1.75, .7), (2.5, .85)):
                s.put("batterie", bar * 4 + at, k, 0.85 * v)
            for at in (1, 3):
                s.put("batterie", bar * 4 + at + 0.02, sn, 0.62)
            for q in range(8):
                s.put("batterie", bar * 4 + q / 2, h1, r.uniform(0.18, 0.36), 0.2)
        if bar >= 8 and bar % 8 < 6:
            for note, at, ln in tune[bar % 4]:
                s.put("chant", bar * 4 + at, epiano(note, ln * s.beat + 0.5, 1.0), 0.36, 0.15)
    s.tracks["chant"] = echo(s.bus("chant"), s.beat * 0.75, 0.35, 3)
    s.tracks["chant"] += reverb(s.bus("chant"), 1.9, 2600) * 0.35
    crackle = np.zeros((s.n, 2))
    for _ in range(int(s.n / SR * 9)):
        i, m = r.integers(0, s.n - 90), np.arange(80)
        crackle[i:i + 80] += (r.uniform(0.2, 1) ** 3 * np.exp(-m / 9) * r.standard_normal(80))[:, None]
    hiss = filt(r.standard_normal((s.n, 2)), lambda f: hp(1200, 1)(f) * lp(6500, 1)(f))
    s.tracks["vinyle"] = crackle * 0.5 + hiss * 0.012
    s.tracks["piano"] = filt(s.bus("piano"), lp(2600, 1))
    finish(s, {"batterie": 0.95, "basse": 0.95, "piano": 1.0, "chant": 0.9, "vinyle": 0.25}, path, "Pluie fine")


def bal(path):
    """Valse musette à l'accordéon."""
    bars = 64
    s = Song(186, bars * 3, 9)
    prog = ["Am", "Am", "E7", "E7", "E7", "E7", "Am", "Am", "A7", "A7", "Dm", "Dm", "Am", "E7", "Am", "Am",
            "C", "C", "G7", "G7", "G7", "G7", "C", "E7", "Am", "Am", "Dm", "Dm", "Am", "E7", "Am", "Am"] * 2
    voic = {"Am": ("A2", "E2", ["A3", "C4", "E4"]), "E7": ("E2", "B2", ["G#3", "B3", "D4"]), "A7": ("A2", "E2", ["G3", "C#4", "E4"]), "Dm": ("D3", "A2", ["A3", "D4", "F4"]), "C": ("C3", "G2", ["G3", "C4", "E4"]), "G7": ("G2", "D3", ["G3", "B3", "F4"])}
    run = {"Am": ["A5", "C6", "E6", "C6", "A5", "E5"], "E7": ["G#5", "B5", "D6", "B5", "G#5", "E5"], "A7": ["A5", "C#6", "E6", "G6", "E6", "C#6"], "Dm": ["D6", "F6", "A6", "F6", "D6", "A5"], "C": ["E6", "G6", "E6", "C6", "G5", "E5"], "G7": ["D6", "F6", "D6", "B5", "G5", "F5"]}
    tune = {0: [("E5", 0, 1), ("A5", 1, 1), ("C6", 2, 1)], 1: [("E6", 0, 2), ("D#6", 2, .5), ("E6", 2.5, .5)], 2: [("D6", 0, 1), ("B5", 1, 1), ("G#5", 2, 1)], 3: [("E5", 0, 3)],
            4: [("G#5", 0, 1), ("B5", 1, 1), ("D6", 2, 1)], 5: [("F6", 0, 2), ("E6", 2, .5), ("D6", 2.5, .5)], 6: [("C6", 0, 1), ("A5", 1, 1), ("E5", 2, 1)], 7: [("A5", 0, 3)]}

    def reed(note, secs, trem=5.5, bright=0.62):
        n = int((secs + 0.05) * SR)
        t = np.arange(n) / SR
        f = hz(note)
        y = np.zeros(n)
        for d in (-trem / f / 2, 0, trem / f / 2):
            for h in range(1, 16):
                if f * h > 11000:
                    break
                y += bright ** (h - 1) * (0.7 if h == 2 else 1) * np.sin(TAU * f * (1 + d) * h * t + h + d * 900)
        return y * env(n, 0.018, 9, 1, 0.05) * 0.16
    for bar in range(bars):
        ch = prog[bar]
        lowa, lowb, notes = voic[ch]
        y = reed(lowa if bar % 2 == 0 else lowb, 0.8 * s.beat, 0.8, 0.5)
        s.put("basses", bar * 3, y, 1.25, -0.2)
        for b in (1, 2):
            for note in notes:
                s.put("accords", bar * 3 + b, reed(note, 0.32 * s.beat, 2.0, 0.5), 0.42, -0.25)
        if bar % 32 < 16 and bar % 16 < 8:
            for note, at, ln in tune[bar % 8]:
                s.put("melodie", bar * 3 + at, reed(note, ln * s.beat * 0.93), 1.0, 0.2)
        else:
            for q, note in enumerate(run[ch]):
                s.put("melodie", bar * 3 + q * 0.5, reed(note, 0.44 * s.beat), 0.92, 0.2)
    dry = sum(s.bus(k) for k in ("basses", "accords", "melodie"))
    s.tracks["salle"] = reverb(dry, 1.1, 3800) * 0.22
    finish(s, {"basses": 1.0, "accords": 1.0, "melodie": 1.0, "salle": 1.0}, path, "Le bal du samedi")


SONGS = {"nationale": nationale, "fauve": fauve, "tole": tole, "pluie": pluie, "bal": bal}

if __name__ == "__main__":
    for name in sys.argv[2:] or SONGS:
        SONGS[name](f"{sys.argv[1]}/{name}")
