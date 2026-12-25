#!/bin/bash
# photos_amis.sh <dossier> seul|ensemble|garage|carte|route …
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
out=$1; shift; mkdir -p $out; h=$S/home_${MAISON:-v1}
HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout ${LIMITE:-280} xvfb-run -a -s "-screen 0 1280x800x24" $G --path $P --resolution 1280x800 res://tests/_amis_vue.tscn -- "$out" "$@" > "$out/photos_$1.log" 2>&1
grep -aE "photo|SCRIPT|SHADER|Parse|ERROR: [^C]|^   *at:" "$out/photos_$1.log" | grep -v "status < 0" | sort | uniq -c | head -20
