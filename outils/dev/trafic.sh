#!/bin/bash
# trafic.sh "60 x,z graine" ... : simulations de circulation en parallèle
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
i=0
for lot in "$@"; do i=$((i+1)); h=$S/home_t$i; mkdir -p $h
 HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 45 $G --headless --fixed-fps 60 --path $P res://tests/_trafic.tscn -- $lot > $S/trafic$i.log 2>&1 &
done; wait
for j in $(seq 1 $i); do echo "== lot $j"; grep -E "BILAN|CONTACT|BLOQU|CHOC|SCRIPT|Parse|   at: .*gd" $S/trafic$j.log | sort | uniq -c | sort -rn | grep -v BLOQ1 | head -${LIGNES:-12}; done
