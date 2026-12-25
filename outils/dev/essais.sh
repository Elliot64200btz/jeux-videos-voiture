#!/bin/bash
# essais.sh : partie complète avec chaque voiture + commandes, en parallèle
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
cars="$*"; [ -z "$cars" ] && cars="citadine berline coupe"
for id in $cars; do h=$S/home_s$id; mkdir -p $h
 HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 175 $G --headless --fixed-fps 60 --path $P res://tests/smoke.tscn -- $id > $S/smoke_$id.log 2>&1 & done
h=$S/home_input; mkdir -p $h; HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 175 $G --headless --fixed-fps 60 --path $P res://tests/input.tscn > $S/input.log 2>&1 &
wait
for f in $cars; do echo "== $f"; grep -E "ECHEC|échec\(s\)|SCRIPT|Parse|ERROR|SHADER" $S/smoke_$f.log | sort | uniq -c | sort -rn | head -12; done
echo "== commandes"; grep -E "ECHEC|échec|SCRIPT|Parse|ERROR|SHADER" $S/input.log | sort | uniq -c | head -8
