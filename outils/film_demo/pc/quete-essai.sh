#!/bin/bash
# quete-essai.sh <num> <partie> [dossier] : la quête jouée sur nebula, sans image ; sortie dans retour/<dossier>/sortie.txt, et manque.tar.gz
T=~/.local/share/mon-jeu-tools; S=~/.cache/mon-jeu-tests/clips-pc; d=${3:-quete-$1-v2}; cd $S/wt; mkdir -p $S/retour/$d; rm -rf $S/retour/$d/x
timeout 300 $T/nebula --nom clips-pc --detache --fils 3 --memoire 9G --duree 1500 . -- env FACON=${FACON:-arbalete} bash outils/film_demo/tmp_quete.sh $1 $2 </dev/null > $S/retour/$d/depot.txt 2>&1
n=$(grep -oE '^0[0-9]{5}' $S/retour/$d/depot.txt | tail -1); [ -n "$n" ] || { echo "pas déposé"; tail -5 $S/retour/$d/depot.txt; exit 1; }; echo "quete $1 $n $(date +%H:%M)"
timeout 1700 $T/nebula reprendre $n </dev/null > $S/retour/$d/sortie.txt 2>&1
grep -E "^ *[0-9]+ (ETAPE|MOMENT|TUE|QUETE|SCRIPT|FILM)|film|code " $S/retour/$d/sortie.txt | cut -c1-200 | head -70
[ "${RAPPORTER:-oui}" = oui ] && (flock 9; timeout 500 $T/nebula rapporter $n manque.tar.gz --gros --vers $S/retour/$d </dev/null 2>&1 | tail -1) 9>$S/transfert.verrou; ls -l $S/retour/$d; echo "fini $(date +%H:%M)"
