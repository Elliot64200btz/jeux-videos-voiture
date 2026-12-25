# env.sh : les chemins communs à tous les scripts de ce dossier (à charger, pas à lancer)
#   ATELIER  dossier de travail, jamais envoyé sur GitHub (moteur, journaux, photos) ; préparé par atelier.sh
#   PROJET   projet à essayer, si ce n'est pas celui d'ici
DEV=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
JEU=$(cd "$DEV/../.." && pwd)
export ATELIER=${ATELIER:-/home/user/atelier}
S=$ATELIER
G=${GODOT:-$S/godot-bin/Godot_v4.7.2-stable_linux.x86_64}
P=${PROJET:-$JEU/projet}
mkdir -p "$S/vide"
