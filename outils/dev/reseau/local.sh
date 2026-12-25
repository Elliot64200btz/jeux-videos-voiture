#!/bin/bash
# Rendez-vous sur une seule machine : services locaux, un hôte, un invité, puis un mauvais code
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
python3 $DEV/reseau/services.py 127.0.0.1 127.0.0.1 > $S/net/services.log 2>&1 & sv=$!
export RG_RENDEZVOUS=http://127.0.0.1:8080 RG_STUN=127.0.0.1:3478
sleep 0.5
timeout 40 $G --headless --path $P res://tests/rendezvous.tscn -- hote ABCDEFGH 22 > $S/net/l_hote.log 2>&1 &
h=$!
sleep 8
timeout 30 $G --headless --path $P res://tests/rendezvous.tscn -- invite ABCDEFGH 5 > $S/net/l_invite.log 2>&1 &
timeout 30 $G --headless --path $P res://tests/rendezvous.tscn -- invite ZZZZEFGH 14 > $S/net/l_faux.log 2>&1 &
wait $h; sleep 2; kill $sv
for f in hote invite faux services; do echo "== $f"; grep -hvE "^Godot|^$|audio|ALSA" $S/net/l_$f.log $S/net/$f.log 2>/dev/null | cut -c1-260; done
