#!/usr/bin/env bash
# banc_windows.sh : depuis WSL, le banc d'image (banc_image.gd) avec le Godot de Windows, donc avec la
# vraie carte graphique. Ce que coûte chaque chose de la carte d'essai, en millisecondes.
#   outils/banc/banc_windows.sh                       la branche main de ton dépôt
#   outils/banc/banc_windows.sh --version b4203e8ce   une autre version (branche ou commit)
#   outils/banc/banc_windows.sh --taille 1920x1080    fenêtre de cette taille (sinon : agrandie)
#   outils/banc/banc_windows.sh --banc 2              le second banc : réglages de l'image un par un (anticrénelage,
#                                                     ciel, sol, brume, lueurs, environnement, filtre des ombres, eau,
#                                                     moitié de définition), départ et église, mesures doublées (~3 min)
#   outils/banc/banc_windows.sh --banc 3              la course (grand chemin, caméra du jeu, saccades) et le combat
#                                                     (8, 16, 32 squelettes autour du héros immortel) (~2 min 30)
#
# 1. outils/jouer_windows.sh --sans-lancer copie la version et l'importe (rien ne s'ouvre ; long si la
#    version change beaucoup d'images). 2. banc_image.gd est posé à côté, dans <copie>/banc_pose/ : la
#    version n'est pas changée, et le prochain jouer_windows.sh l'enlève. 3. Le jeu s'ouvre sur la
#    carte d'essai et mesure (moins de six minutes, il se ferme seul ; Échap l'arrête tout de suite,
#    le résultat déjà écrit), avec un dossier de données neuf : ni ta sauvegarde ni tes réglages ne
#    sont lus ni écrits. Son coupé.
# Résultat : %LOCALAPPDATA%\mon-jeu-essai\banc\ : banc_<version>_<heure>.txt (à lire), _brut.jsonl,
# la sortie du jeu et ses journaux.
# ATTENTION : mesurer une autre version remplace le jeu copié par jouer_windows.sh. À la fin (même
# en cas d'erreur), ce script remet tout seul la version d'avant, sans rien ouvrir, et retire banc_pose.
# Si cela échoue, à la main : outils/jouer_windows.sh --branche <commit d'avant> --sans-lancer
# (le commit d'avant est écrit au début du journal du lanceur, ligne « version d'avant »).
# Bloqué à 500 s : seul le Godot du banc est fermé (reconnu à banc_pose/banc_image.gd dans sa ligne
# de commande) ; s'il n'est pas retrouvé, rien n'est fermé et c'est écrit.
set -euo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Le dépôt : celui où l'on est (le banc peut venir d'une autre branche, sorti dans /tmp), sinon celui du banc.
PROJET="${PROJET:-$(git rev-parse --show-toplevel 2>/dev/null || (cd "$ICI/../.." && pwd))}"
VERSION=""
TAILLE=""
BANC=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="${2:-}"; [[ -n "$VERSION" ]] || { echo "ERREUR : --version attend une branche ou un commit" >&2; exit 1; }; shift 2 ;;
    --taille)  TAILLE="${2:-}"; [[ "$TAILLE" =~ ^[0-9]+x[0-9]+$ ]] || { echo "ERREUR : --taille attend LARGEURxHAUTEUR" >&2; exit 1; }; shift 2 ;;
    --banc)    BANC="${2:-}"; [[ "$BANC" =~ ^[123]$ ]] || { echo "ERREUR : --banc attend 1, 2 ou 3" >&2; exit 1; }; shift 2 ;;
    -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d'; exit 0 ;;
    *)         echo "option inconnue : $1 (voir --help)" >&2; exit 1 ;;
  esac
done
command -v powershell.exe >/dev/null || { echo "ERREUR : à lancer sous WSL" >&2; exit 1; }
noter() { echo "[banc $(date +%T)] $*"; }

