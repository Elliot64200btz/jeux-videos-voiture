#!/bin/bash
# vues.sh <dossier> <scène> [taille] -- arguments séparés par « ; » : une instance par lot
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
out=$1; scene=$2; size=$3; shift 3
mkdir -p "$out"
i=0
for lot in "$@"; do
  i=$((i+1)); h=$S/home_v$i; mkdir -p $h
  HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout ${LIMITE:-175} xvfb-run -a -s "-screen 0 ${size}x24" $G --path $P --fixed-fps 30 --resolution $size $scene -- "$out" $lot > "$out/lot$i.log" 2>&1 &
done
wait
grep -hE "SCRIPT|SHADER|Parse|ERROR|at: " "$out"/lot*.log | sort | uniq -c | sort -rn | head -12
