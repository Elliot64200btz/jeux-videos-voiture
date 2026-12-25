#!/bin/bash
# amis_mixte.sh <port> <hote|invite> <ecran> <préfixe> : la copie Windows joue ce rôle, la copie Linux l'autre
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
port=$1; win=$2; lin=$([ $win = hote ] && echo invite || echo hote)
h=$S/home_amis_${lin}_$port; mkdir -p $h
(HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h RG_RETARD="20,10,0.01" timeout 100 $G --headless --path $P res://tests/amis.tscn -- $lin $port > $S/amis_${port}_$lin.log 2>&1) &
RG_RETARD="20,10,0.01" PREFIXE=$4 ECRAN=$3 LIGNES=1 $DEV/win.sh $S/win/essai_amis 100 - --headless -- $win $port > /dev/null 2>&1
wait
tr -d "\000\r" < $S/win/sortie_$3.log > $S/amis_${port}_$win.log
for r in $lin $win; do echo "=== $r $([ $r = $win ] && echo Windows)"; grep -aE "^OK|^ECHEC|^---|SCRIPT|^   *at:|^ *GDScript|km/h|ping|jeu pr" $S/amis_${port}_$r.log | grep -av "audio" | cut -c1-170 | tail -${LIGNES:-60}; done
