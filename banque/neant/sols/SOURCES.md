# neant/sols

Cinq sols de pierre dessinés pour une arène ronde de 52 m et mis de côté. Le sol retenu est dans
`assets/boss_final/neant` (`sol.webp`).

| Sol | Fichiers | Ce qu'on voit |
|---|---|---|
| les âges | `dalle_ages.gdshader`, `ages*.webp` | des morceaux de bâtiments de plusieurs époques, soudés |
| le verre | `dalle_verre.gdshader`, `verre*.webp`, `fissures*.webp` | une roche fondue, veinée, qui luit dans ses fentes |
| la roche | `dalle_roche.gdshader`, `fissures*.webp` | une roche noire et fendue |
| le parvis | `dalle_parvis.gdshader`, `parvis*.webp` | de grands pavés gravés en cercles |
| l'encre | `dalle_encre.gdshader`, `encre.webp` | une surface noire et mouvante |

**Matière à refaire avant usage** : `parvis.webp`, `parvis_relief.webp` et `ages_relief.webp`. Les gravures et le
cercle du milieu du parvis sont à redessiner dans `generateurs/parvis.py`, avec des motifs choisis à la main, puis les
trois images à refaire.

Tous partagent `dalle_neant.gdshaderinc` (le bord des trous, le ciel) et `matiere_dalle.gd`, qui les pose
sur `scripts/gestes/dalle.gd`. « roche » et « relief » : `roche.webp` et `roche_relief.webp` du même dossier
d'assets. Les images viennent de `generateurs/` : `textures.py` (fissures, encre), `parvis.py`, puis `trois.py`.
Pour s'en servir : copier le shader, l'include et le script dans `scripts/boss_final/decor`, les images dans
`assets`, et laisser Godot les importer.

| Fichier | D'où il vient | Licence |
|---|---|---|
| `fissures*.webp`, `encre.webp`, `parvis*.webp`, `verre*.webp` | calculés par `generateurs/` | celle du projet |
| `ages*.webp` | assemblés à partir de cinq textures de Poly Haven, ci-dessous | CC0 1.0 |

Textures prises sur https://polyhaven.com le 2026-12-28, CC0 1.0 (crédit non obligatoire) :

- « Castle Brick Broken 06 », Rob Tuytel : https://polyhaven.com/a/castle_brick_broken_06
- « Floor Pattern 02 », Rob Tuytel : https://polyhaven.com/a/floor_pattern_02
- « Large Sandstone Blocks 01 », Rob Tuytel : https://polyhaven.com/a/large_sandstone_blocks_01
- « Medieval Blocks 05 », Rob Tuytel : https://polyhaven.com/a/medieval_blocks_05
- « Monastery Stone Floor », Amal Kumar : https://polyhaven.com/a/monastery_stone_floor
- « Dark Rock », Amal Kumar : https://polyhaven.com/a/dark_rock

CC0 1.0 : https://creativecommons.org/publicdomain/zero/1.0/
