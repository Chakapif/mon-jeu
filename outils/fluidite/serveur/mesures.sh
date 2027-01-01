#!/bin/bash
# mesures.sh <dossier des outils> <sortie> <base|jolt> : joué par nebula, dans une copie du jeu. Tout l'un après l'autre, trois fois.
set -u
O="$1"; S="$2"; mkdir -p outils/fluidite "$S"; cp "$O"/* outils/fluidite/
charge() { echo "CHARGE $(date +%T) $(cut -d' ' -f1-3 /proc/loadavg)" | tee -a "$S/charge.txt"; }
moteur() { sed -i '/^3d\/physics_engine=/d' project.godot; [ "$1" = ancien ] || sed -i 's/^\[physics\]$/[physics]\n\n3d\/physics_engine="Jolt Physics"/' project.godot; }
G="timeout 1500 godot --headless --fixed-fps 60 --path ."
F='^RES|^COUT|^PAS|^MOTEUR|^ALLURE|^COEURS|^  [0-9]|SCRIPT ERROR|Parse Error'
if [ "$3" = base ]; then
	moteur ancien
	for t in 1 2 3; do for e in siege cour lande; do
		charge
		timeout 900 python3 -I outils/fluidite/coeurs.py $e 20 2>&1 | grep -aE "$F" | tee "$S/coeurs-$e-$t.txt"
		$G -s res://outils/fluidite/partie.gd -- $e 15 sans 2>&1 | grep -aE "$F" | tee "$S/partie-$e-$t.txt"
		bash outils/fluidite/profil.sh $e 60 "$S/profil-$e-$t.txt"
	done; done
	for e in siege cour lande; do echo "== profil $e"; python3 -I outils/fluidite/lire_profil.py "$S"/profil-$e-[123].txt | tee "$S/profil-$e.txt"; gzip -f "$S"/profil-$e-[123].txt; done
else
	for t in 1 2 3; do for m in ancien jolt; do
		moteur $m; charge
		$G -s res://outils/fluidite/pas_au_sol.gd 2>&1 | grep -aE "$F" | tee "$S/pas-$m-$t.txt"
		$G -s res://outils/fluidite/partie.gd -- siege 20 2>&1 | grep -aE "$F" | tee "$S/siege-$m-$t.txt"
		$G -s res://outils/fluidite/partie.gd -- cour 20 2>&1 | grep -aE "$F" | tee "$S/cour-$m-$t.txt"
		$G -s res://outils/fluidite/allure.gd -- "$S/allure-$m-$t.json" 2>&1 | grep -aE "$F"
	done; done
	echo "== l'ancien moteur contre lui-même : ce que l'outil trouve quand rien ne change"
	python3 -I outils/fluidite/comparer_allure.py "$S/allure-ancien-1.json" "$S/allure-ancien-2.json" | tee "$S/allure-temoin.txt"
	echo "== l'ancien moteur contre Jolt"
	python3 -I outils/fluidite/comparer_allure.py "$S/allure-ancien-1.json" "$S/allure-jolt-1.json" | tee "$S/allure.txt"
fi
charge; echo TOUT
