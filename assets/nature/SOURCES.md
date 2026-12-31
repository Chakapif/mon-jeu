# Haute lande froide : arbres et rochers de la carte d'essai

Tout vient de [Poly Haven](https://polyhaven.com), en CC0 1.0 (domaine public, crédit non
obligatoire). Pages consultées le 2026-12-28. Les modèles d'origine ont des centaines de milliers
de triangles : ils sont refaits ici en versions légères, avec nos outils.

| Fichiers | Original | Ce qui change |
|---|---|---|
| `sapin_fin*`, `panneaux` | https://polyhaven.com/a/fir_tree_01 | branches posées à plat sur des panneaux, tronc et racines refaits |
| `pin_vieux*`, `pin_fin*`, `panneaux` | https://polyhaven.com/a/pine_tree_01 | idem |
| `mort_vieux*`, `mort_fin*`, `buisson_nu` | les branches nues des deux arbres ci-dessus | idem |
| écorces de `arbres` | https://polyhaven.com/a/bark_brown_02, https://polyhaven.com/a/pine_bark, https://polyhaven.com/a/bark_willow_02 | réunies avec les branches dans une seule image |
| `bloc_*`, `menhir_*`, `rocher*` | https://polyhaven.com/a/rock_moss_set_01 | allégés, étirés à la taille des anciens rochers |
| `caillou_*`, `caillou*` | https://polyhaven.com/a/rock_moss_set_02 | allégés |
| `souche*` | https://polyhaven.com/a/tree_stump_01 | allégée |
| `tronc_fin`, `tronc*` | https://polyhaven.com/a/dead_tree_trunk | allégé |
| `bloc_d*` | https://polyhaven.com/a/rock_face_02 | allégé, à la taille de `bloc_a` (`outils/poseur/nature_formes.py`) |
| `caillou_d*` | https://polyhaven.com/a/namaqualand_boulder_02 | allégé, à la taille de `caillou_c` |
| `souche_b*` | https://polyhaven.com/a/tree_stump_02 | allégée |
| `racines_a*` | https://polyhaven.com/a/root_cluster_01 | allégées |
| `tronc_b*` | https://polyhaven.com/a/dead_tree_trunk_02 | allégé |
| `branches*` | https://polyhaven.com/a/dry_branches_medium_01 | deux branches, allégées |
| `fougere*` | https://polyhaven.com/a/fern_02 | trois touffes, allégées |
| `ortie*` | https://polyhaven.com/a/nettle_plant | deux pieds, allégés |
| `herbe_folle_a*` | https://polyhaven.com/a/weed_plant_02 | un pied, allégé |
| `ile_a*`, `ile_b*`, `ile_c*` | https://polyhaven.com/a/island_tree_01, https://polyhaven.com/a/island_tree_02, https://polyhaven.com/a/island_tree_03 | feuilles photographiées en panneaux, tronc allégé (`outils/poseur/feuillus_vues.py`, puis `feuillus.py`) |
| `jeune_a*` | https://polyhaven.com/a/tree_small_02 | idem |
| `lichen*` | https://polyhaven.com/a/lichen_rock | WebP |
| `sous_bois*` | https://polyhaven.com/a/withered_grass | WebP, 1024 points |
| `lande` | https://polyhaven.com/a/aerial_rocks_04 | idem |
| `terre_battue` | https://polyhaven.com/a/rocky_trail | idem |
| `herbe` | https://polyhaven.com/a/grass_medium_01, https://polyhaven.com/a/grass_medium_02 | quatre touffes réunies dans une image, couleurs séchées |
| `muraille_*` | calculés par `outils/nature/muraille.py`, sans modèle d'origine | pans, tours, coins, arche et porte ; leur pierre est celle du château, `assets/chateau_nord/` |
| `variation.png` | calculé par `outils/nature/variation.py`, sans original | larges taches claires et sombres, répétées tous les 128 m |
| `masque.png` | calculé par `outils/nature/masque.py`, sans original | un point par mètre de carte : chemins, herbe, usure, distance aux arbres |
| `rides.png` | calculée par `outils/nature/rides.py`, sans original | les rides du vent sur l'eau |

`*_leger` : la version vue de plus loin (celle des rochers est faite par `outils/nature/legers.py`) ; `*_loin` : deux panneaux croisés ; `*_ombre` : une
silhouette pleine, jamais vue, qui fait l'ombre. Les distances sont dans
`scripts/bdd/data/nature.json`.

## Vérifier l'origine

`originaux.txt` donne chaque fichier pris chez Poly Haven, avec sa page et son empreinte MD5. Les outils qui en
font les modèles du jeu sont dans `outils/nature/`. Un dossier de travail, hors du dépôt, est donné par la variable
`NATURE_TRAVAIL` ; il contient `sources/<nom Poly Haven>/`, `brouillons/` et `produits/`.

```
python3 prendre_ph.py 1k fir_tree_01 pine_tree_01 pine_bark bark_brown_02 bark_willow_02   # télécharge (rochers et souches : 2k)
python3 segmenter.py fir_tree_01 0 && python3 segmenter.py pine_tree_01 0                 # sépare les branches
python3 cuire.py fir_tree_01 0 62 16 150 && python3 cuire.py pine_tree_01 0 40 10 130     # les dessine à plat
python3 nues.py                                                                         # les branches mortes
python3 arbres.py '[1,2,3,4,8,9]' '[2,3,4,9]' && python3 ombres.py                      # arbres, image commune, ombres
python3 herbe.py && python3 eclaircir_herbe.py <entrée> <sortie>                        # les quatre touffes d'herbe
python3 petits.py && python3 rochers.py                                                 # rochers, souche, tronc (module bpy de Blender)
GLTFPACK=<chemin de gltfpack> python3 legers.py                                         # les gros rochers vus de loin
```

La carte « alpha » des arbres et de l'herbe se prend sur la même page et se range dans `sources/<nom>/alpha/`.
Les images sont ensuite converties en WebP (Pillow, qualité 88).

**Les fichiers `.glb` de ce dossier font foi** : ne pas les remplacer par une nouvelle fabrication sans la comparer.

Refait le 29 décembre sur une autre machine : rochers, souche et tronc à l'octet près ; sapins, arbres morts et buisson
nu de la même forme, avec leurs branches rangées ailleurs dans l'image. Les pins avaient des branches un peu différentes :
le regroupement des branches (`kmeans2`) change avec la version de SciPy. Celui des arbres du jeu est depuis enregistré
dans `outils/nature/grappes.json`, et `cuire.py` le lit au lieu de le recalculer.
