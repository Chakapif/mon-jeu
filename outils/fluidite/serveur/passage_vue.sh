#!/bin/bash
mkdir -p outils/fluidite sortie; cp "$1"/passage_vue.gd outils/fluidite/; export XDG_DATA_HOME=$PWD/donnees-vue; mkdir -p "$XDG_DATA_HOME"
timeout 2000 godot --path . --resolution 960x540 --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/passage_vue.gd -- "$PWD/sortie" --debug > t.txt 2>&1; echo "code $?"
grep -aE "^VUE|SCRIPT ERROR|Parse Error|passage :" t.txt | cut -c1-240
montage sortie/*.jpg -tile 2x2 -geometry 640x360+4+4 sortie/planche.jpg 2>/dev/null || magick montage sortie/*.jpg -tile 2x2 -geometry 640x360+4+4 sortie/planche.jpg; ls -l sortie
