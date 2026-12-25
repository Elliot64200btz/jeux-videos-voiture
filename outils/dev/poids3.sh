#!/bin/bash
# poids3.sh "voiture:x,z,cap,heure,vue" … : coût de plusieurs vues et mémoire, une seule instance (projet = $PROJET ou le vrai)
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; h=$S/home_poids; mkdir -p $h
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout ${LIMITE:-170} xvfb-run -a -s "-screen 0 1280x720x24" $G --path $P --resolution 1280x720 res://tests/_poids3.tscn -- x "$@" > $S/poids3_$$.log 2>&1
grep -aE "VUE|VIDEO|SCRIPT|at:.*gd" $S/poids3_$$.log | tr -d "\000"
