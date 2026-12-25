#!/bin/bash
# Installe les personnages fabriqués dans <dossier homme> <dossier femme>, puis ajoute les plis, les mèches, la combinaison et le casque.
# <dossier des simulations> (facultatif) : le tombé des tenues, à refaire seulement si les vêtements ont changé (3 min par tenue) :
#   python3 outils/plis.py simule <personnages> male:tshirt,male:veste… <dossier des simulations>
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; P=$JEU/projet/assets/people
cp $1/male.glb $2/female.glb $P/ && cp $1/textures/* $P/textures/ && cp $2/textures/* $P/textures/
python3 - "$1" "$2" $P/ <<'PY'
import json,sys,os,glob
P=sys.argv[3]
for n in ("tissus.json","anim_speeds.json"):
    a=json.load(open(f"{sys.argv[1]}/{n}")); a.update(json.load(open(f"{sys.argv[2]}/{n}"))); json.dump(a,open(P+n,"w"),indent=1)
made={os.path.basename(f) for d in sys.argv[1:3] for f in glob.glob(d+"/textures/*")}
old=[f for f in os.listdir(P+"textures") if not f.endswith(".import") and f not in made]
print("anciens fichiers encore présents :", old)
PY
O=$JEU/outils; SIM=${3:-$S/plis}
python3 $O/plis.py cuit $1 $P $SIM && python3 $O/cheveux.py $P && python3 $O/pilote.py $P $SIM
python3 $O/reglages_import.py $JEU/projet
