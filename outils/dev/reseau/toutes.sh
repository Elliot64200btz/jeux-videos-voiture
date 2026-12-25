#!/bin/bash
# Toutes les sortes de box, quatre mondes à la fois
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
lot() { k=1; for paire in "$@"; do (W=$k $DEV/reseau/maisons.sh ${paire/,/ } > $S/net/paire_$k.log 2>&1) & k=$((k+1)); done; wait; for i in $(seq 1 $((k-1))); do cat $S/net/paire_$i.log; done; }
lot "$@"