winenv() {
  local v n
  for n in 1 2 3; do
    v="$(cd /mnt/c && powershell.exe -NoProfile -Command "\$env:$1" </dev/null 2>/dev/null | tr -d '\r')" || true
    [[ -z "$v" ]] || { wslpath -u "$v"; return 0; }
    noter "Windows n'a pas donné $1 (essai $n sur 3)"; sleep 4
  done
  echo "ERREUR : Windows ne donne pas $1" >&2; return 1
}

BASE="${JOUER_DOSSIER:-}"
[[ -n "$BASE" ]] || { BASE="$(winenv LOCALAPPDATA)"; BASE="$BASE/mon-jeu-essai"; }
JEU="$BASE/jeu"
EXE="${GODOT_WINDOWS:-$BASE/godot/Godot_v4.8-stable_win64.exe}"
CONSOLE="${EXE%.exe}_console.exe"
COMMIT="$(git -C "$PROJET" rev-parse --verify --quiet "${VERSION:-main}^{commit}")" || { echo "ERREUR : version introuvable : ${VERSION:-main}" >&2; exit 1; }
NOM="$(git -C "$PROJET" log -1 --format='%h_%cd' --date=format:'%d-%m_%Hh%M' "$COMMIT")"
DATE="$(date +%Y%m%d-%H%M%S)"
SORTIE="$BASE/banc"
# Le même dossier de données d'une fois sur l'autre : les matières déjà préparées, l'ouverture est
# plus courte. Jamais celui du jeu : ni la sauvegarde ni les réglages du joueur n'y sont.
DONNEES="$BASE/banc-donnees/commun"
mkdir -p "$SORTIE" "$DONNEES"
JOURNAL="$SORTIE/lanceur-$DATE.txt"
exec > >(tee -a "$JOURNAL") 2>&1
noter "banc $BANC, version ${VERSION:-main} = $NOM, banc pris dans $(git -C "$PROJET" rev-parse --short HEAD)"

# 1. copie et import, par le lanceur habituel (il refuse si un jeu est déjà ouvert)
AVANT="$(cat "$BASE/.commit-copie" 2>/dev/null || true)"
noter "version d'avant dans la copie : ${AVANT:-aucune}"
remettre() {
  local rc=$?
  [[ -z "${ARRET_CHARGE:-}" ]] || touch "$ARRET_CHARGE"
  rm -rf "$JEU/banc_pose"
  if [[ -n "$AVANT" && "$(cat "$BASE/.commit-copie" 2>/dev/null || true)" != "$AVANT" ]]; then
    noter "la version d'avant (${AVANT:0:9}) est remise, rien ne s'ouvre"
    "$PROJET/outils/jouer_windows.sh" --branche "$AVANT" --sans-lancer ||
      noter "ÉCHEC de la remise : à la main, outils/jouer_windows.sh --branche $AVANT --sans-lancer"
  fi
  noter "fini (code $rc)"
}
trap remettre EXIT
if [[ -n "$VERSION" ]]; then
  "$PROJET/outils/jouer_windows.sh" --branche "$VERSION" --sans-lancer
else
  "$PROJET/outils/jouer_windows.sh" --sans-lancer
fi
[[ "$(cat "$BASE/.commit-copie" 2>/dev/null)" == "$COMMIT" ]] || { echo "ERREUR : la copie n'est pas celle de $NOM" >&2; exit 1; }

# 2. le banc posé à côté de la version, sans la changer
mkdir -p "$JEU/banc_pose"
cp "$ICI/banc_image.gd" "$JEU/banc_pose/banc_image.gd"
noter "banc posé dans $JEU/banc_pose"

