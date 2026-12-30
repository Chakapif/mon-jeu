#!/bin/bash
# relance_reelle.sh <dossier> : la vraie relance, avec une fenêtre. Le jeu est lancé comme F5
# (aucun rendu nommé : Forward+) et demande la carte d'essai ; il doit se relancer une fois en
# gl_compatibility et l'ouvrir. Un écran virtuel à nous, pour que le jeu relancé l'ait encore.
# Écrit dans <dossier> : sortie.txt (les deux jeux), journal-*.log (leurs journaux de partie).
D=${1:?dossier}; mkdir -p "$D"; D=$(cd "$D" && pwd)
N=$((90 + RANDOM % 400))
Xvfb ":$N" -screen 0 1280x720x24 +extension GLX -nolisten tcp >/dev/null 2>&1 & X=$!
sleep 2; export DISPLAY=":$N"
export XDG_DATA_HOME=$(mktemp -d /tmp/donnees-XXXXXX)
# Le joueur a déjà répondu « Relancer avec le bon rendu » (sans cela, la question attendrait un clic).
U="$XDG_DATA_HOME/godot/app_userdata/Mon Jeu 3D"; mkdir -p "$U"; printf '[rendu]\n\nchoix="relancer"\n' > "$U/rendu.cfg"
echo "RELANCE départ $(date +%T), écran $DISPLAY"
RENDU=aucun MON_JEU_RELANCE=oui bash outils/serveur/cote-serveur/dans-cage/godot-tour --path . --audio-driver Dummy --quit-after 300 \
	-- --carte=essai > "$D/sortie.txt" 2>&1
echo "RELANCE premier jeu fini, code $? $(date +%T)"
sleep 3
for i in $(seq 1 900); do pgrep -f "rendu-relance=" >/dev/null || break; sleep 1; done
echo "RELANCE jeu relancé $(pgrep -f 'rendu-relance=' >/dev/null && echo 'TOUJOURS LÀ, arrêté' || echo fini) $(date +%T)"
pkill -f "rendu-relance=" 2>/dev/null
n=0; while IFS= read -r f; do n=$((n+1)); cp "$f" "$D/journal-$n.log"; done < <(find "$XDG_DATA_HOME" -name "partie_*.log" | sort)
echo "RELANCE $n journal(aux) de partie"
grep -hE "\[rendu\]|Méthode de rendu|SCRIPT ERROR|godot-tour" "$D/sortie.txt" "$D"/journal-*.log | cut -c1-600
kill $X 2>/dev/null
