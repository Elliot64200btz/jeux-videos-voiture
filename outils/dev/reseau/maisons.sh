#!/bin/bash
# maisons.sh <boxA hôte> <boxB invité> : un hôte et un invité, chacun derrière sa box
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"; export W=${W:-1}
$DEV/reseau/monde.sh debut $1 $2
export RG_RENDEZVOUS=http://88.77.66.10:8080 RG_STUN=88.77.66.10:3478,88.77.66.11:3478
ip netns exec pcA$W timeout 45 $G --headless --path $P res://tests/rendezvous.tscn -- hote ABCDEFGH ${3:-26} > $S/net/m_hote$W.log 2>&1 & h=$!
sleep 6
ip netns exec pcB$W timeout 40 $G --headless --path $P res://tests/rendezvous.tscn -- invite ABCDEFGH ${4:-18} > $S/net/m_invite$W.log 2>&1
wait $h
echo "##### hôte derrière une box $1, invité derrière une box $2"
for f in m_hote$W m_invite$W; do echo "== $f"; grep -vE "^Godot|^$|audio|ALSA|  · " $S/net/$f.log | cut -c1-200; done
$DEV/reseau/monde.sh fin
