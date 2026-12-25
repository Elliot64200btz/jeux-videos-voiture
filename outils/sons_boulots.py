"""Petits sons des boulots, fabriqués de toutes pièces : sonnette, aboiement, déclic de clé dynamométrique, étincelle."""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "projet", "assets", "sons")
rng = np.random.default_rng(7)


def save(name, x, peak=0.8):
    x = x / max(1e-9, np.abs(x).max()) * peak
    n = min(len(x), 400)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def t(seconds):
    return np.arange(int(SR * seconds)) / SR


def bell(freq, seconds):
    x = t(seconds)
    return sum(a * np.sin(2 * np.pi * freq * k * x) * np.exp(-x * d) for k, a, d in [(1, 1, 3.2), (2.76, 0.45, 5.5), (5.4, 0.22, 9.0), (8.9, 0.08, 16.0)])


def band(x, low, high):
    f = np.fft.rfft(x)
    hz = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(f * np.exp(-((np.log(np.maximum(hz, 1)) - np.log((low * high) ** 0.5)) / np.log((high / low) ** 0.5)) ** 2), len(x))


def bark(f0):
    x = t(0.24)
    pitch = f0 * (0.75 + 0.55 * np.exp(-((x - 0.05) / 0.05) ** 2)) * np.exp(-x * 1.2)
    phase = np.cumsum(pitch) / SR
    voice = 2 * (phase % 1) - 1 + 0.5 * rng.normal(size=len(x))
    sound = band(voice, 420, 900) + 0.8 * band(voice, 1100, 1900) + 0.25 * band(voice, 2600, 3600)
    return sound * np.minimum(1, x / 0.012) * np.exp(-np.maximum(0, x - 0.07) * 17)


ding = np.zeros(int(SR * 1.7))
for start, freq in [(0.0, 784.0), (0.42, 622.3)]:
    b = bell(freq, 1.2)
    i = int(start * SR)
    ding[i:i + len(b)] += b
save("sonnette", ding)
wouf = np.zeros(int(SR * 1.1))
for start, f0 in [(0.0, 430), (0.30, 400), (0.74, 450)]:
    b = bark(f0)
    i = int(start * SR)
    wouf[i:i + len(b)] += b
save("aboiement", wouf)
x = t(0.09)
save("declic", np.sin(2 * np.pi * 2150 * x) * np.exp(-x * 90) + 0.7 * np.sin(2 * np.pi * 3420 * x) * np.exp(-x * 130) + 0.5 * rng.normal(size=len(x)) * np.exp(-x * 400))
x = t(0.45)
crackle = rng.normal(size=len(x)) * (rng.random(len(x)) < 0.05 * np.exp(-x * 4)) * 4 + 0.35 * np.sign(np.sin(2 * np.pi * 100 * x)) * rng.normal(size=len(x))
save("etincelle", band(crackle, 1500, 7000) * np.exp(-x * 7))
