# essai-a-sec.sh : joue seulement les scripts qui posent les lieux, sans ouvrir le jeu
O=$(cd "$(dirname "$0")"; pwd); cp -r "$O/lieux/." "$O/grotte/." .
python3 "$O/poser-lieux.py" && python3 "$O/poser-grotte.py"; echo "FIN $?"
