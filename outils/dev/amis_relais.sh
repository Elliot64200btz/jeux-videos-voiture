#!/bin/bash
# amis_relais.sh <port> <délai ms> <variation ms> <perte 0-1> : deux joueurs à travers un relais au délai irrégulier
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; L=${LIMITE:-80}; r=$(($1 + 1))
go() { h=$S/home_amis_$1_$2; mkdir -p $h; HOME=$h XDG_DATA_HOME=$h XDG_CONFIG_HOME=$h timeout $L $G --headless --path $P res://tests/amis.tscn -- $1 $2 > $S/amis05/relais_${2}_$1.log 2>&1; }
python3 -I $DEV/relais.py $r $1 $2 $3 $4 $L ${SAUT:-0} > $S/amis05/relais_$1.txt 2>&1 & go hote $1 & go invite $r & wait
for f in $S/amis05/relais_${1}_hote.log $S/amis05/relais_${r}_invite.log; do echo "== $(basename $f)"; tr -d '\000' < $f | grep -aE "^ECHEC|jetée|ping|SCRIPT|^---|au même endroit" | cut -c1-140; done; cat $S/amis05/relais_$1.txt
