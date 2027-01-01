#!/bin/bash
# vues.sh <outils> <sortie> <dossier de la branche> : les mêmes vues avant, encore avant (témoin), puis après, dans la même copie.
O=$1; S=$2; N=$3; I="$(cd "$(dirname "$0")" && pwd)"; mkdir -p outils/fluidite "$S"; cp "$O"/vues.gd outils/fluidite/
export XDG_DATA_HOME=$PWD/donnees-$$; mkdir -p "$XDG_DATA_HOME"
une() { timeout 1500 godot --path . --resolution 960x540 --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/vues.gd -- "$PWD/$S/$1" 2>&1 | grep -aE --line-buffered "^VUES|SCRIPT ERROR|Parse Error"; }
une avant; une temoin; cp -r "$N"/scripts/. scripts/; une apres
echo "== témoin : la version d'avant contre elle-même"; python3 -I "$I/planche.py" "$S/avant" "$S/temoin" "$S/temoin.jpg"
echo "== avant contre après"; python3 -I "$I/planche.py" "$S/avant" "$S/apres" "$S/planche.jpg"
