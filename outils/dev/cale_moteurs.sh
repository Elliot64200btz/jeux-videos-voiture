#!/bin/bash
# cale_moteurs.sh [codes…] : cale le remplissage des moteurs (tous si rien) sur leur vraie puissance, puis range les valeurs dans motor_specs.gd
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
h=$S/home_cale; mkdir -p $h
for i in 0 1 2 3; do
	HOME=$h XDG_DATA_HOME=$h timeout 100 $G --headless --path $P res://tests/_cale_moteurs.tscn -- $i 4 "$@" 2>&1 | grep -vE "^Godot|^$|ALSA|audio" > $S/cale_$i.log &
done
wait
python3 -I - $P/scripts/motor/motor_specs.gd $S/cale_[0-3].log <<'FIN'
import json, re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
done = 0
for log in sys.argv[2:]:
    for line in open(log, encoding="utf-8"):
        if not line.startswith("CAL "):
            continue
        d = json.loads(line[4:])
        new = '"ve": %.3f, "rc": %.1f, "tn": %.1f' % (d["ve"], d["rc"], d["tn"])
        if d["fade"] != 1.0:
            new += ', "fade": %.2f' % d["fade"]
        if "mg" in d:
            new += ', "mg": [%.1f, %.1f]' % tuple(d["mg"])
        a = text.index('\t"%s": {' % d["code"])
        b = text.index('"tale"', a)
        text = text[:a] + re.sub(r'"ve": .*?,\n', lambda m: new + ",\n", text[a:b], count=1, flags=re.S) + text[b:]
        done += 1
open(path, "w", encoding="utf-8").write(text)
print(done, "moteurs calés")
FIN
grep -hv "^CAL" $S/cale_[0-3].log | cut -c1-200
