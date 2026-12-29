# La peau de Cethiel, sculptée par programme

`cethiel.py` décrit la bête : volumes, écailles, plaques, cornes, couleurs, os. Le reste est commun :
`moteur.py` (volumes et écailles), `commun.py` (gueule, dents, pattes), `fabrique.py` (peau et couleurs),
`finir.py` (maillage léger, images cuites, squelette).

1. Aperçu, une minute : `python3 fabrique.py cethiel forme .02`
2. Peau complète, quatre minutes et 8 Go de mémoire : `python3 fabrique.py cethiel tout .014`
   Résultat : `sortie/cethiel.glb`. `TEX=1024 GESTES=1` devant la commande : essai léger, avec des photos des gestes.
3. Pose sur le vrai squelette, avec les gestes d'origine : `python3 outils/dragons/resculpter.py <cethiel.glb>`,
   depuis la racine du jeu. Résultat : `assets/dragons/cethiel/boss_resculpte.glb`.

Il faut les modules Python `bpy` (Blender), `numpy`, `scipy`, `scikit-image` et `Pillow`.
