#!/bin/bash
# copie.sh <banc> : met à jour une copie du projet pour y photographier ou tester pendant que je continue
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"; mkdir -p $S/$1
cp -ru $P/. $S/$1/
# les réglages d'import et les fichiers importés doivent être identiques, quelle que soit leur date
(cd $P && find assets -name "*.import" | while read f; do cmp -s "$f" "$S/$1/$f" || cp "$f" "$S/$1/$f"; done)
(cd $P/.godot/imported && for f in *; do [ "$f" -nt "$S/$1/.godot/imported/$f" ] && cp "$f" "$S/$1/.godot/imported/$f"; done)
# fichiers supprimés dans l'original
(cd $S/$1 && find scripts shaders tests assets -type f | sort) > $S/a_$1; (cd $P && find scripts shaders tests assets -type f | sort) > $S/b_$1
comm -23 $S/a_$1 $S/b_$1 | while read f; do rm -f "$S/$1/$f"; done
exit 0
