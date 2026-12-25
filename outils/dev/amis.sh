#!/bin/bash
# amis.sh <port> <retard "ms,variation,pertes"> : deux copies du jeu ensemble ; résultat dans $S/amis_<port>_{hote,invite}.log
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
port=$1; bad=$2; scene=${3:-amis}
go() { h=$S/home_amis_$1_$port; mkdir -p $h; HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h RG_RETARD="$bad" timeout ${LIMITE:-150} $G --headless --path $P res://tests/$scene.tscn -- $1 $port > $S/amis_${port}_$1.log 2>&1; }
go hote & go invite & wait
for r in hote invite; do echo "=== $r"; tr -d '\000' < $S/amis_${port}_$r.log | grep -aE "^OK|^ECHEC|^---|SCRIPT|ERROR: [^C]|^   *at:|^ *GDScript|km/h|ping|jeu pr" | grep -av "status < 0\|audio" | cut -c1-220 | head -${LIGNES:-60}; done
[ $scene = amis ] && python3 -I $DEV/ecart.py $S/home_amis_hote_$port $S/home_amis_invite_$port
