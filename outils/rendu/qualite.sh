#!/bin/bash
# qualite.sh <rendu> <dossier> : les niveaux de « Qualité de l'image » dans un rendu nommé exprès.
R=${1:?rendu}; D=${2:?dossier}; mkdir -p "$D"; D=$(cd "$D" && pwd)
godot --path . --resolution 1920x1080 --rendering-method "$R" -s res://outils/rendu/qualite.gd -- "$D" > "$D/journal-qualite.txt" 2>&1
echo "code $?"; grep -E "QUALITE|SHADER|SCRIPT ERROR|Méthode de rendu" "$D/journal-qualite.txt" | cut -c1-300 | sort | uniq -c
