#!/bin/bash
# pub2.sh musique : musiques des vidéos de la 1.1 (outils/pub/*.ogg), calées sur les plans lus sans image. Le découpage est dans outils/pub/videos.py.
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
O=$S/pub2; Z=$JEU/outils; mkdir -p $O/zik
[ "$1" = musique ] || { sed -n 2p "${BASH_SOURCE[0]}"; exit 2; }
for p in arrivee nuit glisse choc; do (h=$S/home_r_$p; mkdir -p $h; HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h PUB=$p REPERES=$O/rep_$p.json timeout 200 $G --headless --fixed-fps 30 --path $P res://tests/_pub2.tscn > $O/rep_$p.log 2>&1
  grep -aE "SCRIPT|ERROR.*gd" $O/rep_$p.log | sort | uniq -c | head -5) & done; wait
python3 - $O $Z/pub <<'PY'
import json, sys
sys.path.insert(0, sys.argv[2])
from videos import BAR, MESURES, VIDEOS
# rôle de chaque scène dans la musique de la première vidéo (musique_pub.py)
ROLE = {"arrivee": "epave", "moteur": "atelier", "banc": "peinture", "transfo": "tetes"}
FILM = {"n_file": "route", "epingle": "col", "entree": "drift", "orage": "survie"}
plans, chocs, t = [], [], 0.0
for p in VIDEOS["bande-annonce"]["parties"]:
    if p in ("nuit", "glisse", "choc"):
        m = json.load(open(f"{sys.argv[1]}/rep_{p}.json"))
        plans += [[t + a, FILM.get(n, n)] for a, n in m["plans"]]
        chocs += [[t + c[0]] + c[1:] for c in m["chocs"]]
        assert abs(m["duree"] - MESURES[p] * BAR) < 0.05, (p, m["duree"] / BAR)
        if p == "choc":
            plans.append([t, "amis"])
    else:
        plans.append([t, ROLE.get(p, p)])
    t += MESURES[p] * BAR
plans.sort(key=lambda q: q[0])
json.dump({"plans": plans, "chocs": chocs, "duree": t}, open(f"{sys.argv[1]}/reperes.json", "w"), ensure_ascii=False)
print("bande-annonce : %.1f s, %s" % (t, [(n, round(a / BAR, 2)) for a, n in plans]))
PY
(python3 $Z/musique_pub.py $O/reperes.json $O/zik && mv $O/zik/pub.ogg $Z/pub/bande-annonce.ogg) 2>&1 | tail -3 &
for v in "nuit 11.5 2 9 cloches" "epave 12.5 7.5 10 cloches" "moteur 11.5 6 9 guitares"; do set -- $v
  (mkdir -p $O/zik/$1; python3 $Z/musique_court.py $2 $3 $4 $5 $O/zik/$1 $1 && mv $O/zik/$1/$1.ogg $Z/pub/$1.ogg) 2>&1 | tail -2 &
done; wait
