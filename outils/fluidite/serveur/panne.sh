#!/bin/bash
# panne.sh <outils> <sortie> [avant] : premier lancement (dossier vide), deuxième lancement à part (même dossier), puis préparation cassée exprès (dossier vide)
O=$1; S=$2; mkdir -p outils/fluidite "$S"; cp "$O"/chargement.gd outils/fluidite/
une() { export XDG_DATA_HOME=$PWD/donnees-$2; mkdir -p "$XDG_DATA_HOME"; echo "== $1"
	timeout 1500 godot --path . --resolution ${TAILLE:-320x180} --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/chargement.gd -- "$PWD/$S/$1" --debug > "$S/$1.txt" 2>&1; echo "code $?"
	grep -aE "^CHARGE|SCRIPT ERROR|Parse Error|ABANDONN|\[matieres\]" "$S/$1.txt" | cut -c1-260; }
une premier a; une deuxieme a
[ "${3:-}" = avant ] && exit 0
# La panne : une vraie erreur de script au milieu de la préparation, comme un objet disparu.
sed -i 's/^\t\timages += 1$/&\n\t\tif fait >= 20:\n\t\t\tvar rien: Node = null\n\t\t\trien.queue_free()/' scripts/prechauffage_matieres.gd; grep -c "fait >= 20" scripts/prechauffage_matieres.gd
une panne b
