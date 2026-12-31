#!/bin/bash
# essai_serveur.sh <dossier> : le banc d'image sur le serveur, en petite image, pour prouver qu'il va au
# bout, éteint et rallume vraiment (les appels de dessin changent), n'écrit aucune sauvegarde et se
# ferme. Les temps n'y valent rien (pas de carte graphique). Écrit dans <dossier> ; le texte lisible
# est montré à la fin.
D=${1:?dossier}; mkdir -p "$D"; D=$(cd "$D" && pwd)
echo "ESSAI banc, commit $(git rev-parse --short HEAD 2>/dev/null), départ $(date +%T)"
DEBUT=$(date +%s)
godot --path . --resolution 640x360 -s res://outils/banc/banc_image.gd -- --nouvelle-partie \
	"--sortie=$D" "--version=$(git rev-parse --short HEAD 2>/dev/null || echo serveur)" --petite --photos --duree-max=1500 \
	> "$D/sortie.txt" 2>&1
rc=$?
echo "ESSAI fin : code $rc, $(( $(date +%s) - DEBUT )) s"
grep -aE "SCRIPT ERROR|ERROR:|BANC (arrêt|résultat)" "$D/sortie.txt" | sort | uniq -c | sort -rn | head -30
pgrep -f "banc_image.gd" >/dev/null && { echo "ESSAI un Godot du banc reste ouvert : arrêté"; pkill -f "banc_image.gd"; }
ls -la "$D"
cat "$D"/banc_*.txt 2>/dev/null || echo "ECHEC : aucun résultat lisible"
exit $rc
