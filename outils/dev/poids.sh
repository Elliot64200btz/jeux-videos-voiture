#!/bin/bash
# poids.sh "x,z,cap,heure,vue" … : poids de chaque famille d'objets (une instance à la fois)
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
h=$S/home_poids; mkdir -p $h
for v in "$@"; do
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout ${LIMITE:-150} xvfb-run -a -s "-screen 0 1280x720x24" $G --path $P --resolution 1280x720 res://tests/_poids.tscn -- x "$v" > $S/poids.log 2>&1
echo "== $v"; grep -E "TOTAL|charge|en place|temps|appels|ombres|SCRIPT" $S/poids.log
done
