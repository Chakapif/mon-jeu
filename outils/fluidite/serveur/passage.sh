#!/bin/bash
# passage.sh <dossier « avant »> : l'essai sur la version d'avant (il doit rougir), puis sur la branche
une() { timeout 900 godot --headless --fixed-fps 60 --path . -s res://scripts/test_passage_de_carte.gd > "t-$1.txt" 2>&1; echo "== $1 : code $?"; grep -aE "^\[OK\]|^\[ECHEC\]|=== PASSAGE|SCRIPT ERROR|Parse Error|Invalid|at: .*passage" "t-$1.txt" | cut -c1-220; }
mkdir garde; for f in $(cd "$1" && find scripts -type f); do mkdir -p "garde/$(dirname $f)"; cp "$f" "garde/$f"; done; mv scripts/passage_de_carte.gd garde/
cp -r "$1"/scripts/. scripts/; une avant
cp -r garde/scripts/. scripts/; mv garde/passage_de_carte.gd scripts/; une apres
