#!/usr/bin/env bash
# test_reparer_copie.sh : la copie Windows abimee se repare-t-elle ? Avec le vrai Godot (Linux), sur
# une petite copie de quelques vrais modeles, importee pour de vrai. Aucun fichier importe fabrique.
#   bash outils/test_reparer_copie.sh                       essaie outils/jouer_windows.sh
#   ANCIEN=/tmp/main.sh bash outils/test_reparer_copie.sh   et verifie qu'une autre version refuse
# 0. a blanc : copie neuve, importee, controlee : 0 en erreur, un seul import (sinon l'essai est casse)
# 1. abimee : images sorties et leurs .import effaces, .scn gardes
#    - script ANCIEN : refuse ; - nouveau : les memes images reviennent, 0 en erreur
# 2. panne non reparable (une scene qui depend d'un fichier absent) : refusee
set -uo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RACINE="$(dirname "$ICI")"
SCRIPT="${SCRIPT:-$ICI/jouer_windows.sh}"
ANCIEN="${ANCIEN:-}"
MODELES=(assets/lieux/eglise_noire/eglise.glb assets/lieux/village_abandonne/duppel_06.glb
         assets/lieux/village_abandonne/puits.glb)
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
ECHECS=0
ok()   { echo "  ok : $1"; }
faux() { echo "  ECHEC : $1"; ECHECS=$((ECHECS + 1)); }

# L'enveloppe godot du serveur lit JEU : le script l'ecrase, l'enveloppe ci-dessous la remet.
GODOT_VRAI="$(command -v godot)" || { echo "ESSAI CASSE : pas de godot"; exit 2; }
mkdir -p "$T/bin"
{ echo '#!/usr/bin/env bash'
  echo "printf '%s\n' \"\$*\" >> '$T/appels.log'"
  if [[ -v JEU ]]; then printf 'export JEU=%q\n' "$JEU"; else echo 'unset JEU'; fi
  printf 'exec %q "$@"\n' "$GODOT_VRAI"
} > "$T/bin/godot"
printf '#!/bin/sh\n[ "$1" = -w ] && shift\nprintf "%%s\\n" "$1"\n' > "$T/bin/wslpath"
chmod +x "$T/bin/godot" "$T/bin/wslpath"

# Les fonctions d'un script et sa partie « 2. import », a jouer sur la copie $2 ; sortie = son code.
jouer_import() {
  local script="$1" copie="$2" corps="$T/corps-$RANDOM.sh"
  { awk '/^[a-z_]+\(\) \{/ {f=1} f {print} f && /^}/ {f=0}' "$script"
    awk '/^# --- 2\. import/ {f=1} /^# --- terminal/ {f=0} f' "$script"; } > "$corps"
  : > "$T/appels.log"
  (export PATH="$T/bin:$PATH"; PROJET="$RACINE" JEU="$copie" BASE="$copie.base" CONSOLE=godot NOUVEAU=essai
   mkdir -p "$BASE"; set -euo pipefail; source "$corps") > "$copie.sortie" 2>&1
}
imports() { grep -c -- '--import' "$T/appels.log"; }
images_sorties() { (cd "$1" && find assets -name '*_*.jpg' -o -name '*_*.png' | LC_ALL=C sort); }
abimer() { (cd "$1" && find assets \( -name '*_*.jpg' -o -name '*_*.png' \) -exec rm -f {} {}.import \;); }

# La copie neuve : un projet vide et quelques vrais modeles, avec leurs .import du depot.
J="$T/neuve"
mkdir -p "$J/outils"
printf 'config_version=5\n\n[application]\n\nconfig/name="essai reparer copie"\n' > "$J/project.godot"
cp "$ICI/verifier_modeles.gd" "$J/outils/"
for m in "${MODELES[@]}"; do
  mkdir -p "$J/$(dirname "$m")"
  cp "$RACINE/$m" "$J/$m"
  [[ -f "$RACINE/$m.import" ]] && cp "$RACINE/$m.import" "$J/$m.import"
