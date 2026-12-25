#!/bin/bash
# suivante.sh : la version qu'on va publier saura-t-elle recevoir la suivante ? Lance deux fois le vrai jeu (« maj.py essai » d'abord), avec une
# fausse mise à jour sur un petit serveur : elle doit arriver sans un clic, puis s'ouvrir. Une version qui ne sait plus se mettre à jour ne peut
# plus être réparée à distance. Compter 3 minutes, 8 la première fois. Photos et journaux : $S/suivante/
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
B=$S/banc_maj; D=$S/suivante; F=$D/en_ligne; h=$S/home_suivante; u="$h/godot/app_userdata/Rouille et Gomme"; N=${ECRAN:-91}; W=$((8000 + N))
[ -f "$B/jeu.pck" ] || { echo "lance d'abord « maj.py essai »"; exit 2; }
rm -rf "$D" "$u/maj" "$u/pret.txt"; mkdir -p "$F" "$u"; cp -r "$B/maj" "$u/maj"
printf '[jeu]\n\nfilm_vu=true\n\n[video]\n\nimage=3\nmax_fps=30\n' > "$u/settings.cfg"
python3 - "$DEV" "$JEU/mises_a_jour" "$F" <<'FIN'
import hashlib, io, json, os, sys
sys.path.insert(0, sys.argv[1])
import maj
texte = b"une fausse mise a jour, pour l'essai\n"
liste = json.load(open(sys.argv[2] + "/maj.json", encoding="utf-8"))
chemin = sys.argv[3] + "/maj-99.0.0.pck"
maj.ecrit(chemin, {"essai_suivante.txt": (io.BytesIO(texte), 0, len(texte), hashlib.md5(texte).hexdigest())})
liste["paquets"].append({"version": "99.0.0", "taille": os.path.getsize(chemin), "sha256": maj.empreinte(chemin), "nouveau": ["Une fausse nouveauté, pour l'essai."]})
json.dump(liste, open(sys.argv[3] + "/maj.json", "w", encoding="utf-8"))
FIN
(cd "$F" && exec python3 -I -m http.server $W --bind 127.0.0.1) > "$D/serveur.log" 2>&1 & web=$!
Xvfb :$N -screen 0 640x400x24 > /dev/null 2>&1 & x=$!
trap 'kill $web $x 2>/dev/null' EXIT
sleep 1; bad=0
lance() {                                # <nom> : jusqu'à ce que l'accueil soit affiché et la fausse mise à jour rangée
  local t=$SECONDS j ok=""
  rm -f "$u/pret.txt"; cd "$S/vide"
  DISPLAY=:$N HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h RG_DOSSIER=$B RG_MAJ=http://127.0.0.1:$W/ "$G" --main-pack "$B/jeu.pck" --resolution 640x400 --audio-driver Dummy > "$D/$1.log" 2>&1 & j=$!
  while [ $((SECONDS - t)) -lt ${LIMITE:-280} ]; do
    [ -s "$u/pret.txt" ] && grep -q '"99.0.0"' "$u/maj/liste.cfg" && grep -q '^essais=0' "$u/maj/liste.cfg" && { ok=1; break; }
    kill -0 $j 2>/dev/null || break
    sleep 1
  done
  sleep 2; ffmpeg -y -loglevel error -f x11grab -video_size 640x400 -i :$N -frames:v 1 "$D/$1.png" 2>/dev/null
  kill $j 2>/dev/null; wait $j 2>/dev/null
  grep -aE "SCRIPT ERROR|Parse Error|illisible" "$D/$1.log" | sort | uniq -c | head -5 | grep . && ok=""
  [ -n "$ok" ] && echo "  OK    $1 ($((SECONDS - t)) s)" || { echo "  ECHEC $1 ($((SECONDS - t)) s)"; bad=$((bad + 1)); }
}
lance recue
[ "$(grep -c 'GET /maj-99' "$D/serveur.log")" = 1 ] || { echo "  ECHEC la mise à jour n'a pas été téléchargée"; bad=$((bad + 1)); }
lance ouverte
[ "$(grep -c 'GET /maj-99' "$D/serveur.log")" = 1 ] || { echo "  ECHEC téléchargée deux fois : elle ne s'est pas ouverte"; bad=$((bad + 1)); }
echo "--- $bad échec(s) ---"; exit $((bad > 0))
