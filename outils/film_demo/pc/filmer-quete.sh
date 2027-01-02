#!/bin/bash
# filmer-quete.sh <num> <partie> <titre_avec_des_soulignés> : la quête jouée par le pilote, filmée sur le PC (bureau caché, sans son)
t0=$(date +%s); cd ~/.cache/mon-jeu-tests/clips-pc; df -BM /mnt/c | tail -1
[ "$(df -BM --output=avail /mnt/c | tail -1 | tr -dc 0-9)" -ge 13000 ] || { echo "REFUS : moins de 13 Go libres sur C:"; exit 4; }
FILM_IPS=60 FILM_ARGS="acc=1 traversee=${FACON:-arbalete} etapes=toutes joueurs=1 partie=res://alpha_reprise/$2.json reprise=film jusqu_a=$1 journal=user://pilote.txt table=user://table.md titre=$3" \
FILM_COPIE=quete FILM_GARDER_BRUT=1 FILM_FORMAT=ogv FILM_DUREE_MAX=${DUREE_MAX:-1500} FILM_VERIF=non FILM_IMPORTS=non FILM_PRESET=ultrafast ~/.local/share/mon-jeu-tools/filmer $PWD/film quete
echo "code $? ; total $(( $(date +%s) - t0 )) s"; df -BM /mnt/c | tail -1