# 3. la charge de Windows, lue hors du jeu (charge.ps1), puis le calme avant d'ouvrir le jeu :
#    processeur total sous 15 % dix secondes de suite, deux minutes au plus (sinon : « dérangé »).
CHARGE="$SORTIE/charge-$DATE.csv"; ARRET_CHARGE="$SORTIE/charge-$DATE.arret"
cp "$ICI/charge.ps1" "$SORTIE/charge.ps1"
(cd /mnt/c && powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(wslpath -w "$SORTIE/charge.ps1")" \
  -Fichier "$(wslpath -w "$CHARGE")" -Arret "$(wslpath -w "$ARRET_CHARGE")" -MaxS 1200 </dev/null >/dev/null 2>&1 &)
noter "charge de Windows lue dans $CHARGE ; attente du calme (processeur sous 15 % pendant 10 s, 2 min au plus)"
CALME=0; DEPART_CHARGE="?"; ETAT_CALME="dérangé"
for i in $(seq 1 120); do
  sleep 1
  L="$(grep -E '^[0-9]+;' "$CHARGE" 2>/dev/null | tail -1 || true)"
  [[ -n "$L" ]] || continue
  T="$(echo "$L" | cut -d';' -f2 | cut -d. -f1)"
  DEPART_CHARGE="$T"
  if [[ "$T" =~ ^[0-9]+$ && "$T" -lt 15 ]]; then CALME=$((CALME + 1)); else CALME=0; fi
  if [[ $CALME -ge 10 ]]; then ETAT_CALME="calme"; break; fi
done
noter "avant le jeu : processeur à ${DEPART_CHARGE} %, $ETAT_CALME (au bout de $i s)"

# 4. la mesure
ARGS=(--path "$(wslpath -w "$JEU")" --rendering-method gl_compatibility --rendering-driver opengl3 --audio-driver Dummy)
[[ -z "$TAILLE" ]] || ARGS+=(--resolution "$TAILLE")
ARGS+=(-s res://banc_pose/banc_image.gd -- --nouvelle-partie "--sortie=$(wslpath -w "$SORTIE" | tr '\\' /)" "--version=$NOM" "--banc=$BANC" \
  "--charge=$(wslpath -w "$CHARGE" | tr '\\' /)" "--charge-depart=${DEPART_CHARGE}% ($ETAT_CALME)")
[[ -z "$TAILLE" ]] || ARGS+=(--petite)
noter "départ du jeu (données du banc, gardées d'une fois sur l'autre : $DONNEES)"
DEBUT=$(date +%s)
rc=0
APPDATA="$(wslpath -w "$DONNEES")" WSLENV="APPDATA${WSLENV:+:$WSLENV}" timeout --kill-after=10 500 "$CONSOLE" "${ARGS[@]}" \
  > "$SORTIE/sortie-$DATE.txt" 2>&1 || rc=$?
noter "fin du jeu : code $rc, $(( $(date +%s) - DEBUT )) s"
if [[ $rc -eq 124 || $rc -eq 137 ]]; then
  noter "arrêté au bout de 8 min 20 (le banc aurait dû se fermer seul à 8 min) : on cherche son Godot pour le fermer"
  PIDS="$(cd /mnt/c && powershell.exe -NoProfile -Command "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | Where-Object { \$_.CommandLine -like '*banc_pose/banc_image.gd*' } | ForEach-Object { \$_.ProcessId }" </dev/null 2>/dev/null | tr -d '\r' | grep -E '^[0-9]+$' || true)"
  if [[ -z "$PIDS" ]]; then
    noter "aucun Godot du banc retrouvé (banc_pose/banc_image.gd) : rien n'est fermé"
  else
    for p in $PIDS; do noter "fermeture du Godot du banc, processus $p"; taskkill.exe /F /PID "$p" || noter "taskkill $p a échoué"; done
  fi
fi
mkdir -p "$SORTIE/journaux-$DATE"
find "$DONNEES" -type f \( -name '*.log' -o -name '*.txt' \) -newermt "@$DEBUT" -exec cp -t "$SORTIE/journaux-$DATE" {} + 2>/dev/null || true
grep -aE "SCRIPT ERROR|BANC (arrêt|résultat)" "$SORTIE/sortie-$DATE.txt" | head -20 || true
F="$(ls -t "$SORTIE"/banc"$BANC"_"${NOM}"_*.txt 2>/dev/null | head -1 || true)"
if [[ -n "$F" ]]; then
  noter "résultat : $F (Windows : $(wslpath -w "$F"))"
  cat "$F"
else
  noter "aucun résultat écrit : voir $SORTIE/sortie-$DATE.txt"
  exit 1
fi
