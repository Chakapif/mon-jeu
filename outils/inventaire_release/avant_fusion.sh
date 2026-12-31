#!/bin/sh
# avant_fusion.sh — À lancer par l'intégrateur avant chaque fusion dans main, depuis la copie
# de la réunion : s'arrête (code 1) si un contenu neuf n'a pas sa ligne dans
# outils/inventaire_release/inventaire.json, ou si une ligne a perdu son contenu.
# Il s'arrête aussi si un modèle a son « .import » dans le dépôt sans les images que Godot en tire
# (images_des_modeles.py) : chez qui reprend un import déjà fait, ce modèle disparaît du jeu.
#   sh outils/inventaire_release/avant_fusion.sh [arbre]
# [arbre] : l'arbre git de la réunion, à donner quand ce fichier est lancé depuis une copie à blanc,
# hors du dépôt ; sinon HEAD. Les images se lisent dans le dépôt git d'où on le lance.
# Le vérificateur en panne (code 2) : il le dit, et laisse passer.
depot=$(git rev-parse --absolute-git-dir 2>/dev/null)
arbre=$1
racine=$(cd "$(dirname "$0")/../.." && pwd) || exit 0
[ -z "$arbre" ] && [ "$(git rev-parse --show-toplevel 2>/dev/null)" = "$racine" ] && arbre=HEAD
cd "$racine" || exit 0
timeout 60 python3 -I outils/inventaire_release/verifier.py --contenu
code=$?
if [ "$code" -eq 1 ]; then
	echo "avant_fusion : ARRÊT — un contenu sans ligne dans l'inventaire (voir plus haut). Ajoute sa ligne, puis relance."
	exit 1
fi
if [ "$code" -ne 0 ]; then
	echo "avant_fusion : le vérificateur est en panne (code $code) : la fusion passe, à signaler."
fi
if [ -z "$depot" ] || [ -z "$arbre" ]; then
	echo "avant_fusion : images des modèles PAS VÉRIFIÉES, il manque l'arbre de la réunion : avant_fusion.sh <arbre>"
	exit 0
fi
GIT_DIR=$depot timeout 60 python3 -I outils/inventaire_release/images_des_modeles.py "$arbre"
code=$?
if [ "$code" -eq 1 ]; then
	echo "avant_fusion : ARRÊT — un modèle sans ses images. Ajoute au dépôt les images que Godot a écrites à côté de lui (et leur « .import »), puis relance."
	exit 1
fi
if [ "$code" -ne 0 ]; then
	echo "avant_fusion : images des modèles illisibles (code $code) : la fusion passe, à signaler."
fi
exit 0
