"""Musique de la vidéo de présentation : les thèmes du film d'ouverture, remontés sur le découpage de la pub.

Usage : python3 musique_pub.py <reperes_pub.json> <dossier de sortie>
reperes_pub.json : {"duree": s, "plans": [[début, nom, …]], "chocs": [[seconde, sorte, force, voiture]]}
Noms attendus, dans l'ordre : epave, atelier, peinture, tetes, route, col, drift, ralenti, fumee, amis, survie, bascule, en l'air, vers nous, silence, le feu, titre.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
src = open(os.path.join(HERE, "musique_film.py"), encoding="utf-8").read()
tools, rest = src.split("# --- Éveil", 1)
melange = rest.split("# --- Mélange", 1)[1].split("\n", 1)[1]
marks_ = json.load(open(sys.argv[1]))
# les outils du film cherchent ses repères : on leur donne ceux de la pub qui jouent le même rôle
same = {"grille": "route", "epingle": "col", "entree": "drift", "orage": "survie", "a fond": "bascule", "le pneu eclate": "bascule"}
have = {p[1]: p[0] for p in marks_["plans"]}
marks_["plans"] += [[have[v], k] for k, v in same.items() if k not in have]
tmp = os.path.join(sys.argv[2], "reperes_musique.json")
json.dump(marks_, open(tmp, "w"))
real, sys.argv = sys.argv, [sys.argv[0], tmp, sys.argv[2]]
exec(compile(tools, "outils du film", "exec"))
SHOP, PAINT, FACES, ROAD, PASS, DRIFT, SLOW, SMOKE, FRIENDS, STORM = (at_bar(n) for n in ("atelier", "peinture", "tetes", "route", "col", "drift", "ralenti", "fumee", "amis", "survie"))

# --- L'épave : bourdon, piano, coups de tôle ---------------------------------------------------------
n = int((SHOP + 0.2) * BAR * SR)
t = np.arange(n) / SR
swell = np.minimum(1, t / 1.6) * (1 - np.clip((t - (SHOP - 0.06) * BAR) / 0.05, 0, 1))
drone = sum(np.sin(TAU * f * t + p) * a * (1 + 0.25 * np.sin(TAU * w * t + p)) for f, a, w, p in ((36.71, 1.0, 0.11, 0), (73.42, 0.55, 0.07, 1), (110.0, 0.30, 0.13, 2), (146.83, 0.16, 0.09, 3), (110.4, 0.28, 0.05, 4)))
wide("bourdon", 0, np.stack([drone, np.roll(drone, 900)], 1) * swell[:, None], 0.30)
for note, at, ln, v in (("D4", 0.25, 4, .8), ("F4", 0.5, 4, .7), ("A4", 0.75, 5, .9), ("G4", 1.5, 4, .7), ("D5", 1.75, 4, .8), ("C5", 2.25, 4, .6), ("A4", 2.75, 4, .8), ("E4", 3.25, 3, .7)):
    if at < SHOP:
        s.put("piano", at * 4, epiano(note, ln * s.beat, v), 0.58, 0.3 * np.sin(at * 9))
for k, bar in enumerate(np.arange(1.0, SHOP, 1.0)):
    s.put("tole", bar * 4, sheet(150 + 23 * k, 2.4, k + 2), 0.42, (-0.4, 0.4, -0.2, 0.1)[k % 4])
    s.put("impact", bar * 4, boom(2.0, 70, 33, 1.1), 0.34)
for bar in np.arange(max(0.0, SHOP - 2), SHOP - 0.3, 0.5):
    s.put("batterie", bar * 4, filt(kick(0.9, 0.34, 44, 100), lp(500, 1)), 0.4)
wide("montee", max(0.0, SHOP - 1), noise_sweep(1, 300, 7000), 0.45)

# --- L'atelier et la peinture : un rythme d'outils, puis la basse, puis tout monte ------------------------
CLIC = filt(r.standard_normal(int(0.05 * SR)), hp(2500, 1)) * np.exp(-np.arange(int(0.05 * SR)) / SR / 0.008)
CLANG = sheet(520, 0.35, 4)[: int(0.35 * SR)]
roots = ("D2", "D2", "A#1", "C2")
for bar in np.arange(SHOP, FACES - 0.01, 1.0):
    k = int(round(bar - SHOP))
    for b in range(4):
        if bar + b / 4 >= FACES:
            break
        s.put("batterie", bar * 4 + b, K, 0.95 if b % 2 == 0 else 0.0)
        s.put("batterie", bar * 4 + b, CL if b % 2 else H, 0.55)
        for q in range(4):
            s.put("batterie", bar * 4 + b + q / 4, CLIC, (0.55, 0.18, 0.34, 0.24)[q], 0.5 * (-1) ** q)
        if bar >= PAINT:
            s.put("tole", bar * 4 + b + 0.5, CLANG, 0.22, 0.3)
            for q in np.arange(0, 1, 0.5):
                bass(roots[k % 4], 0.5, bar * 4 + b + q, 0.55)
    if bar >= SHOP + 1:
        for bell, at in ((("D5", 0), ("F5", .75), ("A5", 1.5), ("G5", 2.5)), (("D5", 0), ("C5", .75), ("A4", 1.5), ("C5", 2.5)))[k % 2]:
            s.put("cloches_loin", bar * 4 + at, cowbell(bell), 0.42, 0.3 * np.sin(at * 5))
s.put("impact", SHOP * 4, boom(1.8, 90, 34, 1.6), 0.6)
s.put("impact", PAINT * 4, boom(1.8, 95, 34, 1.8), 0.6)
wide("montee", PAINT, noise_sweep(1.0, 400, 8000), 0.35)

# --- Le personnage : tout s'allège, puis la vague ----------------------------------------------------------
for q in range(int(round((ROAD - FACES) * 4))):
    s.put("batterie", FACES * 4 + q, CL, 0.55)
    s.put("piano", FACES * 4 + q, epiano(("D5", "F5", "A5", "C6", "A5", "F5", "G5", "E5")[q % 8], 1.0 * s.beat, .7), 0.45, 0.3 * (-1) ** q)
wide("montee", max(FACES, ROAD - 1.5), noise_sweep(min(1.5, ROAD - FACES), 300, 9000), 0.60)
for q in range(8):
    s.put("batterie", ROAD * 4 - 2 + q / 4, SN, 0.20 + 0.085 * q if q < 7 else 0.0)

# --- La route : guitares --------------------------------------------------------------------------------------
part_course = rest.split("# --- Course", 1)[1].split("\n", 1)[1].split("# --- Drift", 1)[0]
RACE = ROAD
exec(compile(part_course, "course", "exec"))
part_drift = rest.split("# --- Drift", 1)[1].split("\n", 1)[1].split("# --- Survie", 1)[0]
keep, STORM = STORM, FRIENDS
exec(compile(part_drift, "drift", "exec"))
STORM = keep

# --- Entre amis : le thème respire, chœur et cloches --------------------------------------------------------------
wide("choeur", FRIENDS, voices(["A#2", "F3", "D4", "F4"], (STORM - FRIENDS) * BAR + 0.4, 0.3), 0.9)
for bar in np.arange(FRIENDS, STORM - 0.01, 0.5):
    k = int(round((bar - FRIENDS) * 2))
    s.put("sub", bar * 4, sub808(("A#1", "C2", "D2", "F2")[k // 2 % 4], 1.4 * s.beat), 0.7)
    s.put("batterie", bar * 4 + 1, CL, 0.6)
    s.put("batterie", bar * 4, K, 0.9)
    for q in range(4):
        s.put("batterie", bar * 4 + q / 2, H, 0.25, 0.3)
    for bell, at in ((("D5", 0), ("F5", .5), ("A5", 1.0), ("C6", 1.5)), (("C5", 0), ("E5", .5), ("G5", 1.0), ("A5", 1.5)))[k % 2]:
        s.put("cloches", bar * 4 + at, cowbell(bell), 0.30, 0.25 * np.sin(at * 5))
wide("montee", STORM - 1, noise_sweep(1, 400, 9000), 0.50)

# --- La survie, l'accident, le titre : comme dans le film ---------------------------------------------------------------
exec(compile(rest.split("# --- Survie", 1)[1].split("\n", 1)[1].split("# --- Accident", 1)[0], "survie", "exec"))
fin = rest.split("# --- Accident", 1)[1].split("\n", 1)[1].split("# --- Mélange", 1)[0]
fin = fin.replace('pop = next(c[0] for c in marks["chocs"] if c[1] == "pneu")', "pop = FLIP * BAR")
exec(compile(fin, "fin", "exec"))
exec(compile(melange.replace('"/film", "Ouverture"', '"/pub", "Bande-annonce"'), "melange", "exec"))
