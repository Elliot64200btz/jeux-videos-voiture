#!/bin/bash
# banc.sh "voiture état [sport]" ... : une mesure par lot, en parallèle
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
i=0
for lot in "$@"; do i=$((i+1)); h=$S/home_b$i; mkdir -p $h
 HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 110 $G --headless --fixed-fps 120 --path $P res://tests/bench.tscn -- $lot > $S/banc$i.log 2>&1 &
done; wait
for j in $(seq 1 $i); do grep -E "0-100|carrefour|SCRIPT|Parse" $S/banc$j.log | head -4; done
