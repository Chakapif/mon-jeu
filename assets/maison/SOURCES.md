# La maison à construire, en bois, torchis, pierre, chaume et rondins

Les modèles (`.glb`) sont fabriqués par nous avec `outils/maison/fabriquer.py`. Les images
viennent de photos de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit
non obligatoire), licence et pages lues le 2026-12-29. Couleurs changées, images réduites et
converties en WebP par `outils/maison/matieres.py` ; `*_relief` : format OpenGL.

| Fichiers | Original | Auteur |
|---|---|---|
| `bois` | https://polyhaven.com/a/rough_wood | Rob Tuytel |
| `planches` | https://polyhaven.com/a/dark_wooden_planks | Amal Kumar |
| `torchis` (une bande de l'image) | https://polyhaven.com/a/yellow_plaster_02 | Rob Tuytel |
| `chaume` | https://polyhaven.com/a/thatch_roof_angled | Rob Tuytel, Dimitrios Savva |
| `muret` | https://polyhaven.com/a/rustic_stone_wall_02 | Amal Kumar |
| `roche` | https://polyhaven.com/a/mossy_rock | Rob Tuytel |
| `bardeaux` | https://polyhaven.com/a/roof_slates_02 | Rob Tuytel |

Refaire : `python3 outils/maison/matieres.py <photos 1k>`, puis `python3 outils/maison/fabriquer.py`
(numpy et Pillow). Quel habit est montré, tailles des images et couleurs : `scripts/bdd/data/habits_maison.json`.
