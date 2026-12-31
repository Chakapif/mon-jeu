# D'où viennent les objets réalistes

- **Les formes** : faites pour ce jeu par les scripts Blender de `outils/objets/`. Aucun modèle de Sketchfab, d'Objaverse ni d'un autre site.
- **Une exception** : `coffre_ferronnerie.glb` est le « Treasure Chest » de Poly Haven (https://polyhaven.com/a/treasure_chest), agrandi et éclairci par `outils/objets/meubles.py`. CC0.
- **Le village vide** (quête 3), tous de Poly Haven, CC0 (licence et auteurs lus sur leurs pages et sur api.polyhaven.com le 31 décembre 2026) : `village_tabouret.glb`, « Wooden Stool 01 » de Kuutti Siitonen (https://polyhaven.com/a/wooden_stool_01) ; `village_assiette.glb`, « Carved Wooden Plate » de Jan Martens (https://polyhaven.com/a/carved_wooden_plate) ; `village_gobelet.glb`, un des « Brass Goblets » de Tina (https://polyhaven.com/a/brass_goblets) ; `village_bol.glb`, « Wooden Bowl 02 » de Kuutti Siitonen (https://polyhaven.com/a/wooden_bowl_02) ; `village_bougeoir.glb`, « Wooden Candlestick » de Josh Dean (https://polyhaven.com/a/wooden_candlestick), allégé à 4000 triangles. Images réduites à 512 pixels par `outils/plus_de_cartoon/prendre_polyhaven.py`.
- **Les matières** (`matieres/`) : images de Poly Haven, recolorées par `outils/objets/forge.py`. CC0. Les images d'origine, leurs pages et leurs auteurs sont dans `banque/polyhaven/objets/SOURCES.md`.

Pour tout refaire : `outils/objets/fabriquer.py`, puis `outils/objets/ranger.py`.
