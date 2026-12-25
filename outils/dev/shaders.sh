#!/bin/bash
# shaders.sh : compile tous les shaders avec affichage et montre les erreurs
. "$(dirname "${BASH_SOURCE[0]}")/env.sh"
timeout 90 xvfb-run -a -s "-screen 0 640x480x24" $G --path $P --audio-driver Dummy --resolution 320x200 res://tests/_shaders.tscn 2>&1 | grep -E "ERROR|shaders|at: \(null\)|error" | sort | uniq -c | head -30
