# Forteresse du Nord

Le château de la carte d'essai (`scenes/chateau_nord.tscn`). Les modèles sont dessinés pour ce
jeu par `outils/chateau_nord/forteresse.py` : ils suivent la licence du projet.

Les images viennent de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit non
obligatoire). Pages consultées les 2026-12-28 et 29. Versions 1K, teintées puis converties en WebP par
`outils/chateau_nord/matieres.py` ; les reliefs (`*_relief`, format OpenGL) font 512 pixels.

| Fichiers | Original | Mètres par image |
|---|---|---|
| `pierre`, `pierre_relief` (murs) | https://polyhaven.com/a/japanese_stone_wall | 3 |
| `moellon`, `moellon_relief` (pied des murs) | https://polyhaven.com/a/castle_wall_varriation | 3 |
| `ardoise`, `ardoise_relief` (toits, sans la rangée du faîte) | https://polyhaven.com/a/roof_slates_03 | 4 |
| `bois`, `bois_relief` | https://polyhaven.com/a/dark_wooden_planks | 2 |
| `sable`, `sable_relief` (sol de l'arène et de la cour, braises) | https://polyhaven.com/a/dry_mud_field_001 | 3 |
| `toile`, `toile_relief` (étals, mannequins) | https://polyhaven.com/a/hessian_230 | 0,5 |
| `cuir`, `cuir_relief` | https://polyhaven.com/a/brown_leather | 0,67 |

`sol_masque` (où sont l'eau, les passages et la paille de la cour), `sol_pas` (traces de bottes), `paille` et `paille_relief` (brins) sont
dessinées par `outils/chateau_nord/sol_images.py`.

`acier.tres` et `verre.tres` n'ont pas d'image : leur couleur est dans les points des modèles.

L'ombre des creux, la mousse et les coulures sont dans les couleurs de points des modèles.
