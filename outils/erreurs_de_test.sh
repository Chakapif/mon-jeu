#!/usr/bin/env bash
# =============================================================================
# outils/erreurs_de_test.sh — les erreurs qu'un test vert cache dans son journal
#
# Usage :
#   outils/erreurs_de_test.sh scripts/test_x.gd journal.log
#
# Le moteur écrit « ERROR: … » et continue : le test peut finir vert alors que le jeu
# n'a pas fait ce qu'on lui demandait (une animation refusée, par exemple).
#
# La règle : toute ligne ERROR: ou SCRIPT ERROR: rend le test rouge, sauf celles que
# décrit outils/erreurs_permises.txt. Une SCRIPT ERROR: n'a jamais d'exception.
# Les WARNING: ne comptent pas.
#
# Codes de sortie : 0 rien d'imprévu, 1 erreur imprévue, 2 mauvais usage.
# =============================================================================
set -uo pipefail

[[ $# -eq 2 && -r "$2" ]] || { echo "Usage : outils/erreurs_de_test.sh <test.gd> <journal>" >&2; exit 2; }
PERMISES="$(dirname "${BASH_SOURCE[0]}")/erreurs_permises.txt"
[[ -r "$PERMISES" ]] || { echo "Fichier absent : $PERMISES" >&2; exit 2; }

sed -E 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$2" | LC_ALL=C awk -v test="$(basename "$1" .gd)" -v permises="$PERMISES" '
	BEGIN {
		while ((getline ligne < permises) > 0) {
			if (ligne ~ /^[ \t]*(#|$)/) continue
			if (split(ligne, c, / +\| +/) != 4 || c[1] !~ /^(voulue|bruit|connue)$/) {
				print "erreurs_permises.txt, ligne illisible : " ligne; mauvais = 1; exit
			}
			if (c[2] != "*" && index(" " c[2] " ", " " test " ") == 0) continue
			n++; sorte[n] = c[1]; motif[n] = c[3]; raison[n] = c[4]
		}
	}
	# Une erreur et les lignes en retrait qui la suivent : où elle est née, et par quel script.
	function juger(    i, cle) {
		if (bloc == "") return
		cle = titre (ou == "" ? "" : "  <- " ou)
		gsub(/-?[0-9]+\.[0-9]+/, "N", cle)
		gsub(/#-?[0-9]+/, "#N", cle)
		if (titre !~ /SCRIPT ERROR:/)
			for (i = 1; i <= n; i++)
				if (bloc ~ motif[i]) {
					if (sorte[i] == "connue") connues[raison[i] "  <- " ou]++
					bloc = ""
					return
				}
		imprevues[cle]++
		total++
		bloc = ""
	}
	/^[ \t]*(USER |SHADER )?ERROR:|SCRIPT ERROR:/ {
		juger()
		sub(/^[ \t]+/, "")
		titre = bloc = $0
		ou = ""
		next
	}
	bloc != "" && /^[ \t]+[^ \t]/ {
		sub(/^[ \t]+/, "")
		bloc = bloc " " $0
		if (ou == "" && /^\[0\] /) ou = substr($0, 5)
		next
	}
	{ juger() }
	END {
		if (mauvais) exit 2
		juger()
		for (cle in connues) print "défaut connu, à corriger, " connues[cle] " fois : " cle
		for (cle in imprevues) print "erreur imprévue, " imprevues[cle] " fois : " cle
		exit total > 0
	}'
