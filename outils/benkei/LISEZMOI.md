# Comment Benkei a été fait

Chaque script dit son usage sur sa première ligne. `ossature.py` et `gestes.py` tournent dans Blender, les autres avec
numpy, scipy, Pillow et numba.

1. `alleger.py` : l'original de Sketchfab passe à 60 000 triangles (il faut gltfpack).
2. `ossature.py` avec `mesures_benkei.json` : le squelette.
3. `gestes.py` : les gestes réalistes, recopiés sur ce squelette.
4. `benkei2.py` : les poings fermés, les repères des mains, et les gestes `ecrase`, `ramasse`, `lance`.
5. `arsenal.py` : les armes. `bronze.py` : le bronze assombri.
6. `tete_extraite.py` sur l'original, puis `tete_posee.py` : l'allégement avait déchiré le visage autour du nez. La tête
   d'origine reprend sa place, au même endroit et avec la même image. `tete_origine.py` : les fonctions communes.

`voir.py` dessine un geste sans carte graphique ; `alleger.py` lit l'original dans le dossier `$BANQUE`.

Le modèle rangé dans `banque/boss/benkei` est celui des images acceptées, avec le visage réparé. `arsenal.py` a été retouché juste après
(pointes de la masse) : relancé, il donne un métal un peu plus rouillé.
