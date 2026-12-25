#!/bin/bash
# essai.sh <scène de tests sans .tscn> [secondes] [args…] : un essai, journal complet dans $S/<scène>.log
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
n=$1; t=${2:-40}; shift 2; h=$S/home_$n; mkdir -p $h
if timeout 60 $DEV/importe.sh | grep -A1 "SCRIPT ERROR\|MAUVAIS" | head -8 | tee -a /dev/stderr | grep -q .; then echo "SCRIPTS EN ERREUR"; exit 1; fi 2>&1
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout $t $G --headless --fixed-fps 60 --path $P res://tests/$n.tscn -- "$@" > $S/$n.log 2>&1
echo "code $?"; grep -vE "^Godot|^$|ALSA|audio" $S/$n.log | cut -c1-230 | head -${LIGNES:-70}
