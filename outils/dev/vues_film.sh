#!/bin/bash
# vues_film.sh <dossier> <lot1> <lot2>… : photos du film, chaque lot (« 0:0.5,6:0.5 ») dans sa propre partie, deux à la fois
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; d=$1; shift; mkdir -p $d; cd $S/vide
k=0; for l in "$@"; do k=$((k+1)); (GO=7 PRESSE=1 LIMITE=${LIMITE:-420} TAILLE=${TAILLE:-960x540} $DEV/file.sh photo env LOT=$k $DEV/vuefilm.sh $d/lot$k ${l//,/ } 2>&1 | grep -aE "SCRIPT|SHADER|Parse|photo|fini" | sort | uniq -c | head -12) & sleep 1; done; wait
