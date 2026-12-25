#!/bin/bash
# epreuves.sh "course citadine" "drift coupe" … : une partie par argument, 4 à la fois au plus
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
i=0
if $DEV/importe.sh | grep -q "SCRIPT ERROR\|MAUVAIS"; then $DEV/importe.sh | grep -A1 "SCRIPT ERROR" | head -6; echo "SCRIPTS EN ERREUR : essais annulés"; exit 1; fi
for a in "$@"; do i=$((i+1)); h=$S/home_e$i; mkdir -p $h
 HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 170 $G --headless --fixed-fps 60 --path $P res://tests/epreuves.tscn -- $a > $S/epreuve$i.log 2>&1 &
 if [ $((i % 4)) = 0 ]; then wait; fi
done; wait
for k in $(seq 1 $i); do echo "=== $k"; grep -vE "^Godot|^$|ALSA|audio" $S/epreuve$k.log | cut -c1-240 | head -${LIGNES:-60}; done
