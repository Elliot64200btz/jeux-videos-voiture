#!/bin/bash
# tout.sh [mots…] : tous les essais du jeu sur une copie figée, chacun son tour dans la file d'attente, puis un bilan d'une ligne par essai.
# Avec des mots : seulement les essais dont le nom en contient un. Journaux : $S/tout/<essai>.log
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; D=$S/tout; mkdir -p $D
export PROJET=${PROJET:-$S/banc2}
echo "début $(date -u +%T)"; [ -n "$GARDE" ] || { PROJET= $DEV/copie.sh banc2; LONG=280 $DEV/file.sh calcul $DEV/importe.sh; }
L=""; n() { L="$L
$*"; }
n "partie_citadine 400 smoke citadine"; n "partie_berline 400 smoke berline"; n "partie_coupe 400 smoke coupe"; n "partie_kompakt 400 smoke kompakt"; n "partie_fourgon 400 smoke fourgon"
n "histoire 420 histoire 4"; n "histoire_fourgon 420 histoire 0"; n "commandes 400 input"; n "accueil 300 accueil"; n "pause 300 pause"; n "ouverture 420 ouverture"; n "posture 400 posture"; n "feu 420 feu"; n "boulots_garage 420 boulots garage"; n "boulots_tri 420 boulots tri"; n "boulots_livraison 420 boulots livraison"; n "travaux1 420 boulots2 flowers posters litter windows"; n "travaux2 420 boulots2 mow bins market moving"; n "travaux3 420 boulots2 wood site pump wash"; n "travaux4 420 boulots2 pizza express taxi fix"; n "courrier 300 courrier"; n "telephone 420 telephone"; n "plateformes 420 plateformes"
n "ep_course1 420 epreuves course citadine 0.6"; n "ep_course2 420 epreuves course coupe 0.9"; n "ep_drift 420 epreuves drift coupe"; n "ep_survie 420 epreuves survie berline"; n "ep_arene 420 epreuves arene citadine"; n "ep_montee 420 epreuves montee coupe"; n "ep_endurance 420 epreuves endurance berline"
n "ep_grandval 420 epreuves grandval"; n "travaux5 420 boulots2 tower"; n "ville_plan 300 ville plan tour"; n "ville_passants 300 ville passants"; n "ville_rue 300 ville rue"
n "commerces 300 commerces"; n "garees 300 garees"; n "maisons 300 maisons"; n "garage 300 garage"; n "police 300 police"; n "rassemblement 300 rassemblement"; n "crevaison 240 _crevaison"; n "tonneau 240 _tonneau coupe 70 1.2"
n "concession 300 concession"; n "particuliers 300 particuliers"; n "ruines 300 ruines"; n "boite 300 boite"; n "images 300 images"; n "personnages 300 personnages"; n "regard 300 regard"
n "etabli 300 etabli_ecran"; n "etabli_donnees 300 etabli_donnees"; n "moteurs 300 moteurs"; n "moteurs_son 300 moteurs_son"; n "moteur_voiture 420 moteur_voiture"
n "trafic1 200 _trafic 150 0,60 11"; n "trafic2 200 _trafic 150 300,-200 5"
while read -r nom t scene args; do [ -z "$nom" ] && continue
  if [ $# -gt 0 ]; then ok=""; for m in "$@"; do case $nom in *$m*) ok=1;; esac; done; [ -z "$ok" ] && continue; fi
  h=$S/home_tout_$nom; mkdir -p $h
  (HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h $DEV/file.sh calcul timeout $t $G --headless --fixed-fps 60 --path $PROJET res://tests/$scene.tscn -- $args > $D/$nom.log 2>&1; c=$?
   printf "%-18s code %-3s %s | %s\n" $nom $c "$(grep -aE 'échec\(s\)|échecs|BILAN' $D/$nom.log | tail -1 | cut -c1-110)" "$(grep -aE '^ECHEC|ÉCHEC|SCRIPT ERROR|Parse Error|SHADER ERROR' $D/$nom.log | sort | uniq -c | head -4 | cut -c1-190 | tr '\n' ';')") &
done <<< "$L"; wait
echo "fin $(date -u +%T)"
