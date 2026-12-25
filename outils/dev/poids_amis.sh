#!/bin/bash
# poids_amis.sh : ce que coûtent 3 puis 7 amis à l'image (lignes POIDS)
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; h=$S/home_poids; r=$S/poids_amis.log
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout 200 xvfb-run -a -s "-screen 0 1280x720x24" $G --path $P --resolution 1280x720 res://tests/_poids_amis.tscn > $r 2>&1
tr -d "\000" < $r | grep -aE "POIDS|SCRIPT|at:.*gd|Parse"
