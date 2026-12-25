#!/bin/bash
# reprise.sh : le passage précédent a-t-il laissé du travail sur la branche « semaine » ? À lancer en premier.
cd "${1:-$(dirname "${BASH_SOURCE[0]}")/../..}" || exit 1
git remote set-branches origin '*'                 # une copie neuve ne suit souvent que main : origin/semaine y manque, ou y reste vieux
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  git fetch -q -p --unshallow origin || exit 1     # sans l'historique, du travail déjà publié passerait pour du travail en attente
else
  git fetch -q -p origin || exit 1
fi
n=0; git rev-parse -q --verify origin/semaine > /dev/null && n=$(git rev-list --count origin/main..origin/semaine)
[ "$n" = 0 ] && { echo "RIEN EN ATTENTE : pars de origin/main"; exit 0; }
echo "TRAVAIL EN ATTENTE sur origin/semaine ($n envoi(s)) : finis-le au lieu d'en commencer un autre"
git log --format='  %h %ad %s' --date=short origin/main..origin/semaine
