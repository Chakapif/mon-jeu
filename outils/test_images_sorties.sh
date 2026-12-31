#!/usr/bin/env bash
# test_images_sorties.sh : rejoue la panne de la copie Windows, sans Godot.
#   bash outils/test_images_sorties.sh                 essaie outils/jouer_windows.sh
#   SCRIPT=/tmp/ancien.sh bash outils/test_images_sorties.sh   essaie une autre version
# Version A puis version B (le .glb ne change pas) : les images que l'import a sorties du
# .glb doivent rester ; une image sortie qui manque fait reimporter son seul modele.
set -euo pipefail

ICI="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${SCRIPT:-$ICI/jouer_windows.sh}"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
ECHECS=0
ok()   { echo "  ok : $1"; }
faux() { echo "  ECHEC : $1"; ECHECS=$((ECHECS + 1)); }

# Les fonctions du script, sans le lancer.
for nom in nettoyer_copie image_sortie_gardee images_attendues_manquantes reimporter_les_modeles_sans_images; do
  awk -v n="$nom" '$0 ~ "^" n "\\(\\) \\{" {f=1} f {print} f && /^}/ {f=0}' "$SCRIPT"
done > "$T/fonctions.sh"
# shellcheck disable=SC1091
source "$T/fonctions.sh"

# Le depot : version A, puis version B ou seul un autre fichier change.
PROJET="$T/depot"
mkdir -p "$PROJET/d"
git -C "$PROJET" init -q
printf 'glb' > "$PROJET/d/eglise.glb"
printf 'glb' > "$PROJET/d/duppel_06.glb"
printf 'a' > "$PROJET/a.txt"
git -C "$PROJET" add -A
git -C "$PROJET" -c user.name=t -c user.email=t@t commit -qm A
git -C "$PROJET" rm -q a.txt
printf 'b' > "$PROJET/b.txt"
git -C "$PROJET" add -A
git -C "$PROJET" -c user.name=t -c user.email=t@t commit -qm B
NOUVEAU="$(git -C "$PROJET" rev-parse HEAD)"

# La copie apres l'import de A : les .glb, leurs images sorties, ce que l'import en a fait.
JEU="$T/jeu"
BASE="$T"
mkdir -p "$JEU/d" "$JEU/.godot/imported"
cp "$PROJET/d/eglise.glb" "$PROJET/d/duppel_06.glb" "$JEU/d/"
printf 'a' > "$JEU/a.txt"
printf 'b' > "$JEU/b.txt"
for f in d/eglise_eglise_couleur.jpg d/duppel_06_bois.png d/ancien_pierre.png; do
  printf 'img' > "$JEU/$f"; printf 'import' > "$JEU/$f.import"
done
printf 'import' > "$JEU/d/eglise.glb.import"
printf 'RSRC\0res://d/eglise_eglise_couleur.jpg\0' > "$JEU/.godot/imported/eglise.glb-0a1b.scn"
printf 'md5' > "$JEU/.godot/imported/eglise.glb-0a1b.md5"
printf 'RSRC\0res://d/duppel_06_bois.png\0' > "$JEU/.godot/imported/duppel_06.glb-2c3d.scn"
echo "$NOUVEAU" > "$BASE/.commit-importe"

echo "1. passage de A a B"
nettoyer_copie
[[ ! -e "$JEU/a.txt" ]] && ok "a.txt, sorti du depot, est efface" || faux "a.txt est reste"
[[ -e "$JEU/b.txt" ]] && ok "b.txt reste" || faux "b.txt a ete efface"
for f in d/eglise_eglise_couleur.jpg d/eglise_eglise_couleur.jpg.import d/duppel_06_bois.png d/eglise.glb.import; do
  [[ -e "$JEU/$f" ]] && ok "$f reste (son .glb est la)" || faux "$f a ete efface : le modele ne se chargera plus"
done
[[ ! -e "$JEU/d/ancien_pierre.png" ]] && ok "l'image d'un .glb parti est effacee" || faux "d/ancien_pierre.png est restee"

if declare -F images_attendues_manquantes > /dev/null; then
  echo "2. controle apres l'import"
  [[ -z "$(images_attendues_manquantes)" ]] && ok "aucune image attendue ne manque" || faux "manque annonce a tort"

  echo "3. copie deja abimee : l'image de l'eglise manque"
  rm -f "$JEU/d/eglise_eglise_couleur.jpg"
  manque="$(images_attendues_manquantes)"
  [[ "$manque" == *"d/eglise_eglise_couleur.jpg"* ]] && ok "le manque est nomme" || faux "le manque n'est pas vu"
  reimporter_les_modeles_sans_images > /dev/null
  [[ ! -e "$JEU/.godot/imported/eglise.glb-0a1b.scn" && ! -e "$JEU/.godot/imported/eglise.glb-0a1b.md5" ]] \
    && ok "l'eglise sera reimportee" || faux "l'import de l'eglise est reste"
  [[ -e "$JEU/.godot/imported/duppel_06.glb-2c3d.scn" ]] && ok "les autres modeles ne sont pas reimportes" \
    || faux "un modele intact a ete efface"
  [[ ! -e "$BASE/.commit-importe" ]] && ok "l'import sera relance" || faux "l'import ne sera pas relance"
else
  faux "pas de controle des images attendues"
fi

if (( ECHECS )); then echo "ROUGE : $ECHECS echec(s)"; exit 1; fi
echo "VERT"
