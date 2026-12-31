#!/bin/bash
# Les quatre portraits demandés par la galerie : 1200 points, nets. La cape : le Sorcier habillé (sinon le fichier seul).
P=sortie/lot7/portraits; mkdir -p $P
C=sortie/hab7/62.scn; [ -f $C ] || { echo "CAPE : pas habillée, fichier seul"; C=assets/boss_final/roi_dechu/roi_dechu.glb; }
python3 outils/photo_modeles/photo_modeles.py --case=1200x1200 --sans-temoin --separees --clair $P/p.jpg assets/habitants/thibault.glb:anim=Idle@0.5:angle=0:zoom=5.5:vise=0.93:nom=Thibault assets/habitants/maelle.glb:anim=Idle@0.5:angle=0:zoom=5.5:vise=0.93:nom=Maelle assets/habitants/isaure.glb:anim=Idle@0.5:angle=0:zoom=5.5:vise=0.93:nom=Isaure $C:angle=200:zoom=1.3:vise=0.55:nom=Cape_du_Sorcier
mv $P/p-1.jpg $P/tete_thibault.jpg; mv $P/p-2.jpg $P/tete_maelle.jpg; mv $P/p-3.jpg $P/tete_isaure.jpg; mv $P/p-4.jpg $P/cape_sauron.jpg; ls -la $P
