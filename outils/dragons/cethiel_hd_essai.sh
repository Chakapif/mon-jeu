#!/bin/sh
# Cethiel HD de bout en bout, dans un essai de la file :
#   cuisson par morceaux, peau posée sur le squelette du jeu (boss_hd.glb), point de la gueule dans
#   sa scène, import, test_cethiel_hd, photos au lac (avant / après, jour et nuit), images de galerie.
#   sh outils/dragons/cethiel_hd_essai.sh        (à la racine du projet ; rend hd_rapport/ et galerie/)
set -u
mkdir -p hd_rapport galerie hd_rapport/photos
J=hd_rapport/journal.txt
echo "== cuisson" > $J
FILS=${FILS:-16} sh outils/dragons/sculpture/cuire_par_morceaux.sh cethiel_hd .011 "$PWD/hd_travail" >> $J 2>&1 || { echo "ECHEC cuisson"; tail -30 $J; exit 1; }
cp hd_travail/sortie/*.jpg hd_rapport/ 2>/dev/null
echo "== peau sur le squelette" >> $J
python3 -I outils/dragons/resculpter.py hd_travail/sortie/cethiel_hd.glb assets/dragons/cethiel/boss_hd.glb > hd_rapport/resculpter.txt 2>&1 || { echo "ECHEC resculpter"; cat hd_rapport/resculpter.txt; exit 1; }
cat hd_rapport/resculpter.txt >> $J
python3 -I - <<'PY'
import re
t = open("hd_rapport/resculpter.txt").read()
v = re.search(r"GUEULE := \[([^\]]*)\]", t).group(1)
q = [x.strip() for x in v.split(",")]
v = ", ".join(q[i] for i in (0, 3, 6, 1, 4, 7, 2, 5, 8, 9, 10, 11))      # la scène écrit la base ligne par ligne
p = "scenes/boss_dragon_hd.tscn"
s = open(p).read()
s = re.sub(r"(\[node name=\"Gueule\"[^\n]*\ntransform = )Transform3D\([^)]*\)", lambda m: m.group(1) + "Transform3D(" + v + ")", s)
open(p, "w").write(s)
print("gueule :", v)
PY
# mêmes réglages d'import que la Cethiel resculptée (gestes en boucle, versions simples au loin)
sed -e 's/boss_resculpte/boss_hd/g' -e '/^uid=/d' -e '/^path=/d' -e '/^dest_files=/d' assets/dragons/cethiel/boss_resculpte.glb.import > assets/dragons/cethiel/boss_hd.glb.import
echo "== import" >> $J
godot --headless --path . --import >> hd_rapport/import.txt 2>&1
echo "== test" >> $J
godot --headless --path . -s res://scripts/test_cethiel_hd.gd > hd_rapport/test.txt 2>&1; echo "test : $?" >> hd_rapport/test.txt
echo "== photos" >> $J
xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --fixed-fps 60 --resolution 1280x720 --audio-driver Dummy -s res://outils/dragons/cethiel_hd_photos.gd -- "$PWD/hd_rapport/photos" > hd_rapport/photos.txt 2>&1
cp assets/dragons/cethiel/boss_hd* scenes/boss_dragon_hd.tscn hd_rapport/
python3 -I outils/dragons/cethiel_hd_galerie.py hd_rapport/photos galerie >> $J 2>&1
cp outils/dragons/cethiel_hd_fiche.md galerie/fiche.md
grep -h "OK\|ECHEC\|ÉCHECS\|test :" hd_rapport/test.txt | tail -40
grep -h "PHOTO\|ECHEC\|ERROR" hd_rapport/photos.txt | tail -25
tail -8 $J
ls -la galerie
