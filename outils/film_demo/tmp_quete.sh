# [FACON=epee] tmp_quete.sh <num> <partie> : la quête jouée sans image, avec l'inventaire de ce qui se charge
export XDG_DATA_HOME=/tmp/donnees-clip; mkdir -p $XDG_DATA_HOME
timeout ${LIMITE:-2000} godot --verbose --headless --path . --fixed-fps 60 -s res://outils/film_demo/film_quete.gd -- acc=1 traversee=${FACON:-arbalete} etapes=toutes joueurs=1 partie=res://alpha_reprise/$2.json reprise=film jusqu_a=$1 journal=user://pilote.txt table=user://table.md titre=Quête_$1 > verb.txt 2>&1; echo "code $?"
grep -aE "^FILM|^GARDE|SCRIPT ERROR|^\[(OK|ECHEC)|^MOMENT|^GARDER|^SAUT|^ETAPE|^CHA|^TUE|^COUP|^PLAN|pilote : |film :|^=== |ARR" verb.txt | uniq -c | cut -c1-190 | head -600; python3 -I outils/film_demo/tmp_manque.py
