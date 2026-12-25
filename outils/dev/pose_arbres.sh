#!/bin/bash
# fabrique les arbres et les installe dans le jeu
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; cd $S; rm -rf arbres_v3; mkdir -p arbres_v3
python3 $JEU/outils/make_trees.py $S/amb $S/arbres_v3 2>&1 | grep "Trace\|Error:\|cases"
[ -f arbres_v3/arbres_loin.png ] || { echo "ÉCHEC fabrication"; exit 1; }
for f in arbres_loin.png bush.glb fir.glb fir_light.glb leaves_a.png leaves_b.png poplar.glb poplar_light.glb tree_a.glb tree_a_light.glb tree_b.glb tree_b_light.glb; do cp arbres_v3/$f $JEU/projet/assets/world/; done
$DEV/importe.sh; $DEV/copie.sh banc2
