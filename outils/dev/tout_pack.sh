#!/bin/bash
# tout_pack.sh <dossier du paquet> [mots…] : la série d'essais lancée depuis les fichiers livrés (jeu.pck, avec donnees.pck ou les mises à jour du dossier maj/). Journaux : $S/tout_pack/<essai>.log
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; P=$1; shift; D=$S/tout_pack; mkdir -p $D; cd $S/vide
echo "début $(date -u +%T)"
grep -oE 'n "[a-z][^"]+"' $DEV/tout.sh | sed 's/^n "//;s/"$//' | while read -r nom t scene args; do
  case $scene in _*) continue;; esac
  if [ $# -gt 0 ]; then ok=""; for m in "$@"; do case $nom in *$m*) ok=1;; esac; done; [ -z "$ok" ] && continue; fi
  h=$S/home_pk_$nom; u="$h/godot/app_userdata/Rouille et Gomme"; mkdir -p "$u"; rm -rf "$u/maj"; [ -d $P/maj ] && cp -r $P/maj "$u/maj"
  (RG_DOSSIER=$P HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h PRESSE=1 $DEV/file.sh calcul timeout $((t + 200)) $G --headless --fixed-fps 60 --main-pack $P/jeu.pck res://tests/$scene.tscn -- $args > $D/$nom.log 2>&1; c=$?
   printf "%-18s code %-3s %s | %s\n" $nom $c "$(grep -aE 'échec\(s\)|échecs|BILAN' $D/$nom.log | tail -1 | cut -c1-110)" "$(grep -aE '^ECHEC|ÉCHEC|SCRIPT ERROR|Parse Error|SHADER ERROR|illisible' $D/$nom.log | sort | uniq -c | head -4 | cut -c1-190 | tr '\n' ';')") &
done; wait; while pgrep -f "file.sh calcul timeout .*main-pack $P/jeu.pck" >/dev/null; do sleep 1; done
echo "fin $(date -u +%T)"
