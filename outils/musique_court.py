"""Musique des vidéos courtes : une montée, une chute sur le temps fort, un dernier coup sur le titre. Originale, entièrement calculée.

Usage : python3 musique_court.py <duree> <chute> <titre> <style> <dossier> <nom>     (durées en mesures ; style : cloches ou guitares)
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "musique_film.py"), encoding="utf-8").read()
tools, rest = src.split("# --- Éveil", 1)
melange = rest.split("# --- Mélange", 1)[1].split("\n", 1)[1]
total, fall, logo = (float(v) for v in sys.argv[1:4])
style, folder, title = sys.argv[4:7]
names = ("grille", "epingle", "entree", "ralenti", "fumee", "orage", "a fond", "le pneu eclate", "bascule", "en l'air", "vers nous", "silence", "le feu", "titre")
tmp = os.path.join(folder, "reperes_court.json")
json.dump({"plans": [[0.0, n] for n in names], "chocs": [], "duree": total * 60 / 126 * 4}, open(tmp, "w"))
sys.argv = [sys.argv[0], tmp, folder]
exec(compile(tools, "outils du film", "exec"))

# --- La montée : cloches lointaines, bruits d'outils, un cœur, puis le souffle qui aspire ------------------
CLIC = filt(r.standard_normal(int(0.05 * SR)), hp(2500, 1)) * np.exp(-np.arange(int(0.05 * SR)) / SR / 0.008)
s.put("impact", 0, boom(2.4, 95, 32, 1.8), 0.7)
bells = ((("D5", 0), ("F5", .75), ("A5", 1.5), ("G5", 2.5)), (("D5", 0), ("C5", .75), ("A4", 1.5), ("C5", 2.5)))
for bar in np.arange(0, fall - 0.01, 0.25):
    k = int(round(bar * 4))
    if bar >= 0.5:
        s.put("batterie", k, K if k % 2 == 0 else CL, 0.75 if k % 2 == 0 else 0.45)
    for q in range(4):
        s.put("batterie", k + q / 4, CLIC, (0.55, 0.18, 0.34, 0.24)[q], 0.5 * (-1) ** q)
    if k % 4 == 0:
        s.put("sub", k, sub808(("D2", "A#1", "C2", "D2")[k // 4 % 4], 3.0 * s.beat), 0.55)
        for bell, at in bells[k // 4 % 2]:
            if k + at < fall * 4 - 0.2:
                s.put("cloches_loin", k + at, cowbell(bell), 0.55, 0.3 * np.sin(at * 5))
lift = min(1.5, fall * 0.6)
wide("montee", fall - lift, noise_sweep(lift, 300, 9000), 0.65)
for q in range(8):
    s.put("batterie", fall * 4 - 2 + q / 4, SN, 0.20 + 0.085 * q if q < 7 else 0.0)

# --- La chute : les thèmes du drift ou de la course ------------------------------------------------------------
SLOW = SMOKE = fall + 2
if style == "cloches":
    DRIFT, STORM = fall, logo
    exec(compile(rest.split("# --- Drift", 1)[1].split("\n", 1)[1].split("# --- Survie", 1)[0], "drift", "exec"))
else:
    RACE, PASS, DRIFT = fall, fall + 1, logo
    exec(compile(rest.split("# --- Course", 1)[1].split("\n", 1)[1].split("# --- Drift", 1)[0], "course", "exec"))

# --- Le titre --------------------------------------------------------------------------------------------------------
s.put("impact", logo * 4, boom(4.5, 105, 27, 2.8), 1.2)
s.put("batterie", logo * 4, CR, 0.9)
s.put("tole", logo * 4, sheet(110, 4.0, 9), 0.6)
wide("choeur", logo, voices(["D3", "A3", "D4", "F4", "A4"], (total - logo) * BAR + 0.8, 0.1), 0.8)
for k in range(int((total - logo) * 2)):
    s.put("sub", logo * 4 + k * 2, sub808(("D2", "F2", "A#1", "C2")[k % 4], 1.6 * s.beat), 0.7)
    s.put("batterie", logo * 4 + k * 2 + 1, CL, 0.55)
# les pistes que le mélange attend, même muettes
for name in ("bourdon", "piano", "basse", "guitare_g", "guitare_d", "solo", "sub", "cloches", "cordes", "souffle"):
    s.put(name, 0, np.ones(8) * 1e-4, 1.0)
exec(compile(melange.replace('"/film", "Ouverture"', '"/" + title, title'), "melange", "exec"))
