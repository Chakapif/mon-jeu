# Haute lande froide : arbres et rochers de la carte d'essai

Tout vient de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit non
obligatoire). Pages consultées le 2026-12-28. Les modèles d'origine ont des centaines de milliers
de triangles : ils sont refaits ici en versions légères, avec nos outils.

| Fichiers | Original | Ce qui change |
|---|---|---|
| `sapin_fin*`, `panneaux` | https://polyhaven.com/a/fir_tree_01 | branches posées à plat sur des panneaux, tronc refait |
| `pin_vieux*`, `pin_fin*`, `panneaux` | https://polyhaven.com/a/pine_tree_01 | idem |
| `mort_vieux*`, `mort_fin*`, `buisson_nu` | les branches nues des deux arbres ci-dessus | idem |
| écorces de `arbres` | https://polyhaven.com/a/bark_brown_02, https://polyhaven.com/a/pine_bark, https://polyhaven.com/a/bark_willow_02 | réunies avec les branches dans une seule image |
| `bloc_*`, `menhir_*`, `rocher*` | https://polyhaven.com/a/rock_moss_set_01 | allégés, étirés à la taille des anciens rochers |
| `caillou_*`, `caillou*` | https://polyhaven.com/a/rock_moss_set_02 | allégés |
| `souche*` | https://polyhaven.com/a/tree_stump_01 | allégée |
| `tronc_fin`, `tronc*` | https://polyhaven.com/a/dead_tree_trunk | allégé |
| `lichen*` | https://polyhaven.com/a/lichen_rock | WebP |
| `sous_bois*` | https://polyhaven.com/a/withered_grass | WebP, 1024 points |
| `lande` | https://polyhaven.com/a/aerial_rocks_04 | idem |
| `terre_battue` | https://polyhaven.com/a/rocky_trail | idem |
| `herbe` | https://polyhaven.com/a/grass_medium_01, https://polyhaven.com/a/grass_medium_02 | quatre touffes réunies dans une image, couleurs séchées |
| `muraille_*` | faits pour ce jeu (Python) | pans, tours, coins, arche et porte ; leur pierre est celle du château, `assets/chateau_nord/` |
| `variation.png` | fait pour ce jeu | larges taches claires et sombres, répétées tous les 128 m |
| `masque.png` | fait pour ce jeu | un point par mètre de carte : chemins, herbe, usure, distance aux arbres |

`*_leger` : la version vue de plus loin ; `*_loin` : deux panneaux croisés ; `*_ombre` : une silhouette
pleine, jamais vue, qui fait l'ombre. Les distances sont dans
`scripts/bdd/data/nature.json`.
