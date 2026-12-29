"""Réglages d'import des textures 3D : compression pour la carte graphique et « mipmaps »
(sans elles, les surfaces lointaines scintillent).

Usage : python3 reglages_import.py <dossier du projet>   puis  godot --headless --import
"""
import glob
import os
import re
import sys

project = sys.argv[1]
changed = 0
patterns = ["assets/textures/*.jpg.import", "assets/textures/*.png.import",
            "assets/people/textures/*.import", "assets/world/**/*.jpg.import",
            "assets/world/**/*.png.import", "assets/facades/pieces.jpg.import", "assets/facades/boutiques.jpg.import", "assets/facades/ville.jpg.import", "assets/facades/enseignes_ville.png.import", "assets/facades/etalages.png.import", "assets/cars/**/*.png.import", "assets/props/*/textures/*.import"]
for pattern in patterns:
    for path in glob.glob(os.path.join(project, pattern), recursive=True):
        text = open(path).read()
        name = os.path.basename(path)
        normal = "_nor" in name
        normal = normal or "_nor_" in name
        new = re.sub(r"compress/mode=\d+", "compress/mode=2", text)
        new = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", new)
        new = re.sub(r"detect_3d/compress_to=\d+", "detect_3d/compress_to=0", new)
        # peau, relief et cheveux : compression fine (BC7), sinon les dégradés tombent en petits carrés
        fine = "people/textures" in path and name.startswith(("skin_", "relief_", "hair_", "eye_", "meches"))
        fine = fine or name.endswith("_pbr.png.import")                 # quatre mesures par point : seul le BC7 les garde toutes
        fine = fine or name.startswith(("froisse.", "feu_"))            # pentes de la tôle froissée : pas d'escaliers dans les creux
        new = re.sub(r"compress/high_quality=\w+", "compress/high_quality=" + ("true" if fine else "false"), new)
        new = re.sub(r"compress/normal_map=\d+", "compress/normal_map=%d" % (1 if normal else 2), new)
        if new != text:
            open(path, "w").write(new)
            changed += 1
# mèches de cheveux : trois finesses déjà fabriquées, inutile d'en calculer d'autres
for path in glob.glob(os.path.join(project, "assets/people/cheveux/*.glb")):
    path += ".import"
    text = open(path).read() if os.path.exists(path) else '[remap]\n\nimporter="scene"\n\n[params]\n\nmeshes/generate_lods=false\nmeshes/create_shadow_meshes=false\nanimation/import=false\n'
    new = re.sub(r"meshes/(generate_lods|create_shadow_meshes)=\w+", r"meshes/\1=false", text)
    if new != text or not os.path.exists(path):
        open(path, "w").write(new)
        changed += 1
print(changed, "réglages modifiés")
