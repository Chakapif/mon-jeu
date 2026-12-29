#!/usr/bin/env bash
# Sur le serveur : copie jetable, le GLB et une planche reviennent dans zz_corps/
set -eo pipefail; K=/tmp/kr; mkdir -p $K/rendus; cp -r outils sources bras $K/; export KR=$K FILS=${FILS:-8}; mkdir -p zz_corps
python3 $K/outils/bras_vivant.py 2>&1 | grep -v "^Info\|INFO" | tail -12 || exit 4; cp $K/bras/bras_vivant.glb zz_corps/; python3 $K/outils/corps_jeu.py 2>&1 | grep -v "^Fra\|^Info\|Saved" | tail -60 || exit 3; python3 $K/outils/voir_corps.py 2>&1 | grep "PHOTO\|PLANCHE\|Error\|line\|gestes" || true
cp $K/rendus/corps_poulpe.* $K/rendus/corps_planche.jpg zz_corps/; for i in $K/rendus/corps_{repos,face,bec,avaler,cri,blessure,mort}.png; do python3 -c "import sys; from PIL import Image; Image.open(sys.argv[1]).convert('RGB').save(sys.argv[2],quality=88)" $i zz_corps/$(basename $i .png).jpg; done
