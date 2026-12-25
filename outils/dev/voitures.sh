#!/bin/bash
# voitures.sh nom... : fabrique les voitures avec ombres, 4 à la fois
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; mkdir -p $S/neuf3; cd $S/vide
printf "%s\n" "$@" | xargs -P 4 -I{} sh -c "timeout 600 python3 $JEU/outils/make_cars.py $S/neuf3 --only {} --preview $S/neuf3 --views avant,arriere > $S/neuf3/{}.log 2>&1"
echo fini
