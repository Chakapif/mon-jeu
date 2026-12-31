# La maison à construire : ferme de rondins, de pierre et de bardeaux

Les modèles (`.glb`) sont fabriqués par nous avec `outils/maison/fabriquer.py`. Les images
viennent de photos de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit
non obligatoire), licence et pages lues le 2026-12-29. Couleurs changées, images réduites et
converties en WebP par `outils/maison/matieres.py` ; `*_relief` : format OpenGL.

| Fichiers | Original | Auteur |
|---|---|---|
| `bois` | https://polyhaven.com/a/rough_wood | Rob Tuytel |
| `planches` | https://polyhaven.com/a/dark_wooden_planks | Amal Kumar |
| `muret` | https://polyhaven.com/a/rustic_stone_wall_02 | Amal Kumar |
| `roche` | https://polyhaven.com/a/mossy_rock | Rob Tuytel |
| `bardeaux` | https://polyhaven.com/a/roof_slates_02 | Rob Tuytel |

`lit.glb` : « Gothic Bed 01 » de Kirill Sannikov, https://polyhaven.com/a/GothicBed_01, en CC0 1.0
(auteur et licence relus sur la page le 29 décembre 2026). Allégé de 18 745 à 6 000 triangles, images éclaircies ;
drap et oreiller repeints en lin usé. `couverture.glb` : faite pour le jeu, avec les laines de `assets/objets/matieres`
(« Hessian 380 », Poly Haven, CC0). Les deux par `python3 outils/maison/literie.py <lit.glb d'origine>`.

`lanterne_de_bois.glb` : « Wooden Lantern 01 » de James Ray Cock, https://polyhaven.com/a/wooden_lantern_01, en CC0 1.0
(auteur et licence lus sur Poly Haven le 31 décembre 2026). Allégée de 8 321 à 900 triangles, images réduites à 512,
accrochée par son anse là où pendait l'ancienne `lanterne.glb` (qui reste) : `outils/remplacements/objets.py`.

Refaire : `python3 outils/maison/matieres.py <photos 1k>`, puis `python3 outils/maison/fabriquer.py`
(numpy et Pillow). Tailles des images et couleurs : `scripts/bdd/data/habits_maison.json`.
