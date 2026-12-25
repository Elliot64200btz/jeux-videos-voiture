#!/bin/bash
# monde.sh debut <boxA> <boxB> | fin
# Petit Internet : un service public, et deux maisons derrière leur box.
# Sortes de box : normale, ouverte (elle répond aux inconnus), stricte (change de port à chaque appel), upnp
. "$(dirname "${BASH_SOURCE[0]}")/../env.sh"; W=${W:-1}      # W : numéro du monde, pour en lancer plusieurs à la fois
fin() { for n in net$W boxA$W boxB$W pcA$W pcB$W; do ip netns pids $n 2>/dev/null | xargs -r kill 2>/dev/null; ip netns del $n 2>/dev/null; done; }
[ "$1" = fin ] && { fin; exit 0; }
fin
ip netns add net$W; ip netns exec net$W ip link add br0 type bridge; ip netns exec net$W ip link set br0 up; ip netns exec net$W ip link set lo up
ip netns exec net$W ip addr add 88.77.66.10/24 dev br0; ip netns exec net$W ip addr add 88.77.66.11/24 dev br0
box() { # lettre numéro sorte
  b=box$1$W; c=pc$1$W
  ip netns add $b; ip netns add $c
  ip link add w$1 netns $b type veth peer name n$1 netns net$W
  ip netns exec net$W ip link set n$1 master br0; ip netns exec net$W ip link set n$1 up
  ip link add l$1 netns $b type veth peer name eth0 netns $c
  ip netns exec $b ip addr add 88.77.66.$2/24 dev w$1; ip netns exec $b ip addr add 192.168.1.1/24 dev l$1
  for d in lo w$1 l$1; do ip netns exec $b ip link set $d up; done
  ip netns exec $b ip route add default via 88.77.66.10
  ip netns exec $c ip addr add 192.168.1.$2/24 dev eth0; ip netns exec $c ip link set eth0 up; ip netns exec $c ip link set lo up; ip netns exec $c ip route add default via 192.168.1.1
  ip netns exec $b sysctl -qw net.ipv4.ip_forward=1
  r=""; [ "$3" = stricte ] && r="--random-fully"
  ip netns exec $b iptables-legacy -t nat -A POSTROUTING -o w$1 -j MASQUERADE $r
  ip netns exec $b iptables-legacy -A FORWARD -i w$1 -m state --state ESTABLISHED,RELATED -j ACCEPT
  if [ "$3" != ouverte ]; then ip netns exec $b iptables-legacy -A INPUT -i w$1 -j DROP; fi
  if [ "$3" = upnp ]; then
    ip netns exec $b iptables-legacy -t nat -N MINIUPNPD; ip netns exec $b iptables-legacy -t nat -A PREROUTING -i w$1 -j MINIUPNPD
    ip netns exec $b iptables-legacy -N MINIUPNPD; ip netns exec $b iptables-legacy -A FORWARD -i w$1 ! -o w$1 -j MINIUPNPD
    ip netns exec $b iptables-legacy -t nat -N MINIUPNPD-POSTROUTING; ip netns exec $b iptables-legacy -t nat -A POSTROUTING -o w$1 -j MINIUPNPD-POSTROUTING
    printf 'ext_ifname=w%s\nlistening_ip=l%s\nenable_natpmp=yes\nenable_upnp=yes\nsecure_mode=yes\nsystem_uptime=yes\nuuid=00000000-0000-0000-0000-00000000000%s\nallow 1024-65535 0.0.0.0/0 1024-65535\n' $1 $1 $2 > $S/net/upnp$1$W.conf
    ip netns exec $b miniupnpd -d -P $S/net/upnp$1$W.pid -f $S/net/upnp$1$W.conf > $S/net/upnp$1$W.log 2>&1 &
  fi
  ip netns exec $b iptables-legacy -A FORWARD -i w$1 -j DROP
}
box A 21 ${2:-normale}; box B 22 ${3:-normale}
ip netns exec net$W python3 $DEV/reseau/services.py 88.77.66.10 88.77.66.11 > $S/net/services$W.log 2>&1 &
sleep 0.6
