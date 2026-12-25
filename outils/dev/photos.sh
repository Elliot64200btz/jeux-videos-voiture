#!/bin/bash
# photos.sh <dossier> "vue1" "vue2"… : photos pleine définition, une seule instance, sans limite courte
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
out=$1; shift; mkdir -p $out; h=$S/home_ph${LOT:-}; mkdir -p $h
export ECHELLE=${ECHELLE:-1.0} IMAGES=${IMAGES:-5}
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout ${LIMITE:-900} xvfb-run -a -s "-screen 0 1280x720x24" $G --path $P --resolution 1280x720 res://tests/_vue.tscn -- "$out" "$@" > "$out/photos.log" 2>&1
grep -hE "SCRIPT|SHADER|Parse" "$out/photos.log" | sort | uniq -c | head -5; echo "photos finies"
