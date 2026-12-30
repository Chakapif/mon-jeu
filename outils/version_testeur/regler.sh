#!/usr/bin/env bash
# Sur le serveur : un chapitre avec plusieurs héros, pour choisir sa difficulté.
#   outils/version_testeur/regler.sh <chapitre> '{"niveau": 10, "rarete": "commun"}' '{…}'
chapitre="$1"; shift; n=0; ici=$PWD
for heros in "$@"; do
  n=$((n+1)); mkdir -p "$ici/reglage-$n"
  XDG_DATA_HOME="$ici/reglage-$n" timeout 600 godot --headless --fixed-fps 60 --path . -s res://scripts/test_decouverte.gd -- --chapitre="$chapitre" --heros="$heros" > reglage-$n.txt 2>&1
  echo "######## $chapitre $heros, code $?"
  grep -E 'dernier essai|ECHEC|SCRIPT ERROR|Parse Error' reglage-$n.txt | uniq -c
done
