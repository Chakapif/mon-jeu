#!/bin/bash
# assembler_pilote.sh <sortie.zip> <branche de l'outil> [branches des modules de combat…] : le pilote seul, pour piloter_paquet.sh.
# Chaque fichier vient de la branche qui l'a changé en dernier (comme essai-cible.sh) ; des modules, seulement outils/pilote_combats/.
# À lancer dans une copie du dépôt, après « git fetch ». Écrit <sortie.zip>.origine.txt : le commit de chaque fichier.
set -euo pipefail
sortie="$(realpath "$1")"; outil=$2; shift 2; t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
for b in "$outil" "$@"; do
	git ls-tree -r --name-only "$b" outils | grep -E '^outils/pilote_(alpha|choses|combats/)' | grep -E '\.(gd|json)$' | { [ "$b" = "$outil" ] && cat || grep '^outils/pilote_combats/'; } | while read -r f; do
		echo "$(git log -1 --format='%at %h' "$b" -- "$f") $b $f"; done
done | sort -k4,4 -k1,1n | awk '{d[$4]=$0} END {for (f in d) print d[f]}' | sort -k4,4 > "$sortie.origine.txt"
while read -r _ _ b f; do mkdir -p "$t/$(dirname "$f")"; git show "$b:$f" > "$t/$f"; done < "$sortie.origine.txt"
rm -f "$sortie"; ( cd "$t" && python3 -I -c "
import os,sys,zipfile
z=zipfile.ZipFile(sys.argv[1],'w',zipfile.ZIP_DEFLATED)
for r,_,fs in sorted(os.walk('outils')):
    for f in sorted(fs): z.write(os.path.join(r,f))" "$sortie" )
echo "$(wc -l < "$sortie.origine.txt") fichiers, sha256 $(sha256sum < "$sortie" | cut -c1-64)"
