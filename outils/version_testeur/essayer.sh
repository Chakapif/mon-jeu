#!/usr/bin/env bash
# Sur le serveur, un jeu à la fois : « complet », ou le nom d'un chapitre pas encore prêt. Garde le pire code.
ici=$PWD; pire=0
for n in "$@"; do
  a=(); [ $n = complet ] || a=(-- --chapitre=$n)
  mkdir -p "$ici/maison-$n"; d=$(date +%s)
  HOME="$ici/maison-$n" XDG_DATA_HOME="$ici/maison-$n" timeout 700 godot --headless --fixed-fps 60 --path . -s res://scripts/test_decouverte.gd "${a[@]}" > essai-$n.txt 2>&1; c=$?
  [ $c = 0 ] || pire=1
  echo "######## $n, code $c, $(( $(date +%s) - d )) s"
  grep -E 'ECHEC|SCRIPT ERROR|Parse Error|échec\(s\)|mémoire|esquive|mise_a_mort|vague|couvre' essai-$n.txt | uniq -c | tail -40
  [ $n = complet ] || grep -E '^\[OK\]|^  +[a-z]' essai-$n.txt | uniq | tail -25
done; exit $pire
