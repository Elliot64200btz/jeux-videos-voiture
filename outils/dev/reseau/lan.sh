#!/bin/bash
# Deux ordinateurs sur le même réseau, sans Internet
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"
for n in lan1 lan2; do ip netns del $n 2>/dev/null; ip netns add $n; done
ip link add e1 netns lan1 type veth peer name e2 netns lan2
ip netns exec lan1 ip addr add 192.168.7.1/24 broadcast + dev e1; ip netns exec lan2 ip addr add 192.168.7.2/24 broadcast + dev e2
ip netns exec lan1 ip link set e1 up; ip netns exec lan2 ip link set e2 up; ip netns exec lan1 ip link set lo up; ip netns exec lan2 ip link set lo up
ip netns exec lan1 timeout 20 $G --headless --path $P res://tests/lan.tscn -- hote > $S/net/lan_hote.log 2>&1 & h=$!
sleep 1.5
ip netns exec lan2 timeout 20 $G --headless --path $P res://tests/lan.tscn -- invite > $S/net/lan_invite.log 2>&1
kill $h 2>/dev/null; wait $h 2>/dev/null
for f in lan_hote lan_invite; do echo "== $f"; grep -vE "^Godot|^$|audio|ALSA" $S/net/$f.log | cut -c1-230; done
for n in lan1 lan2; do ip netns del $n; done
