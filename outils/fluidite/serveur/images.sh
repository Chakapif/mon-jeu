#!/bin/bash
# images.sh <sortie> : sur chantier-textures-compressees, l'écart de chaque image, puis quatorze modèles de près.
set -u
S="$1"; mkdir -p "$S"
timeout 1500 godot --headless --path . -s res://scripts/test_images_comprimees.gd 2>&1 | tail -15
timeout 1500 godot --headless --path . -s res://outils/matieres/comparer_compression.gd -- "$S/ecarts.tsv" 2>&1 | grep -aE "REGARDER|COMPARE|SCRIPT ERROR"
timeout 2400 godot --path . --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/matieres/photo_compression.gd -- "$S/photos" \
	assets/lieux/eglise_noire/eglise.glb assets/portes/porte_de_guerre.glb assets/chateau_nord/objets/enclume.glb assets/chateau_nord/objets/meule.glb \
	assets/metiers/enclume.glb assets/gare/tonneaux.glb assets/navire_fantome/navire.glb assets/osric/osric.glb \
	assets/lieux/village_abandonne/duppel_17.glb assets/lieux/pont_du_grand_chemin/pont_entier.glb assets/creatures/benkei/benkei.glb \
	assets/mondes_modeles/statue_gothique.glb assets/boss_final/kraken/tentacule.glb assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb \
	2>&1 | grep -aE "PHOTO|SCRIPT ERROR|Parse"
echo TOUT
