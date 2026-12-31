#!/bin/sh
# Joué sur nebula. Le héros épique joue l’histoire à l’arbalète, sans aide. Quand il cale à une quête, il repart de la suivante par « /histoire N » (seule commande, déclarée ici) :
# il cherche les pannes de chemin, de dialogue et d'étape. Il ne prouve jamais « l'histoire se finit ».
export XDG_DATA_HOME=/tmp/donnees-eclaireur; mkdir -p $XDG_DATA_HOME eclaireur
G="godot --headless --path ."
preparer(){ rm -f outils/eclaireur/depart.json; timeout 900 $G -s res://outils/eclaireur/preparer.gd -- quete=$1 > eclaireur/preparer$1.txt 2>&1; echo "ÉCLAIREUR | préparation quête $1 : code $?"
  grep -E '^\[éclaireur|^\[ECHEC|SCRIPT ERROR' eclaireur/preparer$1.txt | head -5; [ -s outils/eclaireur/depart.json ] || { tail -15 eclaireur/preparer$1.txt; return 1; }; }
n=${1:-1}; commit=$2; tour=0
while [ "$n" -le 18 ] && [ $tour -lt 20 ]; do tour=$((tour+1)); j=eclaireur/tour$tour-q$n.txt
  preparer $n || { echo "ÉCLAIREUR | ARRÊT | partie de la quête $n pas fabriquée"; n=$((n+1)); continue; }
  setsid $G -s res://outils/pilote_alpha.gd -- acc=1 traversee=arbalete commit=$commit partie=res://outils/eclaireur/depart.json journal=res://eclaireur/tour$tour-journal.txt table=res://eclaireur/tour$tour-table.md > $j 2>&1 & g=$!
  lu=0; fige=0; h=""; while kill -0 $g 2>/dev/null; do sleep 5; x=$(tail -c 6000 eclaireur/tour$tour-journal.txt 2>/dev/null | grep -aoE '^\[[0-9]+:[0-9]+' | tail -1);  # le journal, pas l'écran
    if [ "$x" = "$h" ]; then fige=$((fige+1)); else fige=0; h=$x; fi
    t=$(grep -aE '^\[[0-9]+:[0-9]+.*pilote : (étape|quête|bloqué|fuite|MORT)' $j | wc -l); [ "$t" -gt $lu ] && { grep -aE '^\[[0-9]+:[0-9]+.*pilote : (étape|quête|bloqué|fuite|MORT)' $j | tail -n +$((lu+1)) | cut -c1-200; lu=$t; }
    if [ $fige -ge 60 ] || [ $(stat -c %s $j) -gt 150000000 ]; then echo "ÉCLAIREUR | ARRÊT | quête $n | l'outil ne joue plus à $h"; tail -c 20000 $j > $j.fin; kill -KILL -$g 2>/dev/null; sleep 2; mv $j.fin $j; fi
    if grep -aqE 'pilote : MORT n° 1 ' $j; then sleep 3; kill -KILL -$g 2>/dev/null; grep -aE 'pilote : MORT n° 1 ' $j | head -1 | cut -c1-300 | sed 's/^/ÉCLAIREUR | /'; m=$(grep -aoE 'MORT n° 1 \| quête [0-9]+' $j | head -1 | grep -oE '[0-9]+$' | sed 's/^0*//'); echo "arrêtée à la quête ${m:-$n}" >> $j; fi
  done; wait $g 2>/dev/null
  grep -aE '^TRAVERSEE|ARRÊT|CHAÎNE' $j | sed 's/^/ÉCLAIREUR | /'
  q=$(grep -aoE 'arrêtée à la quête [0-9]+' $j | tail -1 | grep -oE '[0-9]+' | sed 's/^0*//')
  if [ -z "$q" ]; then grep -aqE 'TRAVERSEE \|.*\| *18_[^|]*\| *réussie' $j && { echo "ÉCLAIREUR | FIN DE L'HISTOIRE"; break; }; q=$n; echo "ÉCLAIREUR | arrêt sans quête nommée, compté pour la $q"; fi
  [ "$q" -lt "$n" ] && q=$n; n=$((q+1))
done
tar cf sortie.tar eclaireur
