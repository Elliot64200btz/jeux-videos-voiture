#!/bin/bash
# Liaison entre joueurs : quatre essais à la fois (bon et mauvais réseau)
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
r=$($DEV/importe.sh); if [ -n "$r" ]; then echo "$r"; exit 1; fi
go() { RG_RETARD="$2" timeout 70 $G --headless --path $P res://tests/lien.tscn -- $3 > $S/$1.log 2>&1; echo "code $?" >> $S/$1.log; }
go lien_1 "" & go lien_2 "" departs & (sleep 1; go lien_3 "80,20,0.02") & (sleep 1.5; go lien_4 "80,20,0.02" departs) & wait
for f in lien_1 lien_2 lien_3 lien_4; do echo "=== $f"; grep -vE "^Godot|^$|audio|ALSA" $S/$f.log | cut -c1-210; done
