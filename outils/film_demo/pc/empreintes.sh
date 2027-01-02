#!/bin/bash
# empreintes.sh <sortie> : empreinte sha256, taille et date de tous les fichiers de « Mon Jeu 3D » (sauvegardes, réglages, journaux)
cd /mnt/c/Users/*/AppData/Roaming/Godot/app_userdata/"Mon Jeu 3D" || exit 1
for f in * .[!.]* logs/* messages/* voix_essai/* objectdb_snapshots/*; do [ -f "$f" ] && echo "$(sha256sum < "$f" | cut -c1-64) $(stat -c '%s %y' "$f") $f"; done > "$1"; wc -l < "$1"; sha256sum "$1"
