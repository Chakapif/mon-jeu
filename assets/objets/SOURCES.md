# D'où viennent les objets réalistes

- **Les formes** : faites pour ce jeu par les scripts Blender de `outils/objets/`. Aucun modèle de Sketchfab, d'Objaverse ni d'un autre site.
- **Une exception** : `coffre_ferronnerie.glb` est le « Treasure Chest » de Poly Haven (https://polyhaven.com/a/treasure_chest), agrandi et éclairci par `outils/objets/meubles.py`. CC0.
- **Les matières** (`matieres/`) : images de Poly Haven, recolorées par `outils/objets/forge.py`. CC0. Les images d'origine, leurs pages et leurs auteurs sont dans `banque/polyhaven/objets/SOURCES.md`.

Pour tout refaire : `outils/objets/fabriquer.py`, puis `outils/objets/ranger.py`.

## Remplaçants d'anciens objets (carte d'essai)

| Fichier | Original | Ce qui change |
|---|---|---|
| `objets/tonneau.glb` | « Wine Barrel 01 » (https://polyhaven.com/a/wine_barrel_01), James Ray Cock, Poly Haven, CC0 | allégé à 1 380 triangles, à la taille de l'ancien tonneau (`outils/remplacements/objets.py`) |
| `objets/caisse.glb` | « Wooden Crate 01 » (https://polyhaven.com/a/wooden_crate_01), James Ray Cock, Poly Haven, CC0 | deux caisses empilées en croix, allégées à 390 triangles chacune, à la taille de l'ancienne caisse (`outils/remplacements/objets.py`) |
| `objets/pierre_de_rocher.glb` | une des quatre pièces de « Rocks (4 pieces) » (https://sketchfab.com/3d-models/rocks-4-pieces-a3db6dd1c31b4c63a8ce372d470bdf5d), Kathrin&Christian (https://sketchfab.com/extracrispi), CC-BY 4.0, licence lue le 31/12/2026 dans le license.txt de l'archive | une seule pièce, allégée de 2 950 à 1 500 triangles, son quart de planche d'images réduit de 8 192 à 512 pixels, à la taille de l'ancienne pierre (`outils/remplacements/recadre.py`, `outils/remplacements/objets.py`) |
| `objets/piece_au_dragon.glb` | « Gold_dragon_coin_001_RAG » (https://sketchfab.com/3d-models/gold-dragon-coin-001-rag-6467afed3bce4317b326159e8eecbb87), RadioactiveAG (tHE gOD OF dEATHS, https://sketchfab.com/RadioactiveAG), CC-BY 4.0, licence lue le 31/12/2026 dans le license.txt de l'archive | sept pièces couchées en tas comme l'ancien, allégées à 460 triangles chacune, images réduites de 1 024 à 256, à la taille de l'ancien tas (`outils/remplacements/objets.py`) |
| `objets/livre_de_cuir.glb` | « Crimson Ledger » (https://sketchfab.com/3d-models/crimson-ledger-84e9932dd0274af3a2ad91f779b58cf0), mattruszala (https://sketchfab.com/mattruszala), CC-BY 4.0, licence lue le 31/12/2026 dans le license.txt de l'archive | ses 24 pièces réunies sous une matière, allégé de 167 136 à 3 000 triangles, images réduites de 2 048 à 512, mis debout à la taille de l'ancien livre (`outils/remplacements/objets.py`) |
