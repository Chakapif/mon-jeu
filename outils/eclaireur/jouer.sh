#!/bin/sh
# Joué sur nebula. Le héros épique joue l'histoire à l'épée, sans aide. Quand il cale à une quête, il repart de la suivante par « /histoire N » (seule commande, déclarée ici) :
# il cherche les pannes de chemin, de dialogue et d'étape. Il ne prouve jamais « l'histoire se finit ».
export XDG_DATA_HOME=/tmp/donnees-eclaireur; mkdir -p $XDG_DATA_HOME eclaireur
G="godot --headless --path ."
timeout 900 $G -s res://outils/eclaireur/preparer.gd > eclaireur/preparer.txt 2>&1; echo "ÉCLAIREUR | préparation : code $?"
grep -E '^\[|talents|SCRIPT ERROR' eclaireur/preparer.txt | head; [ -s outils/eclaireur/depart.json ] || { tail -15 eclaireur/preparer.txt; exit 1; }
n=${1:-1}; commit=$2; tour=0
while [ "$n" -le 18 ] && [ $tour -lt 20 ]; do tour=$((tour+1)); j=eclaireur/tour$tour-q$n.txt
  d=""; [ "$n" -gt 1 ] && d="depuis=$n" && echo "ÉCLAIREUR | COMMANDE /histoire $n : saut déclaré, la quête d'avant a calé"
  $G -s res://outils/pilote_alpha.gd -- acc=1 traversee=epee commit=$commit partie=res://outils/eclaireur/depart.json journal=res://eclaireur/tour$tour-journal.txt table=res://eclaireur/tour$tour-table.md $d 2>&1 | tee $j; 
  grep -aE '^TRAVERSEE|ARRÊT|CHAÎNE' $j | sed 's/^/ÉCLAIREUR | /'
  q=$(grep -aoE 'arrêtée à la quête [0-9]+' $j | tail -1 | grep -oE '[0-9]+' | sed 's/^0*//')
  if [ -z "$q" ]; then grep -aqE 'TRAVERSEE \|.*\| *18_[^|]*\| *réussie' $j && { echo "ÉCLAIREUR | FIN DE L'HISTOIRE"; break; }; q=$n; echo "ÉCLAIREUR | arrêt sans quête nommée, compté pour la $q"; fi
  [ "$q" -lt "$n" ] && q=$n; n=$((q+1))
done
tar cf sortie.tar eclaireur
