# D'où viennent les objets réalistes

- **Les formes** : faites pour ce jeu par les scripts Blender de `outils/objets/`. Aucun modèle de Sketchfab, d'Objaverse ni d'un autre site.
- **Une exception** : `coffre_ferronnerie.glb` est le « Treasure Chest » de Poly Haven (https://polyhaven.com/a/treasure_chest), agrandi et éclairci par `outils/objets/meubles.py`. CC0.
- **Les matières** (`matieres/`) : images de Poly Haven, recolorées par `outils/objets/forge.py`. CC0. Les images d'origine, leurs pages et leurs auteurs sont dans `banque/polyhaven/objets/SOURCES.md`.

Pour tout refaire : `outils/objets/fabriquer.py`, puis `outils/objets/ranger.py`.

## Remplaçants du marché

| Fichier | Original | Ce qui change |
|---|---|---|
| `objets/tonneau.glb` | « Wine Barrel 01 » (https://polyhaven.com/a/wine_barrel_01), James Ray Cock, Poly Haven, CC0 | allégé à 1 380 triangles, à la taille de l'ancien tonneau (`outils/remplacements/objets.py`) |
| `objets/caisse.glb` | « Wooden Crate 01 » (https://polyhaven.com/a/wooden_crate_01), James Ray Cock, Poly Haven, CC0 | deux caisses empilées en croix, allégées à 390 triangles chacune, à la taille de l'ancienne caisse (`outils/remplacements/objets.py`) |
