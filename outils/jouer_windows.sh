#!/usr/bin/env bash
# jouer_windows.sh : depuis WSL, joue avec le Godot de Windows, donc avec la carte graphique.
#   outils/jouer_windows.sh                  copie la branche main de ton depot, puis ouvre le jeu
#   outils/jouer_windows.sh --branche NOM    une autre branche locale, ou un commit
#   outils/jouer_windows.sh --carte essai    droit sur une carte (jeu ou essai)
#   outils/jouer_windows.sh --terminal       terminal de test en jeu (voir outils/porte_mcp)
#   outils/jouer_windows.sh --taille 960x540 fenetre plus petite
#   outils/jouer_windows.sh --echelle 0.75   3D calculee a 75 % (interface nette)
#   outils/jouer_windows.sh --rendu mobile   un autre rendu (gl_compatibility sinon ; ou forward_plus)
#   outils/jouer_windows.sh --sans-lancer    prepare tout, n'ouvre rien
#   outils/jouer_windows.sh --log            affiche le journal du moteur et sort
#
# A installer une fois : Godot 4.8 pour Windows, ses deux fichiers (le jeu et « _console ») dans
# %LOCALAPPDATA%\mon-jeu-essai\godot. Sinon GODOT_WINDOWS=/mnt/c/.../Godot_v4.8-stable_win64.exe.
# La copie du jeu est dans %LOCALAPPDATA%\mon-jeu-essai\jeu (ou JOUER_DOSSIER=/mnt/c/...) : seul ce
# qui change est recopie. Ton depot, sa branche et ses fichiers ne changent pas.
# La sauvegarde de Windows (%APPDATA%\Godot\app_userdata) est la meme pour toutes les branches. Avant
# d'ouvrir une autre branche que main, elle est copiee dans %LOCALAPPDATA%\mon-jeu-essai\sauvegardes.
set -euo pipefail

PROJET="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TAILLE=""
ECHELLE=""
CARTE=""
BRANCHE=""
TERMINAL=0
RENDU=gl_compatibility
LANCER=1
VOIR_LOG=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sans-lancer) LANCER=0; shift ;;
    --rendu)       RENDU="${2:-}"; shift 2 ;;
    --taille)      TAILLE="${2:-}"; shift 2 ;;
    --echelle)     ECHELLE="${2:-}"; shift 2 ;;
    --carte)       CARTE="${2:-}"; [[ "$CARTE" == jeu || "$CARTE" == essai ]] ||
                     { echo "ERREUR : --carte attend jeu ou essai" >&2; exit 1; }; shift 2 ;;
    --terminal)    TERMINAL=1; shift ;;
    --branche)     BRANCHE="${2:-}"; [[ -n "$BRANCHE" ]] ||
                     { echo "ERREUR : --branche attend un nom de branche ou un commit" >&2; exit 1; }; shift 2 ;;
    --log)         VOIR_LOG=1; shift ;;
    -h|--help)     sed -n '2,18p' "$0"; exit 0 ;;
    *)             echo "option inconnue : $1 (voir --help)" >&2; exit 1 ;;
  esac
done
case "$RENDU" in
  gl_compatibility|mobile|forward_plus) ;;
  *) echo "rendu inconnu : $RENDU (gl_compatibility, mobile, forward_plus)" >&2; exit 1 ;;
esac

[[ -z "$TAILLE" || "$TAILLE" =~ ^[0-9]+x[0-9]+$ ]] || { echo "ERREUR : --taille attend LARGEURxHAUTEUR" >&2; exit 1; }
[[ -z "$ECHELLE" || "$ECHELLE" =~ ^(0\.[0-9]+|1(\.0+)?)$ ]] || { echo "ERREUR : --echelle attend un nombre entre 0 et 1" >&2; exit 1; }

command -v powershell.exe >/dev/null || { echo "ERREUR : a lancer sous WSL ; sous Windows, ouvre le projet dans Godot" >&2; exit 1; }

