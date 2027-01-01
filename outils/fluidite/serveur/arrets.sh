#!/bin/bash
# arrets.sh <dossier des outils> : matières fabriquées après le chargement, données neuves
mkdir -p outils/fluidite; cp "$1"/arrets.gd outils/fluidite/
export XDG_DATA_HOME=$PWD/donnees-$$; mkdir -p "$XDG_DATA_HOME"
timeout 1500 godot --path . --resolution 320x180 --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/arrets.gd 2>&1 | tee sortie-arrets.txt | grep -aE "^ARRETS|SCRIPT ERROR|Parse Error|matières préparées" ; echo "code $?"; tail -3 sortie-arrets.txt
