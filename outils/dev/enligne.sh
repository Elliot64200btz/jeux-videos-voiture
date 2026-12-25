#!/bin/bash
# enligne.sh : la mise à jour publiée arrive-t-elle chez un joueur ? La télécharge depuis GitHub avec le jeu lui-même, puis relance pour voir s'il l'ouvre.
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
B=$S/banc_maj; A=https://raw.githubusercontent.com/Elliot64200btz/jeux-videos-voiture/main/mises_a_jour; L=$JEU/mises_a_jour/maj.json
[ -f "$B/jeu.pck" ] || { echo "lance d'abord « maj.py essai »"; exit 2; }
read -r v n < <(python3 -c "import json,sys; p=json.load(open(sys.argv[1]))['paquets']; print(p[-1]['version'] if p else '-', len(p))" "$L")
[ "$n" = 0 ] && { echo "aucune mise à jour publiée"; exit 0; }
for i in $(seq 1 36); do
  curl -fsS -m 20 "$A/maj.json" 2> /dev/null | cmp -s - "$L" && break
  [ "$i" = 36 ] && { echo "ECHEC : GitHub ne montre pas la même liste qu'ici"; exit 1; }
  sleep 10
done
h=$S/home_enligne; rm -rf "$h"; mkdir -p "$h"; cd "$S/vide"
jeu() { HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h RG_DOSSIER=$B timeout 200 "$G" --headless --main-pack "$B/jeu.pck" res://tests/mise_a_jour.tscn -- "$@" 2>&1 | grep -aE "^  |échec|SCRIPT ERROR"; }
jeu adresse "$A/"; jeu ouvre "$v" "$n"
