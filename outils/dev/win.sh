#!/bin/bash
# win.sh <dossier de l'exe> <secondes> <fichier image ou -> [arguments…] : lance le jeu Windows sous Wine 11, photo de l'écran à la fin
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; W=$S/winehq/x/opt/wine-stable/bin
export WINEPREFIX=${PREFIXE:-$S/wine11_prefix} WINEDEBUG=${WINEDEBUG:--all} WINEDLLOVERRIDES="mscoree,mshtml=" DISPLAY=:${ECRAN:-77}; unset TMPDIR
d="$1"; n=$2; photo="$3"; shift 3
Xvfb $DISPLAY -screen 0 1280x720x24 > /dev/null 2>&1 & x=$!
sleep 1; cd "$d"
timeout $n $W/wine "Rouille et Gomme.exe" "$@" > $S/win/sortie_${ECRAN:-77}.log 2>&1 < /dev/null & g=$!
if [ "$photo" != "-" ]; then sleep $((n - 4)); import -window root "$photo"; fi
wait $g; echo "code $?"
$W/wineserver -k; kill $x
grep -aE "SCRIPT|ERROR|Parse|illisible|Vulkan|Godot|MESURE|échec|ECHEC|OK" $S/win/sortie_${ECRAN:-77}.log | tr -d "\000\r" | sort | uniq -c | sort -rn | head -${LIGNES:-12} | cut -c1-200
