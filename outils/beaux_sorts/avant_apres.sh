#!/bin/bash
# Planches avant/après des effets (avant_apres.gd), dans un écran virtuel s'il n'y en a pas.
#   outils/beaux_sorts/avant_apres.sh <dossier> explosion,foudre
set -u
cd "$(dirname "$0")/../.."
dossier="$1"; effets="${2:-explosion}"
mkdir -p "$dossier"
godot="${GODOT_BIN:-}"
for nom in godot4 godot Godot godot4.8; do
	[[ -n "$godot" ]] && break
	command -v "$nom" >/dev/null && godot="$(command -v "$nom")"
done
[[ -z "$godot" ]] && { echo "[ECHEC] Godot introuvable"; exit 1; }
args=(--path . --fixed-fps 60 --resolution 1280x720 --audio-driver Dummy
	-s res://outils/beaux_sorts/avant_apres.gd -- "$(realpath "$dossier")" "$effets")
if [[ -z "${DISPLAY:-}" ]] && command -v xvfb-run >/dev/null; then
	xvfb-run -a -s "-screen 0 1280x720x24" "$godot" "${args[@]}"
else
	"$godot" "${args[@]}"
fi
