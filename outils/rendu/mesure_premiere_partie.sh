#!/bin/bash
# =============================================================================
# mesure_premiere_partie.sh — La première partie d'un joueur neuf : ce que coûtent les shaders
# =============================================================================
#   outils/rendu/mesure_premiere_partie.sh <dossier> [godot]
# Lancé depuis la racine du projet, sur l'ordinateur qui a la carte graphique. Le jeu tourne
# deux fois de suite avec un dossier de données NEUF (dans <dossier>/donnees : rien de tes
# parties, de tes réglages ni de ton cache n'est lu ni touché). La première ouverture prépare
# tous les shaders, la seconde les trouve prêts : l'écart est le prix de cette préparation.
# Chaque ligne s'écrit tout de suite dans <dossier>/ouverture_1.txt et ouverture_2.txt ; à la fin,
# <dossier>/cache.txt dit les fichiers du cache des shaders, les plus lourds d'abord.
# Échap arrête une ouverture ; chacune s'arrête seule au plus tard après 7 minutes.
set -u
DOSSIER="${1:?le dossier où écrire la mesure}"
GODOT="${2:-godot}"
mkdir -p "$DOSSIER/donnees"
DOSSIER="$(cd "$DOSSIER" && pwd)"
DONNEES="$DOSSIER/donnees"
if [ -n "$(ls -A "$DONNEES" 2>/dev/null)" ]; then
	echo "mesure : $DONNEES n'est pas vide, choisis un dossier neuf" >&2
	exit 2
fi
# Linux : XDG_* ; Windows (Git Bash) : APPDATA et LOCALAPPDATA. Godot y range user:// et ses caches.
export XDG_DATA_HOME="$DONNEES/data" XDG_CACHE_HOME="$DONNEES/cache" XDG_CONFIG_HOME="$DONNEES/config"
export APPDATA="$DONNEES/appdata" LOCALAPPDATA="$DONNEES/localappdata"
export MON_JEU_RELANCE=non
mkdir -p "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_CONFIG_HOME" "$APPDATA" "$LOCALAPPDATA"
for rang in 1 2; do
	echo "=== ouverture $rang"
	timeout 480 "$GODOT" --path . --rendering-method gl_compatibility \
		-s res://outils/rendu/mesure_premiere_partie.gd -- "$DOSSIER" "$rang" 2>&1 | grep -E "^MESURE|SCRIPT ERROR"
done
{
	echo "Cache des shaders (dossiers nommés shader_cache sous $DONNEES) :"
	find "$DONNEES" -type d -name "shader_cache" | while read -r c; do
		echo "$c : $(find "$c" -type f | wc -l) fichiers, $(du -sh "$c" | cut -f1)"
		echo "par sous-dossier :"
		find "$c" -mindepth 1 -maxdepth 1 -type d | while read -r s; do
			echo "  $(basename "$s") : $(find "$s" -type f | wc -l) fichiers, $(du -sh "$s" | cut -f1)"
		done
		echo "les 30 plus lourds :"
		find "$c" -type f -printf "%s %P\n" 2>/dev/null | sort -rn | head -30 | awk '{printf "  %.1f Mo %s\n", $1/1048576, $2}'
	done
} | tee "$DOSSIER/cache.txt"
grep -h "RÉSUMÉ" "$DOSSIER"/ouverture_*.txt
