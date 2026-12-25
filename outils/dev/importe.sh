#!/bin/bash
# importe.sh : importe le projet puis charge tous les scripts ; code 1 s'il y a une erreur
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
r=$(timeout ${LONG:-110} $G --headless --path $P --import > $S/importe_$$.log 2>&1 || echo "IMPORT INCOMPLET (temps écoulé)"; grep -E "ERROR|WARNING|SCRIPT|Parse|at: GDScript" $S/importe_$$.log | head -20; rm -f $S/importe_$$.log)
v=$(timeout 60 $G --headless --path $P res://tests/_verif.tscn 2>&1 | grep -E "Parse Error|MAUVAIS|GDScript::reload \(res" | head -20)
b=$(grep -rl "valid=false" $P/assets --include=*.import | head -5 | sed "s/^/MAUVAIS import : /")
v="$v$b"
[ -n "$r$v" ] && { echo "$r"; echo "$v"; exit 1; }; exit 0
