#!/bin/bash
# file.sh <photo|calcul|lourd> commande… : attend son tour (4 cœurs et 16 Go pour tout le monde), puis lance la commande en priorité basse.
# photo : rendu d'images (2 à la fois) ; calcul : essais sans image, importation (3 à la fois) ; lourd : fabrication Blender (2 à la fois)
# Chacun réserve la mémoire qu'il prendra au plus fort (GO=nombre pour la changer) : le total réservé ne dépasse jamais la machine.
# PRESSE=1 : regarde plus souvent si c'est son tour.
D=${ATELIER:-/home/user/atelier}/file; mkdir -p $D/reserve
t=$1; shift
[[ ${GO:-1} =~ ^[0-9]+$ ]] || { echo "file.sh : GO doit être un nombre entier"; exit 2; }
case $t in photo) n=2; peak=$(( ${GO:-6} * 10 + 5 ));; calcul) n=3; peak=$(( ${GO:-1} * 10 + 3 ));; lourd) n=2; peak=$(( ${GO:-3} * 10 ));; *) echo "file.sh : photo, calcul ou lourd ?"; exit 2;; esac
ALL=138                                  # dixièmes de Go réservables ; le reste est pour le système
t0=$EPOCHSECONDS
arbre() {                                # mémoire d'une commande et de tout ce qu'elle a lancé, en ko
  local c k v l
  while read -r k v _; do [ "$k" = "VmRSS:" ] && { pris=$((pris + v)); break; }; done < /proc/$1/status 2>/dev/null
  l=""; read -r l < /proc/$1/task/$1/children 2>/dev/null
  for c in $l; do arbre $c; done
}
admis() {
  local sum=0 f p g free k v m pris
  for f in $D/reserve/*; do
    [ -e "$f" ] || continue
    p=${f##*/}
    if [ -d /proc/$p ]; then
      read -r g < "$f"; g=${g:-0}
      # après quatre minutes, on compte ce qui est vraiment pris (plus une marge), jamais moins des deux tiers de la réserve
      if [ $((EPOCHSECONDS - $(stat -c %Y "$f"))) -gt 240 ]; then
        pris=0; arbre "$p"; pris=$((pris / 104858 + 12)); m=$((g * 2 / 3)); [ $pris -lt $m ] && pris=$m; [ $pris -lt $g ] && g=$pris
      fi
      sum=$((sum + g))
    else rm -f "$f"; fi
  done
  [ $((sum + peak)) -le $ALL ] || return 1
  while read -r k v _; do [ "$k" = "MemAvailable:" ] && { free=$((v / 104858)); break; }; done < /proc/meminfo
  [ $free -ge $((peak + 8)) ]
}
while :; do
  for i in $(seq 1 $n); do
    exec 9>"$D/$t.$i"
    if flock -n 9; then
      exec 8>"$D/porte"
      if flock -w 2 8; then
        if admis; then
          echo $peak > "$D/reserve/$$"
          flock -u 8; exec 8>&-
          w=$((EPOCHSECONDS - t0)); [ $w -gt 5 ] && echo "(file : ${w} s d'attente)" >&2
          nice -n 8 "$@" 9>&-; c=$?
          rm -f "$D/reserve/$$"
          flock -u 9; exit $c
        fi
        flock -u 8
      fi
      exec 8>&-
      flock -u 9
    fi
    exec 9>&-
  done
  if [ -n "$PRESSE" ]; then sleep 1; else sleep $((2 + RANDOM % 3)).$((RANDOM % 10)); fi
done
