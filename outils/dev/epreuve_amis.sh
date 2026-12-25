#!/bin/bash
# epreuve_amis.sh <port> <retard> <épreuve> <joueurs> [options] : n copies du jeu dans la même épreuve
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
port=$1; bad=$2; event=$3; n=$4; shift 4
for i in $(seq 1 $n); do
  h=$S/home_ep_${port}_$i; mkdir -p $h
  HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h RG_RETARD="$bad" timeout ${LIMITE:-200} $G --headless --path $P res://tests/amis_epreuve.tscn -- $i $port $event $n "$@" > $S/ep_${port}_$i.log 2>&1 &
done; wait
for i in $(seq 1 $n); do echo "=== $event, joueur $i"; tr -d '\000' < $S/ep_${port}_$i.log | grep -aE "^OK|^ECHEC|^---|SCRIPT|ERROR: [^C]|^   *at:|^ *GDScript|^arbitre|^parti|^    |^nouvelles|^rangement|^je quitte" | grep -av "status < 0\|audio" | cut -c1-230 | (if [ -n "$BREF" ]; then grep -v "^OK"; else cat; fi) | head -${LIGNES:-60}; done
