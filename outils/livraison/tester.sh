#!/bin/bash
# tester.sh <test> <fichier> : un test (jeu-test), arrêté à la première faute de script ou s'il ne dit rien
# pendant 3 minutes ; code du test, ou 98 (faute de script), 97 (muet). Rien ne reste ouvert.
t="$1"; f="$2"; : > "$f"
jeu-test "scripts/$t.gd" > "$f" 2>&1 & p=$!
trap 'pkill -P $p 2>/dev/null; kill $p 2>/dev/null' EXIT
derniere=$(date +%s); taille=0
while kill -0 $p 2>/dev/null; do
	sleep 2
	if grep -qE "SCRIPT ERROR|Parse Error" "$f"; then echo "tester.sh : faute de script, arrêt" >> "$f"; pkill -P $p; kill $p; wait $p 2>/dev/null; exit 98; fi
	n=$(stat -c %s "$f"); [ "$n" != "$taille" ] && { taille=$n; derniere=$(date +%s); }
	[ $(( $(date +%s) - derniere )) -gt 180 ] && { echo "tester.sh : muet depuis 3 min, arrêt" >> "$f"; pkill -P $p; kill $p; wait $p 2>/dev/null; exit 97; }
done
wait $p
