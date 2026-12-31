#!/bin/bash
# profil.sh <siege|cour|lande> <secondes> <sortie.txt> : la même partie, avec le profileur de Godot.
# À lire ensuite avec lire_profil.py. Le profileur ralentit tout : il dit qui coûte le plus, pas combien
# dure une vraie image (pour ça, partie.gd sans profileur).
set -u
yes c 2> /dev/null | timeout 1700 godot --headless --fixed-fps 60 --path . -d --profiling \
	-s res://outils/fluidite/partie.gd -- "$1" "$2" > "$3" 2>&1
grep -aE '^RES|^MOTEUR|SCRIPT ERROR' "$3"
