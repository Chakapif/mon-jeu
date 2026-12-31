#!/bin/bash
# Les quatre portraits demandés par la galerie : 1200 points, nets, lumière du studio.
# portraits_galerie.sh <dossier> <dossier des .scn habillés> <rang thibault> <rang maelle> <rang isaure> <rang du Sorcier>
P=$1; H=$2; mkdir -p $P
choisir() { if [ -f $H/$1.scn ]; then echo $H/$1.scn; else echo "PORTRAIT : $2 pas habillé, fichier seul" >&2; echo $2; fi; }
T=$(choisir $3 assets/habitants/thibault.glb); M=$(choisir $4 assets/habitants/maelle.glb); I=$(choisir $5 assets/habitants/isaure.glb)
C=$(choisir $6 assets/boss_final/roi_dechu/roi_dechu.glb)
TETE=":anim=Idle@0.5:angle=0:zoom=5.5:vise=0.93"  # Isaure : sa lance allonge le modèle, la tête est plus bas
python3 outils/photo_modeles/photo_modeles.py --case=1200x1200 --sans-temoin --separees --studio $P/p.jpg $T$TETE:nom=Thibault $M$TETE:nom=Maelle $I:anim=Idle@0.5:angle=15:zoom=6:vise=0.78:nom=Isaure $C:angle=200:zoom=1.3:vise=0.55:nom=Cape_du_Sorcier
mv $P/p-1.jpg $P/tete_thibault.jpg; mv $P/p-2.jpg $P/tete_maelle.jpg; mv $P/p-3.jpg $P/tete_isaure.jpg; mv $P/p-4.jpg $P/cape_sauron.jpg; ls -la $P
