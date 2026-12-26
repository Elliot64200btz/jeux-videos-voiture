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
if [ "$n" = 0 ]; then
  # la même séance revient chaque semaine : son dossier peut dater de la fois d'avant
  if git switch -q main && git merge -q --ff-only origin/main && [ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ]; then
    echo "RIEN EN ATTENTE : le dossier est au point de origin/main"; git status -s | head -20; exit 0
  fi
  echo "RIEN EN ATTENTE, mais ce dossier ne suit plus origin/main : regarde « git status » et remets-le au point avant de commencer"; exit 1
fi
echo "TRAVAIL EN ATTENTE sur origin/semaine ($n envoi(s)) : finis-le au lieu d'en commencer un autre"
git log --format='  %h %ad %s' --date=short origin/main..origin/semaine
