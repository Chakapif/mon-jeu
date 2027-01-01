#!/bin/bash
# exporte.sh <sortie> <dossier « avant »> : la version Linux des joueurs, avec puis sans le changement, jouée comme eux : premier lancement, puis un second.
S=$1; A=$2; mkdir -p "$S"; export MODELES_EXPORT=$(ls "$BANQUE"/*/Godot_v4.8-stable_export_templates.tpz | head -1)
( while sleep 120; do echo "... $(date +%T)"; done ) & b=$!; trap 'kill $b 2>/dev/null' EXIT
sed -e 's/^lancer cartes.*/c3=0/' -e 's/^lancer avancee .*/c4=0/' -e 's/^lancer avancee-relue .*/c5=0/' \
	-e 's/^rm -f "\$dossier\/override.cfg"$/&; grep -rhaE "matières préparées|PRÉPARATION|écran de chargement : (Prépar|Premier)" "$neuf" --include="*.log" | cut -c1-260 | sed "s,^,JOURNAL ,"/' outils/livraison/essayer_paquet.sh > outils/livraison/essayer_court.sh
faire() { # faire <apres|avant>
	mkdir -p "z-$1" "$S/$1"; echo "== $1"
	python3 -I outils/livraison/fabriquer.py linux "z-$1" --version "essai-$1" --liste "$2" --sans-essai > "$S/$1/fabriquer.txt" 2>&1; echo "fabriquer : code $?"; tail -2 "$S/$1/fabriquer.txt"
	Z=$(find "z-$1" -name "*-linux.zip" | head -1); [ -n "$Z" ] || { echo "ECHEC : pas de zip"; return; }; ls -l "$Z"
	bash outils/livraison/essayer_court.sh "$Z" "$S/$1" 2>&1 | grep -vE "^\s*$" | cut -c1-300; echo "essai $1 : code ${PIPESTATUS[0]}"; rm -rf "z-$1"
}
faire apres "$A/fichiers.txt"
cp -r "$A"/scripts/. scripts/; rm -f scripts/prechauffage_matieres.gd* scripts/test_prechauffage_matieres.gd*; grep -v "prechauffage_matieres" "$A/fichiers.txt" > avant.txt
faire avant "$PWD/avant.txt"
