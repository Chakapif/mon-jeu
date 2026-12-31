#!/bin/sh
# modeles_repris.sh — Tous les modèles se chargent-ils quand l'import est REPRIS d'une copie d'avant ?
#   sh outils/inventaire_release/modeles_repris.sh <liste>
# <liste> : les fichiers du dépôt, un par ligne (git ls-tree -r --name-only <version>).
# Un import neuf refait tout, et ne montre pas un fichier oublié dans le dépôt. Ici : un import
# entier, puis on ne garde que les fichiers du dépôt à côté de cet import (comme une mise à jour),
# un second import, et verifier_modeles.gd ouvre chaque modèle.
# Seulement dans une copie jetable, sans « .git » : ce qui n'est pas dans la liste est mis de côté.
liste=$(realpath "$1" 2>/dev/null)
cd "$(dirname "$0")/../.." || exit 2
[ -s "$liste" ] || { echo "modeles_repris : il faut la liste des fichiers du dépôt"; exit 2; }
[ -e .git ] && { echo "modeles_repris : pas dans une copie de travail, seulement dans une copie jetable"; exit 2; }
cote=$(mktemp -d) || exit 2
godot --headless --path . --import > "$cote/import1.txt" 2>&1
find assets -type f | sort > "$cote/la"
grep '^assets/' "$liste" | sort > "$cote/depot"
comm -23 "$cote/la" "$cote/depot" > "$cote/en_plus"
tar -cf "$cote/en_plus.tar" -T "$cote/en_plus" && while IFS= read -r f; do rm -f "$f"; done < "$cote/en_plus"
echo "modeles_repris : $(wc -l < "$cote/en_plus") fichiers faits par l'import, absents du dépôt, mis de côté"
godot --headless --path . --import > "$cote/import2.txt" 2>&1
godot --headless --path . -s res://outils/verifier_modeles.gd > "$cote/modeles.txt" 2>/dev/null
code=$?
grep '^MODELE' "$cote/modeles.txt"
rm -rf "$cote"
exit $code
