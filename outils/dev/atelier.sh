#!/bin/bash
# atelier.sh [modeles] : prépare une machine Linux neuve (Ubuntu 24.04) pour travailler sur le jeu. À relancer sans crainte : ce qui est déjà fait ne l'est pas deux fois.
#   sans argument   le moteur, l'affichage sans carte graphique, puis l'importation du projet (7 minutes la première fois)
#   modeles         en plus, de quoi refabriquer les personnages, les voitures et les arbres (Blender, MakeHuman, mouvements : 800 Mo)
# Finit par « PRÊT ». S'il dit « PAS ENCORE PRÊT », l'importation continue toute seule : le relancer.
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
export DEBIAN_FRONTEND=noninteractive
mkdir -p "$S/file/reserve" "$S/tele" /run/user/0; chmod 700 /run/user/0; rm -f "$S"/file/reserve/*
rate() { echo "MANQUE : $*"; exit 1; }
prend() { [ -s "$2" ] || { curl -fsSL -m 900 --retry 3 -o "$2.part" "$1" && mv "$2.part" "$2"; } || rate "téléchargement de $1"; }

# --- Programmes ---
libs="xvfb xauth mesa-vulkan-drivers libgl1-mesa-dri libvulkan1 libxcursor1 libxinerama1 libxrandr2 libxi6 libxkbcommon0 ffmpeg unzip curl iproute2"
absents=$(for l in $libs; do dpkg -s $l > /dev/null 2>&1 || echo $l; done)
if [ -n "$absents" ]; then { apt-get update -qq && apt-get install -y -qq --no-install-recommends $absents; } > "$S/apt.log" 2>&1 || rate "$absents (voir $S/apt.log)"; fi
python3 -c "import numpy, scipy, PIL" 2> /dev/null || pip install -q --break-system-packages numpy scipy pillow > "$S/pip.log" 2>&1 || rate "numpy, scipy et pillow (voir $S/pip.log)"

# --- Moteur ---
V=4.7.2-stable; L=https://github.com/godotengine/godot/releases/download/$V
if [ ! -x "$G" ]; then
  prend $L/Godot_v${V}_linux.x86_64.zip "$S/tele/godot.zip"; prend $L/SHA512-SUMS.txt "$S/tele/empreintes.txt"
  [ "$(sha512sum < "$S/tele/godot.zip" | cut -d' ' -f1)" = "$(grep " Godot_v${V}_linux.x86_64.zip$" "$S/tele/empreintes.txt" | cut -d' ' -f1)" ] || { rm -f "$S/tele/godot.zip"; rate "Godot est arrivé abîmé"; }
  mkdir -p "$S/godot-bin"; unzip -oq "$S/tele/godot.zip" -d "$S/godot-bin"; chmod +x "$G"
fi
"$G" --version > /dev/null 2>&1 || rate "Godot ne démarre pas"

# --- De quoi refaire les modèles ---
if [ "$1" = modeles ]; then
  python3 -c "import bpy, meshoptimizer" 2> /dev/null || pip install -q --break-system-packages bpy==5.3.1 meshoptimizer manifold3d scikit-image embreex > "$S/pip2.log" 2>&1 || rate "Blender (voir $S/pip2.log)"
  M=30c159e4632ce72a6c0c6ec9650987cf432608cc; X=~/.config/blender/5.3/extensions/user_default
  if [ ! -d $X/mpfb ]; then
    prend https://codeload.github.com/makehumancommunity/mpfb2/zip/$M "$S/tele/mpfb2.zip"
    mkdir -p $X; unzip -oq "$S/tele/mpfb2.zip" "mpfb2-$M/src/mpfb/*" -d "$S/tele" && mv "$S/tele/mpfb2-$M/src/mpfb" $X/mpfb && rm -rf "$S/tele/mpfb2-$M" || rate "MPFB"
  fi
  if [ ! -d "$S/mh/assets" ]; then
    mkdir -p "$S/mh"; prend https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip "$S/tele/makehuman.zip"
    unzip -oq "$S/tele/makehuman.zip" -d "$S/mh/assets" || rate "MakeHuman"
  fi
  mkdir -p "$S/cmu"
  for n in 07_01 07_04 07_12 08_01 09_01 111_28 113_21 137_28 137_32 140_06 141_16 141_20 16_35 18_08 18_10 19_08 40_10 77_01 77_02 93_07; do
    prend https://raw.githubusercontent.com/una-dinosauria/cmu-mocap/master/data/$(printf %03d $((10#${n%_*})))/$n.bvh "$S/cmu/$n.bvh"
  done
  mkdir -p "$S/amb"
  for n in Bark012 Grass001 Grass004 LeafSet009 LeafSet010; do
    [ -d "$S/amb/$n" ] || { prend "https://ambientcg.com/get?file=${n}_1K-JPG.zip" "$S/amb/$n.zip"; unzip -oq "$S/amb/$n.zip" -d "$S/amb/$n"; }
  done
fi

# --- Importation du projet, en arrière-plan : elle peut durer plus longtemps qu'une commande ---
if [ ! -f "$S/importe.fini" ] || [ ! -d "$P/.godot/imported" ]; then
  if ! pgrep -f "path $P --import" > /dev/null; then
    rm -f "$S/importe.fini"
    setsid nohup bash -c "'$G' --headless --path '$P' --import > '$S/importe_1.log' 2>&1 && touch '$S/importe.fini'" > /dev/null 2>&1 &
  fi
  t0=$EPOCHSECONDS; sleep 2
  while pgrep -f "path $P --import" > /dev/null; do
    [ $((EPOCHSECONDS - t0)) -gt ${PATIENCE:-100} ] && { echo "PAS ENCORE PRÊT : importation en cours, $(find "$P/.godot/imported" -type f 2> /dev/null | wc -l) fichiers. Relance atelier.sh."; exit 3; }
    sleep 2
  done
  sleep 1; [ -f "$S/importe.fini" ] || rate "l'importation s'est arrêtée (voir $S/importe_1.log)"
fi
LONG=280 "$DEV/importe.sh" || rate "des scripts sont en erreur, voir ci-dessus"
echo "PRÊT : moteur $("$G" --version 2> /dev/null | head -1), projet $P, travail dans $S"
