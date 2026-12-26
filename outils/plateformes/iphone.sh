#!/bin/bash
# iphone.sh <dossier> : écrit le projet Xcode prêt à ouvrir, « <dossier>/Rouille et Gomme (iPhone) », images allégées et sans compte fictif.
# Il faut les modèles d'exportation iOS de Godot (« Gérer les modèles d'exportation » dans l'éditeur). Signer et compiler se fait ensuite sur un Mac.
set -e
. "$(dirname "${BASH_SOURCE[0]}")/../dev/env.sh"
ici=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); d="$1/Rouille et Gomme (iPhone)"
[ -e "$d" ] && { echo "existe déjà : $d"; exit 1; }
mkdir -p "$d"
$G --headless --path "$P" --export-release "iPhone et iPad" "$d/RouilleEtGomme.ipa" > "$1/export.log" 2>&1
grep -E "ERROR|SCRIPT" "$1/export.log" | sort | uniq -c | head -8 || true
python3 -I "$ici/iphone.py" "$d"
python3 -I "$ici/allege_images.py" "$d/RouilleEtGomme.pck" "$1/leger.pck"
mv "$1/leger.pck" "$d/RouilleEtGomme.pck"
du -sh "$d"
