#!/bin/sh
# Cuisson d'une bête par morceaux, un Blender à la fois ; chaque étape enregistre son résultat (sortie/morceaux/).
#   sh cuire_par_morceaux.sh <bete> <finesse> <dossier de travail>
# Puis : python3 outils/dragons/resculpter.py <dossier>/sortie/<bete>.glb <sortie.glb>
set -e
ICI=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$3"
cd "$3"
etape() {
	debut=$(date +%s)
	python3 -I "$ICI/fabrique.py" "$@" 2>&1 | grep -v "Deprecat\|use_nodes\|^ *$\|^Fra\|system.path"
	echo "== $2 $4 : $(( $(date +%s) - debut )) s"
}
etape "$1" preparer "$2"
for m in tete cou corps pattes queue; do
	etape "$1" cuire "$2" "$m"
done
etape "$1" achever "$2"
