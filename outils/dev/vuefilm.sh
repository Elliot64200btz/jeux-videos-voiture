#!/bin/bash
# vuefilm.sh <dossier> <plan:part>… : photos du film (TAILLE=640x360, IPS=30)
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
out=$1; mkdir -p $out; h=$S/home_film${LOT:-1}; mkdir -p $h
export HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h
timeout ${LIMITE:-1200} xvfb-run -a -s "-screen 0 1920x1080x24" $G --rendering-driver vulkan --audio-driver Dummy --fixed-fps ${IPS:-30} --resolution ${TAILLE:-640x360} --path $P res://tests/_vue_film.tscn -- "$@" > $out/log.txt 2>&1
grep -aE "SCRIPT|SHADER|ERROR|photo|fini|mémoire" $out/log.txt | grep -vE "audio|ALSA|CANT_OPEN|resources still|ObjectDB" | cut -c1-160 | head -${LIGNES:-60}
