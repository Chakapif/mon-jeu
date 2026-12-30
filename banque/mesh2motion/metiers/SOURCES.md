# mesh2motion/metiers

`fixing-kneeling.glb` et `hammering.glb` : les mouvements « Fixing_Kneeling » et « Hammering » du projet
Mesh2Motion, pris le 2026-12-30 dans
https://github.com/Mesh2Motion/mesh2motion-app (révision `342da14956893dab0d2a4687588c2ce09f423e01`,
`static/assets/human/animations/`).

- Auteur : Mesh2Motion et ses contributeurs.
- Licence : CC0 1.0 (« All 3d models, blend files, rigs, animations », fichier `LICENSE-CC0.MD` du dépôt).
- Changement : décompressé avec `gltfpack` pour que Godot les lise.

`assets/metiers/gestes_metiers.res` en vient, écrit pour le squelette du héros par
`outils/gestes/fabriquer_gestes.gd` (branche « gestes réalistes »), avec ces recettes :
`"Depecer": {"duree": 6.4, "boucle": true, "raccord": 0.3, "prises": [{"prise": "mesh2motion/metiers/fixing-kneeling.glb", "reperes": [[0, 0], [6.4, 6.4]]}]}`
`"Forger": {"duree": 0.95, "prises": [{"prise": "mesh2motion/metiers/hammering.glb", "reperes": [[0, 0.05], [0.35, 0.4], [0.95, 0.95]]}]}`
