#!/bin/bash
# tournage.sh <partie>… : le vrai tournage, en pleine qualité, une partie après l'autre ; une partie déjà réussie depuis la dernière correction n'est pas refaite
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; JOURNAL=$S/tournage.log
for p in "$@"; do
 a=$(date +%s); echo "$(date -u +%T) $p : début" >> $JOURNAL
 QUALITE=${QUALITE:-1} LIMITE=6900 GO=${GO:-8} PRESSE=1 $DEV/file.sh photo $DEV/pub.sh tourner $p 1280x720 24 >> $JOURNAL 2>&1
 grep -q "fin à l'image" $S/pub/$p.log && r=réussi || r=RATÉ
 echo "$(date -u +%T) $p : $r en $(( $(date +%s) - a )) s" >> $JOURNAL
done
echo "$(date -u +%T) tournage terminé" >> $JOURNAL
