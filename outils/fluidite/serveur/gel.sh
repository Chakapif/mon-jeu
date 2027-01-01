#!/bin/bash
# gel.sh <outils> <liste des fichiers> : l'essai (rouge sans la réparation), puis : le texte est-il dessiné avant l'arrêt de l'image ? Depuis le dépôt, puis dans un jeu exporté.
O=$1; L=$2; export PHOTOS=$PWD/sortie; mkdir -p outils/fluidite sortie z; cp "$O"/photo_passage.gd "$O"/passage_gel.gd outils/fluidite/
essai() { timeout 900 godot --headless --fixed-fps 60 --path . -s res://scripts/test_passage_de_carte.gd > "t-$1.txt" 2>&1; echo "== $1 : code $?"; grep -aE "^\[ECHEC\]|long chargement|ignoré|=== PASSAGE|SCRIPT ERROR|Parse Error" "t-$1.txt" | cut -c1-200; }
cp scripts/passage_de_carte.gd garde.txt; sed -i 's/images = 0 if _carte_neuve(arbre) else images + 1/images += 1/' scripts/passage_de_carte.gd; essai sans-la-reparation; cp garde.txt scripts/passage_de_carte.gd; essai apres
export XDG_DATA_HOME=$PWD/donnees-gel; mkdir -p "$XDG_DATA_HOME"
timeout 2000 godot --path . --resolution 1280x720 --audio-driver Dummy --rendering-method gl_compatibility -s res://outils/fluidite/passage_gel.gd > t.txt 2>&1; echo "dépôt : code $?"; grep -aE "^GEL|SCRIPT ERROR|Parse Error" t.txt | cut -c1-420
mkdir sortie/depot; mv sortie/gel-*.png sortie/depot/; unset XDG_DATA_HOME; rm -rf outils/fluidite
export MODELES_EXPORT=$(ls "$BANQUE"/*/Godot_v4.8-stable_export_templates.tpz | head -1)
python3 -I outils/livraison/fabriquer.py linux z --version essai-gel --liste "$L" --sans-essai > sortie/fabriquer.txt 2>&1; echo "fabriquer : code $?"
Z=$(find z -name "*-linux.zip" | head -1)
# Le premier tour du pilote seulement ; la photo entre comme lui, par override.cfg, et n'est pas dans le paquet.
python3 - "$O" "$PHOTOS" <<'P'
import re, sys
o, photos = sys.argv[1:]
t = open("outils/livraison/essayer_paquet.sh", encoding="utf8").read()
for a, b in (("second", "c2"), ("cartes", "c3"), ("avancee", "c4"), ("avancee-relue", "c5")):
    t = re.sub(rf"(?m)^lancer {a} .*$", f"{b}=0", t)
t = t.replace('cp "$ici/pilote_paquet.gd" "$neuf/pilote_paquet.gd"', f'cp "$ici/pilote_paquet.gd" "$neuf/pilote_paquet.gd"; cp {o}/photo_passage.gd "$neuf/photo_passage.gd"')
t = re.sub(r"(?m)^printf '\[autoload\].*$", lambda m: 'printf \'[autoload]\\n\\nPhoto="*%s"\\nPilote="*%s"\\n\' "$neuf/photo_passage.gd" "$neuf/pilote_paquet.gd" > "$dossier/override.cfg"', t)
t = t.replace("exec env -i ", f"exec env -i PHOTOS={photos} ")
open("outils/livraison/essayer_gel.sh", "w", encoding="utf8").write(t)
P
bash outils/livraison/essayer_gel.sh "$Z" sortie/rapport 2>&1 | grep -E "BILAN|ECHEC|premier" | cut -c1-260; grep -ahE "^GEL|SCRIPT ERROR" sortie/rapport/premier.txt | cut -c1-420
mkdir sortie/exporte; mv sortie/gel-*.png sortie/exporte/; for d in depot exporte; do for f in sortie/$d/*.png; do [ -e "$f" ] && magick "$f" -quality 85 "${f%.png}.jpg"; done; done; ls -l sortie/depot sortie/exporte