# ---- appels a Windows ------------------------------------------------
# La liaison entre WSL et Windows coupe parfois (« accept4 failed 110 ») : Windows n'a pas repondu a
# temps. Sur cette erreur-la seulement, on recommence, trois essais au plus. Un appel qui lit
# n'ouvre rien : on le refait. Celui qui ouvre le jeu a pu reussir malgre l'erreur : on verifie
# d'abord (lancer_le_jeu).
ESSAIS=3
ATTENTE="${JOUER_ATTENTE:-6}"
NOM_JEU="$(basename "${GODOT_WINDOWS:-Godot_v4.8-stable_win64.exe}" .exe)"

noter_essai() { echo "[windows] $*" >&2; }

# Un seul essai. Code 110 : la liaison a coupe et rien n'est revenu ; sinon, celui de Windows.
ps_une_fois() {
  local erreurs sortie rc=0
  erreurs="$(mktemp)"
  sortie="$(cd /mnt/c && powershell.exe -NoProfile -Command "[Console]::OutputEncoding=[Text.Encoding]::UTF8; $1" </dev/null 2>"$erreurs" | tr -d '\r')" || rc=$?
  cat "$erreurs" >&2
  if [[ $rc -ne 0 || -z "$sortie" ]] && grep -aq 'accept4 failed 110' "$erreurs"; then rc=110; fi
  rm -f "$erreurs"
  [[ -z "$sortie" ]] || printf '%s\n' "$sortie"
  return "$rc"
}

attendre_windows() { sleep "$ATTENTE"; }

ps() { # pour lire seulement
  local n rc sortie
  for ((n = 1; n <= ESSAIS; n++)); do
    rc=0; sortie="$(ps_une_fois "$1")" || rc=$?
    if [[ $rc -ne 110 ]]; then
      [[ $n -eq 1 ]] || noter_essai "lecture, essai $n sur $ESSAIS : Windows a repondu"
      [[ -z "$sortie" ]] || printf '%s\n' "$sortie"
      return "$rc"
    fi
    noter_essai "lecture, essai $n sur $ESSAIS : liaison coupee (accept4 failed 110)"
    [[ $n -eq $ESSAIS ]] || attendre_windows
  done
  echo "ERREUR : Windows ne repond pas apres $ESSAIS essais (liaison WSL coupee)." >&2
  return 110
}

winenv() {
  local valeur
  valeur="$(ps "\$env:$1")" || return
  [[ -n "$valeur" ]] || { echo "ERREUR : Windows n'a pas donne la valeur de $1." >&2; return 1; }
  wslpath -u "$valeur"
}

