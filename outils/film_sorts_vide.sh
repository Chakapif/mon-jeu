#!/bin/bash
# film_sorts_vide.sh <sortie> <sort> : filme les versions d'un sort du Tisseombre dans le jeu
# (film_sorts_vide.gd), puis en fait les vidéos et le sujet de galerie (montage_sorts_vide.py).
#   bash outils/film_sorts_vide.sh sortie trait_du_vide
sortie=${1:-sortie}; sort=${2:-trait_du_vide}
images=films_vide
mkdir -p "$images" "$sortie"
timeout -s TERM 1500 godot --fixed-fps 30 --path . -s res://outils/film_sorts_vide.gd -- "$images" "$sort"
code=$?
echo "godot : code $code"
pkill -P $$ godot 2>/dev/null
python3 outils/montage_sorts_vide.py "$images" "$sortie/$sort" "$sort"
du -sh "$sortie"/* 2>/dev/null
exit $code
