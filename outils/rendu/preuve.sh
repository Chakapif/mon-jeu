#!/bin/bash
# preuve.sh <rendu> <dossier> : les mêmes vues de la carte d'essai dans un rendu nommé exprès
# (forward_plus ou gl_compatibility), pour comparer l'image de l'éditeur (F5) et celle de nos lanceurs.
# Mêmes scripts de photo, même taille, même heure du jeu ; seul le rendu change. Chaque lancement
# garde sa sortie entière dans <dossier>/journal-<vue>.txt ; ce texte-ci résume les erreurs.
R=${1:?rendu}; D=${2:?dossier}; mkdir -p "$D"; D=$(cd "$D" && pwd)
echo "PREUVE rendu demandé : $R, commit $(git rev-parse --short HEAD 2>/dev/null), $(date +%T)"
lancer() {
	local n=$1; shift
	echo "== $n ($R) départ $(date +%T)"
	godot --path . --rendering-method "$R" "$@" > "$D/journal-$n.txt" 2>&1
	echo "== $n ($R) code $? fin $(date +%T)"
	grep -E "RENDU |SHADER|ERROR|WARNING|Méthode de rendu|Vulkan|OpenGL API" "$D/journal-$n.txt" | sed 's/[0-9]\{2\}:[0-9]\{2\}:[0-9]\{2\}//' | sort | uniq -c | sort -rn | head -25
}
lancer reglages --resolution 1280x720 -s res://outils/rendu/reglages.gd
lancer camp --resolution 1280x720 --fixed-fps 30 --script "$JEU/bin/dans-cage/image.gd" -- res://scenes/essai.tscn "$D/1_camp.jpg" 150
lancer chateau --fixed-fps 60 -s res://outils/photo_cour_roland.gd -- "$D"
lancer nuit --fixed-fps 60 -s res://outils/photo_nuit_acte1a.gd -- "$D"
lancer boss --fixed-fps 60 -s res://outils/photo_tisseombre.gd -- "$D"
lancer feu --fixed-fps 60 --resolution 1600x900 -s res://outils/beaux_sorts/photos.gd -- "$D" soir
ls -la "$D"
echo "PREUVE finie $(date +%T)"
