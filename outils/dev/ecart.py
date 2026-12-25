# Compare, à la même heure commune, où est une voiture chez son propriétaire et où l'ami la voit.
import sys, glob, math, bisect
def load(home):
    f = glob.glob(home + "/**/trace.csv", recursive=True)
    if not f: return None
    rows = []
    for l in open(f[0]):
        p = l.strip().split(";")
        if len(p) >= 5: rows.append([float(x) for x in p])
    return rows
a, b = load(sys.argv[1]), load(sys.argv[2])
if not a or not b:
    print("pas de trace"); sys.exit()
def compare(owner, viewer, who):
    t = [r[0] for r in owner]
    out = []
    for r in viewer:
        if len(r) < 9: continue
        i = bisect.bisect(t, r[0])
        if i < 1 or i >= len(t): continue
        p, q = owner[i-1], owner[i]
        if q[0] - p[0] > 60: continue
        k = (r[0] - p[0]) / max(q[0] - p[0], 1e-6)
        x = [p[j] + (q[j] - p[j]) * k for j in (1, 2, 3)]
        if math.dist(p[1:4], q[1:4]) > 3: continue
        v = math.dist(p[1:4], q[1:4]) / max(q[0] - p[0], 1e-6) * 1000
        yaw = abs((p[4] - r[8] + math.pi) % (2 * math.pi) - math.pi)
        if math.dist(x, r[5:8]) > 30: continue          # remise en place : l'ami l'apprend un instant plus tard
        out.append((math.dist(x, r[5:8]), v, yaw, r[0]))
    for name, sel in (("en roulant", [o for o in out if o[1] > 2]), ("à l'arrêt", [o for o in out if o[1] <= 2])):
        if sel:
            d = sorted(o[0] for o in sel); y = sorted(o[2] for o in sel)
            print("%s vu par l'ami, %s : écart médian %.2f m, 95 %% sous %.2f m, au pire %.2f m ; cap %.1f° médian, %.1f° (95 %%) ; %d mesures, vitesse max %.0f km/h" % (
                who, name, d[len(d)//2], d[int(len(d)*.95)], d[-1], math.degrees(y[len(y)//2]), math.degrees(y[int(len(y)*.95)]), len(d), max(o[1] for o in sel) * 3.6))
compare(a, b, "hôte"); compare(b, a, "invité")
for n, r in (("hôte", a), ("invité", b)):
    dt = [r[i][0] - r[i-1][0] for i in range(1, len(r))]
    print("%s : %d pas en %.1f s d'horloge, pas le plus long %.0f ms" % (n, len(r), (r[-1][0] - r[0][0]) / 1000, max(dt)))
