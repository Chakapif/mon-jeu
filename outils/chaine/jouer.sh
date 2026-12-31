#!/bin/sh
# Joué sur nebula. LA CHAÎNE : l'histoire à l'arbalète, sans commande ni aide, sur une seule version. À chaque mort ou arrêt, le pilote repart de sa dernière partie
# enregistrée après une quête finie. Elle prouve que rien ne bloque l'histoire ; elle ne prouve pas qu'on peut la gagner d'une traite.
# usage : chaine.sh <commit> <reprises au plus par quête>
commit=$1; max=${2:-6}; export XDG_DATA_HOME=/tmp/donnees-chaine; mkdir -p $XDG_DATA_HOME chaine/parties
der=""; [ -s alpha_reprise/partie.json ] && { cp alpha_reprise/partie.json chaine/parties/depart.json; der=chaine/parties/depart.json; }
essai=0; suite=0; avant=""
while [ $essai -lt 80 ]; do essai=$((essai+1)); j=chaine/essai$essai.txt; p=""; rm -rf chaine/alpha_parties
  [ -n "$der" ] && { cp "$der" chaine/reprise.json; p="partie=res://chaine/reprise.json reprise=chaine"; }
  echo "CHAÎNE | essai $essai | $commit | depuis ${der:-une partie neuve}"
  setsid godot --headless --path . -s res://outils/pilote_alpha.gd -- acc=1 traversee=arbalete commit=$commit journal=res://chaine/journal$essai.txt table=res://chaine/table$essai.md $p > $j 2>&1 & g=$!
  lu=0; fige=0; h=""; while kill -0 $g 2>/dev/null; do sleep 5; n=$(tail -c 6000 chaine/journal$essai.txt 2>/dev/null | grep -aoE "^\[[0-9]+:[0-9]+" | tail -1);  # le journal, pas l'écran : un long repos n'écrit rien à l'écran
    if [ "$n" = "$h" ]; then fige=$((fige+1)); else fige=0; h=$n; fi
    if [ $fige -ge 60 ] || [ $(stat -c %s $j) -gt 150000000 ]; then echo "CHAÎNE | ARRÊT | l'outil ne joue plus à $h : $(grep -a "pilote : " $j | tail -c 400 | tail -1 | cut -c1-250)"; tail -c 20000 $j > $j.fin; kill -KILL -$g 2>/dev/null; sleep 2; mv $j.fin $j; fi; t=$(grep -aE '^\[[0-9]+:[0-9]+.*pilote : (étape|quête|bloqué|partie gardée|fuite)' $j | wc -l); [ "$t" -gt $lu ] && { grep -aE '^\[[0-9]+:[0-9]+.*pilote : (étape|quête|bloqué|partie gardée|fuite)' $j | tail -n +$((lu+1)) | cut -c1-200; lu=$t; }; if grep -aqE 'pilote : MORT n° 1 ' $j; then sleep 3; kill -TERM -$g 2>/dev/null; sleep 5; kill -KILL -$g 2>/dev/null; fi; done; wait $g 2>/dev/null
  grep -aE '^TRAVERSEE|pilote : MORT|TRAVERSÉE ARRÊTÉE|TOURNE EN ROND|SCRIPT ERROR|signal 11' $j | cut -c1-420 | sed 's/^/CHAÎNE | /'
  neuf=$(ls -t chaine/alpha_parties/apres_*_*.json 2>/dev/null | head -1)
  if [ -n "$neuf" ]; then for f in chaine/alpha_parties/*.json; do cp "$f" chaine/parties/; done; der=chaine/parties/$(basename "$neuf"); suite=0; else suite=$((suite+1)); fi
  tar cf sortie.tar chaine 2>/dev/null
  case "$der" in *apres_18_*) echo "CHAÎNE | FIN DE L'HISTOIRE | $commit | $essai essais"; exit 0;; esac
  [ $suite -ge $max ] && { echo "CHAÎNE | ARRÊT | $max essais de suite sans finir la quête d'après ${der:-le départ} | jeu ou outil à trancher"; exit 1; }
done; exit 1