# Les numeros des jeux ouverts, sur une ligne (vide : aucun). Code different de 0 : on ne sait pas.
jeux_ouverts() {
  local sortie motif='^OUVERTS( [0-9]+)* *$'
  sortie="$(ps "'OUVERTS ' + (@(Get-Process $NOM_JEU -ErrorAction SilentlyContinue | ForEach-Object { \$_.Id }) -join ' ')")" || return 1
  [[ "$sortie" =~ $motif ]] || return 1
  echo ${sortie#OUVERTS}
}

# Affiche le numero du jeu ouvert. $1 : la commande Start-Process. Codes : 1 rien n'est ouvert,
# 2 un jeu qui n'est pas de ce lancement, 3 impossible de savoir. Jamais deux jeux : Windows
# regarde lui-meme s'il y en a un juste avant d'ouvrir, au cas ou un essai lui arriverait en retard.
lancer_le_jeu() {
  local n rc sortie ouverts lance='^LANCE ([0-9]+)$' deja='^DEJA ([0-9]+)$'
  local commande="\$g=@(Get-Process $NOM_JEU -ErrorAction SilentlyContinue); if (\$g.Count -gt 0) { 'DEJA ' + \$g[0].Id } else { 'LANCE ' + ($1).Id }"
  for ((n = 1; n <= ESSAIS; n++)); do
    rc=0; sortie="$(ps_une_fois "$commande")" || rc=$?
    if [[ "$sortie" =~ $lance ]]; then
      noter_essai "ouverture, essai $n sur $ESSAIS : jeu ouvert (processus ${BASH_REMATCH[1]})"
      echo "${BASH_REMATCH[1]}"; return 0
    elif [[ "$sortie" =~ $deja ]]; then
      noter_essai "ouverture, essai $n sur $ESSAIS : un jeu etait deja ouvert (processus ${BASH_REMATCH[1]}), rien de plus n'est ouvert"
      [[ $n -gt 1 ]] || return 2
      echo "${BASH_REMATCH[1]}"; return 0
    elif [[ $rc -ne 110 ]]; then
      noter_essai "ouverture, essai $n sur $ESSAIS : echec, autre erreur (code $rc), pas de nouvel essai"
      return 1
    fi
    noter_essai "ouverture, essai $n sur $ESSAIS : liaison coupee (accept4 failed 110)"
    attendre_windows
    if ! ouverts="$(jeux_ouverts)"; then
      noter_essai "apres l'essai $n : impossible de savoir si le jeu est ouvert, arret"
      return 3
    elif [[ "$ouverts" == *" "* ]]; then
      noter_essai "apres l'essai $n : plusieurs jeux ouverts ($ouverts), arret"
      return 2
    elif [[ -n "$ouverts" ]]; then
      noter_essai "apres l'essai $n : le jeu s'est ouvert malgre l'erreur (processus $ouverts)"
      echo "$ouverts"; return 0
    fi
    noter_essai "apres l'essai $n : aucun jeu ouvert"
    [[ $n -eq $ESSAIS ]] || echo "[windows] Windows n'a pas repondu a temps, essai $((n + 1)) sur $ESSAIS..." >&2
  done
  return 1
}

INCONNU="ERREUR : impossible de savoir si le jeu est ouvert. Rien n'est relance : regarde s'il est sur ton ecran."
BASE="${JOUER_DOSSIER:-}"
[[ -n "$BASE" ]] || { BASE="$(winenv LOCALAPPDATA)" || exit 1; BASE="$BASE/mon-jeu-essai"; }
JEU="$BASE/jeu"
EXE="${GODOT_WINDOWS:-$BASE/godot/Godot_v4.8-stable_win64.exe}"
CONSOLE="${EXE%.exe}_console.exe"
LOG="$(winenv APPDATA)" || exit 1
LOG="$LOG/Godot/app_userdata/Mon Jeu 3D/logs/godot.log"

if [[ "$VOIR_LOG" -eq 1 ]]; then
  [[ -f "$LOG" ]] && cat "$LOG" || echo "aucun log : $LOG"
  exit 0
fi
[[ -f "$EXE" && -f "$CONSOLE" ]] || { echo "ERREUR : Godot pour Windows introuvable : $EXE et sa version _console (voir --help)" >&2; exit 1; }

# Ne pas remplacer les fichiers sous un jeu Windows deja ouvert.
OUVERTS="$(jeux_ouverts)" || { echo "$INCONNU" >&2; exit 1; }
if [[ -n "$OUVERTS" ]]; then
  echo "ERREUR : le jeu Windows est deja ouvert. Ferme-le puis relance." >&2
  exit 1
fi

# Retire de la copie tout ce que le commit ne contient pas (restes d'une autre
# branche), sauf le cache .godot, override.cfg et les .uid/.import des fichiers
# presents, crees par l'import.
nettoyer_copie() {
  local voulus f
  voulus="$(mktemp)"
  git -C "$PROJET" ls-tree -r -z --name-only "$NOUVEAU" | LC_ALL=C sort -z > "$voulus"
  while IFS= read -r -d '' f; do
    case "$f" in
      override.cfg) continue ;;
      *.uid|*.import) ! grep -zqxF -- "${f%.*}" "$voulus" || continue ;;
    esac
    # Une image que l'import a sortie d'un .glb (eglise.glb -> eglise_<image>.jpg) reste
    # tant que son .glb est la : l'import ne la referait pas, le .glb n'ayant pas change.
    image_sortie_gardee "$f" "$voulus" && continue
    rm -f -- "$JEU/$f"
  done < <(LC_ALL=C comm -z -23 <(cd "$JEU" && find . -path ./.godot -prune -o ! -type d -printf '%P\0' | LC_ALL=C sort -z) "$voulus")
  find "$JEU" -mindepth 1 -depth -type d -empty ! -path "$JEU/.godot*" -delete
  rm -f "$voulus"
}

