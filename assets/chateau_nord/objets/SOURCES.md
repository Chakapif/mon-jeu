# Objets de la cour de la Forteresse du Nord

## Les armes de l'étal d'Isaure

En CC0 1.0 (domaine public, crédit non obligatoire), de [Poly Haven](https://polyhaven.com).

| Fichier | Page |
|---|---|
| `epee.glb` | https://polyhaven.com/a/antique_estoc |
| `hache.glb` | https://polyhaven.com/a/wooden_axe |
| `hache_longue.glb` | https://polyhaven.com/a/wooden_axe_03 |
| `dague.glb` | https://polyhaven.com/a/ornate_medieval_dagger |
| `marteau.glb` | https://polyhaven.com/a/ornate_war_hammer |
| `ecu.glb` | https://polyhaven.com/a/kite_shield |

## Les autres objets

Tous sont en [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) : **l'auteur doit être crédité**
(voir aussi `assets/CREDITS.md`). Les fichiers viennent du jeu de données
[Objaverse](https://huggingface.co/datasets/allenai/objaverse), qui donne la licence de chaque
modèle de Sketchfab. Fichiers et fiches consultés le 2026-12-28 ; licences relues sur les pages de Sketchfab le
2026-12-29.

| Fichier | Titre | Auteur | Page |
|---|---|---|---|
| `enclume.glb` | Asset02 Medieval Anvil | Margot D. (Winterll) | https://sketchfab.com/3d-models/f6123f83e46345ccac727e35d91392ee |
| `meule.glb` | Medieval Grindstone | Thangzy | https://sketchfab.com/3d-models/eb2ae5a1c1014ee989339ef8325ed804 |
| `soufflet.glb` | Asset04 Medieval Bellows | Margot D. (Winterll) | https://sketchfab.com/3d-models/87d4d2982108467d97b7e42ae9a04b20 |
| `brasero.glb` | Medieval Brazier | Sky_Hunter | https://sketchfab.com/3d-models/cff29e533e3a4298a5d112cf7bb2558c |
| `torche.glb` | Medieval Wall Torch | Kigha | https://sketchfab.com/3d-models/77db436da2844cbfb4dde0bb9b396835 |
| `crane.glb` | Deer Skull - Photoscan | Dmitry Schnein | https://sketchfab.com/3d-models/ebd6e5b589cf41929f4748cdd27c5129 |
| `tete_de_cerf.glb` | Deerhead | ncassab | https://sketchfab.com/3d-models/d28946e401a5474a8d63f2184704b5db |

Modifiés par `outils/chateau_nord/objets.py` : un seul maillage, moins de triangles pour la torche,
le crâne, la tête de cerf et les armes, images réduites à 512 pixels (256 pour la torche), taille en mètres. Les
couleurs du crâne et de la tête de cerf sont ternies.

## Le trône de pierre de la grande salle

`trone_de_pierre.glb` et `tentures.glb` sont faits ici, par `outils/chateau_nord/trone_de_pierre.py`
(blocs, dossier, pierres levées, estrade, marchepied, tentures), d'après l'image choisie le 30/12
(sujet « trone-du-nord »), sans image à eux : la pierre est celle des murs de la salle
(`../pierre_sans_uv.tres`, « Japanese Stone Wall », Poly Haven, CC0), la toile des tentures celle des
étals teinte (`../tenture.tres`, « Hessian 230 », Poly Haven, CC0). Les deux braseros devant sont
`brasero.glb` (Sky_Hunter, plus haut).
