#!/bin/bash
# essayer_noter.sh <…-linux.zip> <Skydown-modeles.pck> <dossier du rapport> : noter des modèles dans le jeu exporté.
# Quatre ouvertures dans une maison neuve : avec le paquet ; parties effacées ; un paquet abîmé ; sans paquet. Puis on
# regarde dans l'archive des testeurs. Voir pilote_noter.gd. Code 0 si tout est OK. Il faut « godot » pour le paquet abîmé.
# Rien n'est effacé en route : ce qui doit disparaître est déplacé dans « ecarte », dans le dossier neuf.
set -uo pipefail
ici="$(cd "$(dirname "$0")" && pwd)"; zip="$(realpath "$1")"; pck="$(realpath "$2")"; rapport="$(mkdir -p "$3" && realpath "$3")"
neuf="$(mktemp -d /tmp/essai-noter-XXXXXX)" || exit 1
trap 'rm -rf "${neuf:?}"' EXIT
mkdir -p "$neuf"/{maison,jeu,modeles_a_noter,livraison,vide,ecarte,casse/m,casse/images}
python3 -I -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$zip" "$neuf/jeu"
dossier="$(ls -d "$neuf"/jeu/*/ | head -1)"; exe="$(ls "$dossier"/*.x86_64 | head -1)"; chmod +x "$exe"; nom="$(basename "$pck")"
cp "$ici/pilote_noter.gd" "$neuf/modeles_a_noter/"; cp "$ici/../livraison/pilote_paquet.gd" "$neuf/livraison/"
printf '[autoload]\n\nPilote="*%s"\n' "$neuf/modeles_a_noter/pilote_noter.gd" > "$dossier/override.cfg"
export MAISON="$neuf/maison"; parties="$MAISON/.local/share/Skydown"; pire=0; : > "$rapport/pilote.txt"
jouer() {
	( cd "$dossier" && timeout --kill-after=10 900 xvfb-run -a -s "-screen 0 1280x720x24 +extension GLX -nolisten tcp" bash -c 'exec env -i HOME="$MAISON" PATH=/usr/bin:/bin \
		LANG=fr_FR.UTF-8 DISPLAY="$DISPLAY" XAUTHORITY="${XAUTHORITY:-}" XDG_RUNTIME_DIR=/tmp LIBGL_ALWAYS_SOFTWARE=1 "$@"' _ "$exe" --audio-driver Dummy -- \
		--noter="$1" --rapport="$rapport/pilote.txt" --photos="$rapport" ) > "$rapport/$1.txt" 2>&1
	local c=$? e; e=$(grep -cE "SCRIPT ERROR|Invalid call" "$rapport/$1.txt"); echo "tour $1 : code $c, $e erreur(s) de script"; [ $c = 0 ] && [ "$e" = 0 ] || pire=1
	grep -E "ERROR:" "$rapport/$1.txt" | sort | uniq -c | sort -rn | head -5
}
cp "$pck" "$dossier/"; jouer un
# Le joueur supprime toutes ses parties.
for f in "$parties"/sauvegarde*; do [ -e "$f" ] && mv "$f" "$neuf/ecarte/"; done
echo "après la suppression des parties, il reste : $(ls "$parties" | tr '\n' ' ')"; jouer deux
# Un paquet abîmé : un modèle absent, un coupé en deux, un bon.
python3 -I "$ici/abimer.py" "$pck" "$neuf/casse"
touch "$neuf/vide/project.godot"; mv "$dossier/$nom" "$neuf/ecarte/"
godot --headless --path "$neuf/vide" -s "$ici/paquet.gd" -- "$neuf/casse" "$dossier/$nom" 2>&1 | tail -1; jouer trois
mv "$dossier/$nom" "$neuf/ecarte/abime.pck"; jouer quatre
cp "$parties/notes_des_modeles.json" "$rapport/"; archive="$(find "$MAISON" -name "*dossier-de-test*.zip" | sort | tail -1)"
if [ -n "$archive" ] && python3 -I -c "import zipfile,sys; sys.exit(zipfile.ZipFile(sys.argv[1]).read('notes_des_modeles.json') != open(sys.argv[2],'rb').read())" "$archive" "$rapport/notes_des_modeles.json"
then echo "OK l'archive contient le fichier des notes, identique : $(basename "$archive")"; else echo "ECHEC l'archive n'a pas les notes ($archive)"; pire=1; fi
cat "$rapport/pilote.txt"; grep -q " ECHEC " "$rapport/pilote.txt" && pire=1
echo "BILAN : $(grep -c " OK " "$rapport/pilote.txt") OK, $(grep -c " ECHEC " "$rapport/pilote.txt") ECHEC, code $pire"; exit $pire
