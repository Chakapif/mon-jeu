#!/bin/bash
# film_sorts_vide.sh <sortie> <sort> : filme les versions d'un sort du Tisseombre dans le jeu
# (film_sorts_vide.gd), puis en fait les vidéos et le sujet de galerie (montage_sorts_vide.py).
#   bash outils/film_sorts_vide.sh sortie trait_du_vide
sortie=${1:-sortie}; sort=${2:-trait_du_vide}
images=films_vide
mkdir -p "$images" "$sortie"
timeout -s TERM 3400 godot --fixed-fps 30 --path . -s res://outils/film_sorts_vide.gd -- "$images" "$sort" $3
code=$?
echo "godot : code $code"
pkill -P $$ godot 2>/dev/null
if [ "$3" = court ]; then
  for d in "$images"/*/; do for i in 0015 0025 0035 0040 0044; do [ -f "$d$i.jpg" ] && cp "$d$i.jpg" "$sortie/$(basename "$d")-$i.jpg"; done; done
  ls "$sortie"; exit $code
fi
python3 outils/montage_sorts_vide.py "$images" "$sortie/$sort" "$sort"
du -sh "$sortie"/* 2>/dev/null
exit $code