done

echo "0. a blanc : copie neuve"
jouer_import "$SCRIPT" "$J"; code=$?
if [[ $code -ne 0 ]] || ! grep -q '0 en erreur' "$J.sortie"; then
  echo "ESSAI CASSE (pas la reparation) : la copie neuve n'est pas prete. Sortie :"
  sed 's/^/  | /' "$J.sortie"; echo "  fin du journal d'import :"; tail -n 20 "$J.base/import.log" 2>/dev/null | sed 's/^/  | /'
  exit 2
fi
ok "prete, $(grep -E 'MODELES ' "$J.sortie" | sed 's/^\[windows\] //')"
[[ "$(imports)" -eq 1 ]] && ok "copie saine : un seul import, rien n'est refait" || faux "copie saine importee $(imports) fois"
grep -q 'a refaire' "$J.sortie" && faux "copie saine : un modele a ete refait" || true
images_sorties "$J" > "$T/images_avant"
n="$(wc -l < "$T/images_avant")"
[[ "$n" -gt 0 ]] && ok "$n images sorties par l'import" || { echo "ESSAI CASSE : l'import n'a sorti aucune image"; exit 2; }

echo "1. copie abimee : images sorties et leurs .import effaces, .scn gardes"
abimer "$J"
rm -f "$J.base/.commit-importe"
ls "$J"/.godot/imported/*.glb-*.scn > /dev/null 2>&1 && ok ".scn gardes" || faux "plus de .scn"
if [[ -n "$ANCIEN" ]]; then
  A="$T/ancienne"; cp -a "$J" "$A"; mkdir -p "$A.base"
  jouer_import "$ANCIEN" "$A"
  [[ $? -ne 0 ]] && ok "script ANCIEN : la copie reste refusee" || faux "script ANCIEN : la copie est dite prete"
  [[ ! -e "$A.base/.commit-importe" ]] || faux "script ANCIEN : marquee importee"
  # Refusee pour la bonne raison : des images manquent, pas une panne de l'essai.
  grep -qE 'MODELE CASSE : .* : manque res://.*_.*\.(jpg|png)' "$A.sortie" && ok "script ANCIEN : refus pour images manquantes" ||
    { faux "script ANCIEN : refus pour une autre raison"; sed 's/^/  | /' "$A.sortie"; }
fi
jouer_import "$SCRIPT" "$J"; code=$?
[[ $code -eq 0 ]] && ok "nouveau script : prete" || { faux "nouveau script : refusee (code $code)"; sed 's/^/  | /' "$J.sortie"; }
grep -q '0 en erreur' "$J.sortie" && ok "compte : 0 en erreur" || faux "le compte n'est pas 0 en erreur"
images_sorties "$J" > "$T/images_apres"
cmp -s "$T/images_avant" "$T/images_apres" && ok "les memes images sont revenues" ||
  { faux "images differentes :"; diff "$T/images_avant" "$T/images_apres" | sed 's/^/  | /'; }
[[ "$(imports)" -eq 2 ]] && ok "un seul import de plus" || faux "$(imports) imports"
grep 'a refaire' "$J.sortie" | sed 's/^/  | /'

echo "2. panne non reparable : une scene depend d'un fichier absent"
printf '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Texture2D" path="res://absent.png" id="1"]\n\n[node name="Racine" type="Sprite3D"]\ntexture = ExtResource("1")\n' > "$J/cassee.tscn"
rm -f "$J.base/.commit-importe"
jouer_import "$SCRIPT" "$J"; code=$?
[[ $code -ne 0 ]] && ok "refusee" || faux "dite prete"
grep -q 'absent.png' "$J.sortie" && ok "le fichier manquant est nomme" || faux "le manque n'est pas nomme"
[[ ! -e "$J.base/.commit-importe" ]] && ok "pas marquee importee" || faux "marquee importee"

if (( ECHECS )); then echo "ROUGE : $ECHECS echec(s)"; exit 1; fi
echo "VERT"
