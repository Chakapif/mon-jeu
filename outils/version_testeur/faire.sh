#!/usr/bin/env bash
# Fabrique la version à donner à un testeur : un dossier compressé, sans installation.
#   outils/version_testeur/faire.sh <modèles d'export .tpz> <sortie.zip>
# À lancer sur une COPIE du projet, déjà importée (serveur) : project.godot y est changé.
# Rien n'est envoyé nulle part. Voir LISEZMOI.md.
set -euo pipefail
modeles="${1:?il manque les modèles de Godot, .tpz}"; sortie="${2:?fichier .zip à écrire}"
SHA512=1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307
ici="$(cd "$(dirname "$0")" && pwd)"; projet="$(cd "$ici/../.." && pwd)"; cd "$projet"
godot="${GODOT_BIN:-godot}"
NOM="Skydown - testeur"
travail="$projet/build/testeur"
[ ! -e "$travail" ] || { echo "ARRÊT : $travail existe déjà ; ce script n'efface rien"; exit 5; }
mkdir -p "$travail/Skydown/Credits" "$travail/linux" "$travail/donnees/godot/export_templates"

echo "$SHA512  $modeles" | sha512sum -c - || { echo "ARRÊT : ces modèles ne sont pas ceux de Godot"; exit 3; }
version="$(unzip -p "$modeles" templates/version.txt | tr -d '\r\n')"
unzip -q -j "$modeles" 'templates/windows_release_x86_64*.exe' templates/linux_release.x86_64 templates/version.txt \
	-d "$travail/donnees/godot/export_templates/$version"
export XDG_DATA_HOME="$travail/donnees"

# Un autre nom et un autre dossier de parties : ce jeu ne lit ni n'écrit jamais la partie de
# quelqu'un qui joue déjà depuis les sources.
python3 - "$NOM" <<'P'
import re, sys
t = open("project.godot", encoding="utf-8").read()
t = re.sub(r"(?m)^config/(use_custom_user_dir|custom_user_dir_name)=.*\n", "", t)  # le nôtre, pas celui du testeur
t, n = re.subn(r'config/name="[^"]*"', 'config/name="%s"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="mon-jeu-testeur"' % sys.argv[1], t, count=1)
assert n == 1, "nom du projet introuvable"
open("project.godot", "w", encoding="utf-8").write(t)
P
cp "$ici/export_presets.cfg" export_presets.cfg

echo "== export Windows"; "$godot" --headless --path . --export-release "Testeur Windows" "$travail/Skydown/Skydown.exe" 2>&1 | tee "$travail/export.log" | grep -vE '^(\[ *[0-9]+%|reimport|savepack)' | tail -40
echo "== export Linux, pour l'essai sur le serveur"; "$godot" --headless --path . --export-release "Testeur Linux" "$travail/linux/Skydown.x86_64" > "$travail/export-linux.log" 2>&1 || true
test -s "$travail/Skydown/Skydown.exe"; test -s "$travail/Skydown/Skydown.pck"

# Les auteurs : chaque licence, à sa place, et les crédits.
cp LICENSE "$travail/Skydown/Credits/LICENCE-DU-JEU.txt"
cp "$ici/GODOT.txt" "$travail/Skydown/Credits/GODOT.txt"
git ls-files assets 2>/dev/null | grep -iE '(licen[cs]e|credits)[^/]*$' > "$travail/licences.txt" || find assets -type f | grep -iE '(licen[cs]e|credits)[^/]*$' > "$travail/licences.txt"
while read -r f; do mkdir -p "$travail/Skydown/Credits/$(dirname "$f")"; cp "$f" "$travail/Skydown/Credits/$f"; done < "$travail/licences.txt"
cp "$ici/A-LIRE.txt" "$travail/Skydown/A-LIRE.txt"

# Rien de personnel dans ce qui part.
if find "$travail/Skydown" -type f | grep -iE 'sauvegarde|journal|partie_|\.log$|\.jsonl$|messages/'; then echo "ARRÊT : fichier personnel"; exit 4; fi
( cd "$travail" && python3 - "$sortie" <<'P'
import os, sys, zipfile
z = zipfile.ZipFile(sys.argv[1], "w", zipfile.ZIP_DEFLATED, compresslevel=6)
for d, _, fs in os.walk("Skydown"):
    for f in sorted(fs):
        z.write(os.path.join(d, f))
z.close()
P
)
echo "== contenu"; du -sh "$travail/Skydown" "$sortie"; ls -la "$travail/Skydown" "$travail/linux"; wc -l < "$travail/licences.txt"