# Vrai si $1 (chemin dans la copie, ou son .import) est une image sortie d'un .glb ou
# d'un .gltf du commit ($2 : sa liste) : dossier/<nom>_<image>.<ext> a cote de dossier/<nom>.glb.
image_sortie_gardee() {
  local f="${1%.import}" dossier base nom
  case "$f" in *.png|*.jpg|*.jpeg|*.webp) ;; *) return 1 ;; esac
  dossier="$(dirname -- "$f")"; base="$(basename -- "$f")"
  [[ "$dossier" == . ]] && dossier="" || dossier="$dossier/"
  nom="${base%_*}"
  while [[ "$nom" != "$base" && -n "$nom" ]]; do
    grep -zqxF -- "$dossier$nom.glb" "$2" && return 0
    grep -zqxF -- "$dossier$nom.gltf" "$2" && return 0
    base="$nom"; nom="${nom%_*}"
  done
  return 1
}

# Les images qu'un modele importe attend (chemins res:// lus dans son .scn de .godot/imported)
# et qui manquent dans la copie : une ligne "modele<TAB>image" chacune.
images_attendues_manquantes() {
  local scn img
  for scn in "$JEU"/.godot/imported/*.glb-*.scn "$JEU"/.godot/imported/*.gltf-*.scn; do
    [[ -f "$scn" ]] || continue
    { grep -a -o -E 'res://[^"[:cntrl:]]+\.(png|jpg|jpeg|webp)' "$scn" || true; } | sort -u | while IFS= read -r img; do
      [[ -e "$JEU/${img#res://}" ]] || printf '%s\t%s\n' "$(basename -- "$scn")" "${img#res://}"
    done
  done
  return 0
}

# Avant l'import : un modele dont une image sortie manque est reimporte (ses fichiers de
# .godot/imported otes, son .import garde : meme uid). Repare une copie deja abimee.
reimporter_les_modeles_sans_images() {
  local manque modele
  manque="$(images_attendues_manquantes)"
  [[ -n "$manque" ]] || return 0
  printf '%s\n' "$manque" | cut -f1 | sort -u | while IFS= read -r modele; do
    echo "[windows] reimport de ${modele%-*} : une image sortie manque"
    rm -f -- "$JEU/.godot/imported/${modele%.scn}".*
  done
  rm -f "$BASE/.commit-importe"
}

# --- 1. copie du jeu depuis main ou --branche (ce qui change) --------
export GIT_LITERAL_PATHSPECS=1
if [[ -z "$BRANCHE" ]]; then
  NOUVEAU="$(git -C "$PROJET" rev-parse main)"
else
  NOUVEAU="$(git -C "$PROJET" rev-parse --verify --quiet "refs/heads/$BRANCHE^{commit}")" ||
  NOUVEAU="$(git -C "$PROJET" rev-parse --verify --quiet --end-of-options "$BRANCHE^{commit}")" ||
    { echo "ERREUR : branche locale ou commit introuvable : $BRANCHE" >&2; exit 1; }
  # Une branche peut changer le format de la sauvegarde : copie d'abord.
  COPIES="$BASE/sauvegardes"
  mkdir -p "$COPIES"
  DATE="$(date +%Y%m%d-%H%M%S)"
  for f in "$(dirname "$(dirname "$LOG")")"/sauvegarde*.json; do
    [[ -f "$f" ]] || continue
    nom="$(basename "$f" .json)"
    copie="$COPIES/$nom-$DATE.json"; n=1
    while [[ -e "$copie" ]]; do n=$((n + 1)); copie="$COPIES/$nom-$DATE-$n.json"; done
    cp -p -- "$f" "$copie" || { echo "ERREUR : copie de la sauvegarde impossible : $f" >&2; exit 1; }
    echo "[windows] sauvegarde copiee : $copie"
  done
  echo "[windows] ouverture de $BRANCHE, commit $(git -C "$PROJET" log -1 --format='%h %s' "$NOUVEAU")"
fi
ANCIEN="$(cat "$BASE/.commit-copie" 2>/dev/null || true)"
# La copie est nettoyee a chaque changement : jamais dans un dossier que ce script n'a pas cree.
if [[ -n "$(ls -A "$JEU" 2>/dev/null)" && ! -e "$BASE/.copie-du-jeu" && -z "$ANCIEN" ]] || [[ -e "$JEU/.git" ]]; then
  echo "ERREUR : $JEU existe deja et n'est pas une copie faite par ce script. Choisis un autre JOUER_DOSSIER." >&2
  exit 1
fi
mkdir -p "$JEU"; touch "$BASE/.copie-du-jeu"
if [[ "$ANCIEN" != "$NOUVEAU" ]]; then
  rm -f "$BASE/.commit-importe" "$BASE/.commit-copie"
  if [[ -n "$ANCIEN" ]] && git -C "$PROJET" cat-file -e "$ANCIEN^{commit}" 2>/dev/null; then
    echo "[windows] mise a jour ${ANCIEN:0:7} -> ${NOUVEAU:0:7}"
    git -C "$PROJET" diff --no-renames --name-only -z --diff-filter=D "$ANCIEN" "$NOUVEAU" |
      (cd "$JEU" && xargs -0 -r rm -f --)
    # avant d'extraire : un dossier qui change de casse ou devient un fichier
    find "$JEU" -mindepth 1 -depth -type d -empty ! -path "$JEU/.godot*" -delete
    git -C "$PROJET" diff --no-renames --name-only -z --diff-filter=d "$ANCIEN" "$NOUVEAU" |
      xargs -0 -r sh -c 'set -e; p=$1 c=$2 d=$3; shift 3; git -C "$p" archive "$c" -- "$@" | tar -x -m -C "$d"' _ "$PROJET" "$NOUVEAU" "$JEU"
  else
    echo "[windows] copie complete de ${NOUVEAU:0:7}"
    git -C "$PROJET" archive "$NOUVEAU" | tar -x -C "$JEU"
  fi
  nettoyer_copie
  echo "$NOUVEAU" > "$BASE/.commit-copie"
else
  echo "[windows] copie deja a jour (${NOUVEAU:0:7})"
fi

# --- 2. import --------------------------------------------------------
# Seulement quand il y a un import a faire : ce controle lit tous les modeles importes.
[[ "$(cat "$BASE/.commit-importe" 2>/dev/null || true)" == "$NOUVEAU" ]] || reimporter_les_modeles_sans_images
if [[ "$(cat "$BASE/.commit-importe" 2>/dev/null || true)" != "$NOUVEAU" ]]; then
  echo "[windows] import (sans fenetre)..."
  if ! (cd "$JEU" && "$CONSOLE" --headless --path . --import </dev/null >"$BASE/import.log" 2>&1); then
    echo "ERREUR : import echoue, voir $BASE/import.log" >&2
    exit 1
  fi
  # Controle rapide, sans fenetre ni carte : aucune image attendue par un modele ne manque.
  MANQUE="$(images_attendues_manquantes)"
  if [[ -n "$MANQUE" ]]; then
    echo "ERREUR : apres l'import, des images attendues par des modeles manquent :" >&2
    printf '%s\n' "$MANQUE" | sed 's/^/  /' >&2
    exit 1
  fi
  # Puis tous les modeles, scenes et matieres : un seul qui ne se charge pas, et rien n'est pret.
  echo "[windows] controle des modeles (sans fenetre)..."
  debut_controle=$SECONDS
  # Une version d'avant ce controle n'a pas le script : il est prete, puis repris.
  PRETE=0; CONTROLE="$JEU/outils/verifier_modeles.gd"
  if [[ ! -f "$CONTROLE" ]]; then
    mkdir -p "$JEU/outils"
    cp -- "$PROJET/outils/verifier_modeles.gd" "$CONTROLE" ||
      { echo "ERREUR : script de controle introuvable, rien n'est pret" >&2; exit 1; }
    PRETE=1
  fi
  # Donnees a part : le controle demarre les scripts du jeu, il ne doit pas voir la vraie sauvegarde.
  mkdir -p "$BASE/controle-donnees"
  controle_ok=1
  (cd "$JEU" && APPDATA="$(wslpath -w "$BASE/controle-donnees")" WSLENV="APPDATA${WSLENV:+:$WSLENV}" \
    nice -n 19 timeout --kill-after=10 360 "$CONSOLE" --headless --path . -s res://outils/verifier_modeles.gd \
    -- --limite=300 </dev/null >"$BASE/modeles.log" 2>&1) || controle_ok=0
  [[ "$PRETE" -eq 0 ]] || rm -f -- "$CONTROLE" "$CONTROLE.uid"
  # Le code de sortie ne suffit pas : le compte doit avoir ete ecrit, avec zero erreur.
  grep -qE '^MODELES : [1-9][0-9]* fichiers, 0 en erreur' "$BASE/modeles.log" || controle_ok=0
  if [[ "$controle_ok" -ne 1 ]]; then
    echo "ERREUR : des modeles ne se chargent pas (ou controle trop long), rien n'est pret :" >&2
    grep -E '^(MODELE CASSE|MODELES) ' "$BASE/modeles.log" | sed 's/^/  /' >&2 || tail -n 20 "$BASE/modeles.log" >&2
    exit 1
  fi
  echo "[windows] $(grep -E '^MODELES ' "$BASE/modeles.log" | tail -n 1) (controle : $((SECONDS - debut_controle)) s)"
  echo "$NOUVEAU" > "$BASE/.commit-importe"
fi

# --- terminal de test : messages entre le joueur et un assistant -----
if [[ "$TERMINAL" -eq 1 ]]; then
  if git -C "$PROJET" grep -qF -e '"--terminal"' "$NOUVEAU" -- scripts/debug.gd; then
    MESSAGES="$(dirname "$(dirname "$LOG")")/messages"
    mkdir -p "$MESSAGES"
    echo "[windows] messages du joueur : $MESSAGES/du_joueur.jsonl"
    echo "[windows] reponses           : $MESSAGES/reponses.jsonl"
  else
    echo "[windows] ATTENTION : la version ouverte (${NOUVEAU:0:7}) n'a pas de terminal, le jeu s'ouvre sans" >&2
    TERMINAL=0
  fi
fi

[[ "$LANCER" -eq 1 ]] || { echo "[windows] pret, rien n'a ete ouvert."; exit 0; }

# --- 3. lancement -----------------------------------------------------
# L'echelle 3D passe par override.cfg dans la COPIE seulement.
if [[ -n "$ECHELLE" ]]; then
  printf '[rendering]\n\nscaling_3d/scale=%s\n' "$ECHELLE" > "$JEU/override.cfg"
else
  rm -f "$JEU/override.cfg"
fi
ARGS="'--path','.','--rendering-method','$RENDU'"
[[ "$RENDU" == gl_compatibility ]] && ARGS+=",'--rendering-driver','opengl3'"
[[ -n "$TAILLE" ]] && ARGS+=",'--resolution','$TAILLE'"
ARGS+=",'--','--debug'"
[[ -z "$CARTE" ]] || ARGS+=",'--carte=$CARTE'"
[[ "$TERMINAL" -eq 0 ]] || ARGS+=",'--terminal'"
EXE_WIN="$(wslpath -w "$EXE")"; JEU_WIN="$(wslpath -w "$JEU")"
rc=0; PID="$(lancer_le_jeu "Start-Process -FilePath '${EXE_WIN//\'/\'\'}' -WorkingDirectory '${JEU_WIN//\'/\'\'}' -ArgumentList $ARGS -PassThru")" || rc=$?
case "$rc" in
  0) echo "[windows] jeu lance (processus $PID), rendu demande : $RENDU" ;;
  2) echo "ERREUR : un jeu Windows est deja ouvert. Rien n'est relance. Ferme-le puis relance." >&2; exit 1 ;;
  3) echo "$INCONNU" >&2; exit 1 ;;
  *) echo "ERREUR : le lancement a echoue (bloque par Windows ?)" >&2; exit 1 ;;
esac
sleep 2
echo "[windows] carte graphique utilisee, d'apres le journal :"
grep -a -E "Using Device|OpenGL API|Vulkan|D3D12" "$LOG" 2>/dev/null || echo "  (pas encore dans le journal : outils/jouer_windows.sh --log)"
