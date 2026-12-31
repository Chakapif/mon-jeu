#!/bin/bash
# piloter_paquet.sh <…-linux.zip> <pilote.zip> <res://outils/…/pilote.gd> <dossier du rapport> [arguments du pilote…]
# Un de nos pilotes (« extends SceneTree », d'habitude lancé par « godot -s ») joue le vrai jeu exporté, celui du zip.
# Le pilote reste dehors : pilote.zip ne contient que outils/… ; amorce_pilote.gd l'ajoute au jeu ouvert, sans rien
# remplacer. L'empreinte du programme et du .pck est relevée avant et après : les mêmes que dans le zip, sinon ECHEC.
# DUREE (s, 3600), PARTIE=<fichier.json> (posée en « reprise.json » dans le rapport). Le pilote écrit où on lui dit :
# « RAPPORT/ » dans ses arguments devient le dossier du rapport. Code : celui du pilote ; 97 : amorce refusée.
set -uo pipefail
zip="$(realpath "$1")"; pilote="$(realpath "$2")"; script=$3; rapport="$(mkdir -p "$4" && realpath "$4")"; shift 4
ici="$(cd "$(dirname "$0")" && pwd)"; neuf="$(mktemp -d /tmp/pilote-paquet-XXXXXX)"; trap 'rm -rf "$neuf"' EXIT
mkdir -p "$neuf/maison" "$neuf/jeu"; python3 -I -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$zip" "$neuf/jeu"
exe="$(find "$neuf/jeu" -name '*.x86_64' | head -1)"; dossier="$(dirname "$exe")"; chmod +x "$exe"
empreintes() { ( cd "$dossier" && sha256sum ./*.x86_64 ./*.pck ); }
empreintes > "$rapport/empreintes-avant.txt"
[ -n "${PARTIE:-}" ] && cp "$PARTIE" "$rapport/reprise.json"
printf '[autoload]\n\nAmorcePilote="*%s"\n' "$ici/amorce_pilote.gd" > "$dossier/override.cfg"
args=(); for x in "$@"; do args+=("${x//RAPPORT\//$rapport/}"); done
( cd "$dossier" && exec timeout --kill-after=10 "${DUREE:-3600}" env -i HOME="$neuf/maison" PATH=/usr/bin:/bin LANG=fr_FR.UTF-8 XDG_RUNTIME_DIR=/tmp \
	"$exe" --headless --audio-driver Dummy ${GODOT_PLUS:-} -- --amorce-zip="$pilote" --amorce-script="$script" "${args[@]}" ) > "$rapport/pilote.txt" 2>&1; c=$?
rm -f "$dossier/override.cfg"; empreintes > "$rapport/empreintes-apres.txt"
cp -r "$neuf/maison/.local/share" "$rapport/parties" 2>/dev/null
grep -a "AMORCE" "$rapport/pilote.txt"
if cmp -s "$rapport/empreintes-avant.txt" "$rapport/empreintes-apres.txt"; then echo "OK le jeu joué est celui du zip : $(tr '\n' ' ' < "$rapport/empreintes-avant.txt")"; else echo "ECHEC : les fichiers du jeu ont changé"; c=98; fi
echo "zip : $(sha256sum < "$zip" | cut -c1-64) ; code $c, $(grep -acE 'SCRIPT ERROR|Invalid call' "$rapport/pilote.txt") erreur(s) de script"
exit $c
