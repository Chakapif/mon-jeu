#!/bin/bash
# Télécharge godot-sqlite 4.9 (2shady4u/godot-sqlite, Godot >= 4.7) et
# n'installe que les binaires linux dans bench/addons/ (non commités).
set -euo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$ICI/bench/addons/godot-sqlite"
URL="https://github.com/2shady4u/godot-sqlite/releases/download/v4.9/addons.zip"

if [ -f "$DEST/gdsqlite.gdextension" ]; then
    echo "Déjà installé : $DEST"
    exit 0
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
curl -fsSL "$URL" -o "$TMP_DIR/addons.zip"
python3 - "$TMP_DIR/addons.zip" "$ICI/bench" <<'PY'
import sys, zipfile
archive, dest = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(archive) as z:
    for nom in z.namelist():
        if not nom.startswith("addons/godot-sqlite/") or nom.endswith("/"):
            continue
        if "/bin/" in nom and ".linux." not in nom:
            continue
        z.extract(nom, dest)
PY
echo "Installé dans $DEST (binaires linux uniquement)."
