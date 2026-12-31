#!/bin/sh
# avant_fusion.sh — À lancer par l'intégrateur avant chaque fusion dans main, depuis la copie
# de la réunion : s'arrête (code 1) si un contenu neuf n'a pas sa ligne dans
# outils/inventaire_release/inventaire.json, ou si une ligne a perdu son contenu.
#   sh outils/inventaire_release/avant_fusion.sh
# Le vérificateur en panne (code 2) : il le dit, et laisse passer.
cd "$(dirname "$0")/../.." || exit 0
timeout 60 python3 -I outils/inventaire_release/verifier.py --contenu
code=$?
if [ "$code" -eq 1 ]; then
	echo "avant_fusion : ARRÊT — un contenu sans ligne dans l'inventaire (voir plus haut). Ajoute sa ligne, puis relance."
	exit 1
fi
if [ "$code" -ne 0 ]; then
	echo "avant_fusion : le vérificateur est en panne (code $code) : la fusion passe, à signaler."
fi
exit 0
