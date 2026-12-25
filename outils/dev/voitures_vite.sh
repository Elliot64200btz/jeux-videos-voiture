#!/bin/bash
# voitures_vite.sh nom... : forme seule, sans ombres, pour juger la ligne
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; mkdir -p $S/neuf4; cd $S/vide
printf "%s\n" "$@" | xargs -P 4 -I{} sh -c "timeout 600 python3 $JEU/outils/make_cars.py $S/neuf4 --only {} --quick --preview $S/neuf4 --views avant,arriere > $S/neuf4/{}.log 2>&1"
echo fini
