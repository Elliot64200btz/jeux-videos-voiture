#!/bin/bash
# Envoie le jeu à Steam : remplit les scripts avec tes numéros, puis lance l'outil de Valve.
# Pour vérifier sans rien envoyer : ./envoyer.sh essai
set -euo pipefail
cd "$(dirname "$0")"
if [ ! -f numeros.txt ]; then
	echo "Copie d'abord numeros.exemple.txt en numeros.txt, puis remplis-le."
	exit 1
fi
. ./numeros.txt
for dossier in windows mac linux; do
	if [ ! -d "$JEU/$dossier" ]; then
		echo "Il manque le dossier « $JEU/$dossier »."
		exit 1
	fi
done
essai=0
if [ "${1:-}" = "essai" ]; then
	essai=1
fi
mkdir -p pret/journaux
for script in app_build depot_windows depot_mac depot_linux; do
	sed -e "s|NUMERO_APP|$APP|; s|NUMERO_WINDOWS|$DEPOT_WINDOWS|; s|NUMERO_MAC|$DEPOT_MAC|; s|NUMERO_LINUX|$DEPOT_LINUX|" \
		-e "s|ESSAI|$essai|; s|DOSSIER_DU_JEU|$JEU|; s|DOSSIER_DES_JOURNAUX|$PWD/pret/journaux|" "$script.vdf" > "pret/$script.vdf"
done
"$STEAMCMD" +login "$COMPTE" +run_app_build "$PWD/pret/app_build.vdf" +quit
