# Forteresse du Nord

Les tours du dôme de la carte d'essai (`tour_du_dome.glb`, `battant.glb`). Les modèles sont dessinés
pour ce jeu par `outils/chateau_nord/forteresse.py` : ils suivent la licence du projet.

Les images viennent de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit non
obligatoire). Pages consultées les 2026-12-28 et 29. Versions 1K, teintées puis converties en WebP par
`outils/chateau_nord/matieres.py` ; les reliefs (`*_relief`, format OpenGL) font 512 pixels.

| Fichiers | Original | Mètres par image |
|---|---|---|
| `pierre`, `pierre_relief` (murs) | https://polyhaven.com/a/japanese_stone_wall | 3 |
| `moellon`, `moellon_relief` (pied des murs) | https://polyhaven.com/a/castle_wall_varriation | 3 |
| `ardoise`, `ardoise_relief` (toits, sans la rangée du faîte) | https://polyhaven.com/a/roof_slates_03 | 4 |
| `bois`, `bois_relief` | https://polyhaven.com/a/dark_wooden_planks | 2 |

L'ombre des creux, la mousse et les coulures sont dans les couleurs de points des modèles. Le cristal
(`cristal.tres`) est une matière calculée par Godot, sans image.
