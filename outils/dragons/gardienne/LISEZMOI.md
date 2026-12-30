# Cethiel, vieille gardienne : premier jet (30/12)

Base : « Four Legged Predator » de timsblends, CC-BY 4.0, https://sketchfab.com/3d-models/7f68f9daa698433299092bfecaae4e9e
(contrôle de licence et NoAI fait le 30/12). Le modèle n'est pas encore dans le jeu : ces scripts fabriquent les vues.

Il faut le module Python `bpy` (Blender), `numpy` et `Pillow`. `GLB` = le fichier du prédateur.

1. `python3 peau_brute.py GLB peau.npz` : pose de repos (Idle, 0 s) calculée directement depuis le squelette.
   L'import glTF de Blender casse ce squelette (échelles et pose fausses) : on ne s'en sert que pour les matières.
2. `python3 construire.py -- GLB peau.npz idle idle.blend` : maillage fixe, 15 m de long, métal retiré.
3. `python3 gardienne.py -- idle.blend gardienne.blend 2048` : peau de pierre cuite dans de nouvelles images
   (gris, ventre clair, dos sombre, une teinte par écaille, mousse sur le dessus, peau neuve, griffures),
   une corne entière et une cassée, plaques d'os en rangs, yeux ternes dont un voilé.
4. Vues : `python3 vues.py -- gardienne.blend vues/g "" 0 15` (face, profil, trois-quarts, tête).
   Au bord de l'eau avec le héros : `python3 lac.py -- gardienne.blend assets/heros_realiste/rodeur.glb vues/lac`.
5. Marche : `python3 marche.py GLB "rig|walk" walk.npz 16`, puis
   `VUES=profil,trois_quarts python3 rendre_marche.py -- gardienne.blend peau.npz walk.npz vues/m`.

Choix provisoires : toutes les couleurs, la place et la forme des cornes, des plaques et des cicatrices.
Restent : pattes avant plus courtes, lèvres sur les dents (une dent dépasse au coin), squelette du jeu et dix gestes,
marche lourde de 7 m en 1,4 s.
