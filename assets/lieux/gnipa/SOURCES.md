# Gnipa : d'où viennent les fichiers

Tout ce qui est scanné est en CC0 1.0 (domaine public, crédit non obligatoire).
Images réduites à 1024 ou 512 pixels et converties en WebP, reliefs au format OpenGL.

| Fichiers | Original |
|---|---|
| `neige`, `neige_relief` | https://polyhaven.com/a/snow_02 (Rob Tuytel) |
| `roche`, `roche_relief` | https://polyhaven.com/a/dark_rock (Amal Kumar) |
| `glace`, `glace_relief` | https://ambientcg.com/a/Ice001 (Lennart Demes) |
| `bois`, `bois_relief` | https://polyhaven.com/a/old_planks_02 (Rob Tuytel) |
| `fer`, `fer_relief` | https://polyhaven.com/a/rusty_metal_02 (Rob Tuytel) |
| `linceul`, `linceul_relief` | https://polyhaven.com/a/rough_linen (colormass, Rico Cilliers) |
| `ecailles.glb` | https://polyhaven.com/a/mountainside (Dario Barresi, Rico Cilliers), allégé |
| `blocs.glb` | https://polyhaven.com/a/namaqualand_cliff_01 (Jenelle van Heerden, Rico Cilliers), allégé |
| `grise.glb` | https://polyhaven.com/a/coastal_cliff_02 (Rob Tuytel), allégé |
| `strates.glb` | https://polyhaven.com/a/rock_face_02 (Dario Barresi, Rico Cilliers), allégé |
| `fracturee.glb` | https://polyhaven.com/a/namaqualand_cliff_02 (Dario Barresi, Rico Cilliers), allégé |
| `voute.glb` | https://polyhaven.com/a/coastal_cliff_01 (Rob Tuytel, Rico Cilliers), allégé |
| `rochers-1.glb` | https://polyhaven.com/a/rock_moss_set_01 (Kless Gyzen), allégé |
| `rochers-2.glb` | https://polyhaven.com/a/rock_moss_set_02 (Kless Gyzen), allégé |
| `tronc.glb` | https://polyhaven.com/a/dead_tree_trunk (Rob Tuytel), allégé |
| `bloc.glb` | https://polyhaven.com/a/boulder_01 (Rico Cilliers), allégé |
| `pierre-levee.glb` | https://polyhaven.com/a/moon_rock_01 (Greg Zaal, Rico Cilliers, Jenelle van Heerden, Dario Barresi), pris dans `banque/polyhaven/ruines`, tel quel : les six pierres de la cour, levées sur leur long côté |
| `roc-1.glb` | https://polyhaven.com/a/moon_rock_06 (Greg Zaal, Jenelle van Heerden, Rico Cilliers), pris dans `banque/polyhaven/ruines`, tel quel |
| `roc-2.glb` | https://polyhaven.com/a/moon_rock_05 (Greg Zaal, Rico Cilliers, Jenelle van Heerden), pris dans `banque/polyhaven/ruines`, tel quel |

Faits pour le jeu : le navire, la cascade gelée (`rideau`), le maillon et le mort
assis (`linceul.glb`) sont modelés par `outils/mondes/pieces.py` (Blender) ; le pic de glace (`pic.glb`) est aussi une
forme faite par nous, sur une matière CC0 de Poly Haven ou d'ambientCG ; les scans sont allégés par `outils/mondes/leger.py` ;
`relief.exr`, `matieres.png` et `creux.png` (dans `assets/mondes/gnipa`) viennent de `outils/mondes/gnipa_relief.gd` ; `bruit.webp` est calculé.
