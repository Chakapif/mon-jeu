# Grands modèles des mondes

| Fichier | Origine |
|---|---|
| `statue_gothique.glb` | https://polyhaven.com/a/gothic_statue (Benny Weimer, CC0), allégée |
| `pierre_levee.glb` | « Boscawen-Ûn stone, St Buryan, Cornwall, UK » par Francesco Giuri, Ivan Ferrari et Alfonsina Pagano, **CC-BY 4.0**, https://zenodo.org/records/21870792 ; allégée, coupée et redressée |
| `falaise_fracturee*`, `falaise_blocs*` | https://polyhaven.com/a/namaqualand_cliff_02 et https://polyhaven.com/a/namaqualand_cliff_01 (Poly Haven, CC0), allégées ; `_loin` : de loin ; `_collision` : ce qui bloque. Placées par `outils/mondes/defile.py` |
| `pic_glace.glb`, `pic_glace_couleur.webp`, `pic_glace_relief.webp` | le Cervin, **© swisstopo** (mention obligatoire), hauteurs swissALTI3D et photo SWISSIMAGE ; 2 400 triangles, sans ombre ni collision : décor lointain |
| `volcan.glb`, `volcan_couleur.webp`, `volcan_relief.webp` | le mont Saint Helens, relief 3DEP et photo NAIP, domaine public : `Credit: U.S. Geological Survey` ; bords rabattus, allégé (3 000 triangles), étiré en hauteur, sans ombre ni collision : décor lointain |
| `montagne_lointaine.gdshader` | fait ici : la brume d'une montagne plus loin que la fin du brouillard de la carte |
| `fumee_bouffees.webp`, `fumee_lointaine.gdshader` | faits ici : quatre bouffées de fumée calculées, et leur matière pour `GPUParticles3D` |
| `roches/falaise_fracturee.glb`, `roches/falaise_blocs.glb` | les mêmes scans que `falaise_fracturee.glb` et `falaise_blocs.glb`, avec leur forme simple dedans (`Forme-colonly`) ; leurs images sont celles du défilé |
| `roches/falaise_grise*` | https://polyhaven.com/a/coastal_cliff_02 (Poly Haven, CC0), allégée |
| `roches/paroi_strates*` | https://polyhaven.com/a/rock_face_02 (Poly Haven, CC0), allégée |
| `roches/rochers_1*`, `roches/rochers_2*` | https://polyhaven.com/a/rock_moss_set_01 et https://polyhaven.com/a/rock_moss_set_02 (Poly Haven, CC0), allégés |
| `roches/tronc_mort*` | https://polyhaven.com/a/dead_tree_trunk_02 (Poly Haven, CC0), allégé |
| `roches/neige_*.tres`, `roche_scan.gdshader`, `poudre_de_neige.gdshader` | faits ici (`outils/mondes/col_enneige.py`) : la roche scannée, son grain de près, la neige sur ce qui regarde le ciel ; la neige au vent |
| `roches/lave_couleur.webp`, `lave_relief.webp`, `lave_hauteur.webp` | « Lava001 », https://ambientcg.com/a/Lava001 (Lennart Demes, ambientCG, CC0), réduites |
| `roches/lave_*.tres`, `coulee_de_lave.gdshader` | faits ici (`outils/mondes/canyon_de_lave.py`) : les roches brûlées, la cendre dessus ; la coulée, croûte et fissures en fusion |
| `roches/paroi_ecailles*` | https://polyhaven.com/a/mountainside (Poly Haven, CC0), allégée |
| `roches/stalactites.glb`, `stalagmites.glb`, `colonne.glb` | faits ici, sans modèle extérieur (brouillons de `chantier-paysages-nord-brouillons`) |
| `caverne_au_lac.glb`, `roches/grotte_*.tres`, `eau_de_grotte.gdshader`, `chute_d_eau.gdshader` | faits ici (`outils/mondes/caverne_au_lac.py`) : le sol, la voûte et le flanc de la caverne ; l'eau noire du lac, la cascade |
