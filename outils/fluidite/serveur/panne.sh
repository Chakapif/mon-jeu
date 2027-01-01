#!/bin/bash
# panne.sh <outils> <sortie> : le premier lancement normal, puis avec une préparation cassée exprès après vingt matières
O=$1; S=$2; mkdir -p outils/fluidite "$S"; cp "$O"/chargement.gd outils/fluidite/
une() { export XDG_DATA_HOME=$PWD/donnees-$1; mkdir -p "$XDG_DATA_HOME"; echo "== $1"
	timeout 1500 godot --path . --resolution 1280x720 --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/chargement.gd -- "$PWD/$S/$1" --debug > "$S/$1.txt" 2>&1; echo "code $?"
	grep -aE "^CHARGE|SCRIPT ERROR|ABANDONN|matières préparées" "$S/$1.txt" | cut -c1-250; }
une normal
# La panne : une vraie erreur de script au milieu de la préparation, comme un objet disparu.
sed -i 's/^\t\tvar depart := Time.get_ticks_msec()$/&\n\t\tif faites >= 20:\n\t\t\tvar rien: Node = null\n\t\t\trien.queue_free()/' scripts/prechauffage_matieres.gd; grep -n -A3 "faites >= 20" scripts/prechauffage_matieres.gd
rm -rf donnees-panne; une panne
cd "$S"; montage normal/chargement-0[0-9].jpg normal/jeu.jpg -tile 3x -geometry 480x270+3+3 normal.jpg; montage panne/*.jpg -tile 3x -geometry 480x270+3+3 panne.jpg; ls -l *.jpg
