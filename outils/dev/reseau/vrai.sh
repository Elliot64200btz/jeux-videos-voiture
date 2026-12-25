#!/bin/bash
# Le vrai service de messages, à travers le passeur ; l'hôte et l'invité sont sur cette machine
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
python3 $DEV/reseau/passeur.py > $S/net/passeur.log 2>&1 & p=$!
python3 $DEV/reseau/services.py 127.0.0.2 127.0.0.2 > /dev/null 2>&1 & q=$!
export RG_RENDEZVOUS=http://127.0.0.1:8090 RG_STUN=127.0.0.2:3478
C=$(python3 -c "import secrets; print(''.join(secrets.choice('ABCDEFGHJKLMNPQRSTUVWXYZ') for _ in range(8)))")
sleep 0.6
timeout 40 $G --headless --path $P res://tests/rendezvous.tscn -- hote $C 24 > $S/net/v_hote.log 2>&1 & h=$!
sleep 8
timeout 30 $G --headless --path $P res://tests/rendezvous.tscn -- invite $C 8 > $S/net/v_invite.log 2>&1
wait $h; sleep 1
timeout 30 $G --headless --path $P res://tests/rendezvous.tscn -- invite $C 10 > $S/net/v_apres.log 2>&1
kill $p $q
for f in v_hote v_invite v_apres passeur; do echo "== $f"; grep -vE "^Godot|^$|audio|ALSA" $S/net/$f.log | cut -c1-200; done
