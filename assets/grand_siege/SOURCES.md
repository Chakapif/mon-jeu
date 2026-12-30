# Le grand siège

Dessiné pour ce jeu, sous la licence du projet :

| Fichiers | Fabriqués par |
|---|---|
| Les pièces de la forteresse, le bélier, l'échelle, les braseros (`.glb`, et leurs collisions en `.json`) | `outils/grand_siege/forteresse.py`, dans Blender |
| `foule_*.glb`, les silhouettes de l'armée au loin | `outils/grand_siege/foule.py` |
| `foule_plate.png`, les rangs du fond en images plates | `outils/grand_siege/foule_image.py` |
| `assets/mondes/grand_siege/relief.exr` et `matieres.png` | `outils/grand_siege/relief.py` |

`mantelet.glb`, `ratelier.glb`, `charrette.glb` et `tas_pierres.glb` sont bâtis pour ce jeu eux aussi, avec les matières [rock_surface](https://polyhaven.com/a/rock_surface), [rough_wood](https://polyhaven.com/a/rough_wood), [weathered_planks](https://polyhaven.com/a/weathered_planks) et [metal_plate_02](https://polyhaven.com/a/metal_plate_02) de Poly Haven (CC0).

Sauf ces images et ces parois, en CC0 1.0 (domaine public, crédit non obligatoire), pages consultées le 2026-12-29 :

| Fichiers | Original |
|---|---|
| `matieres/boue`, `boue_relief` | https://polyhaven.com/a/brown_mud_02 |
| `matieres/falaise`, `falaise_relief`, `grain` (ses grosses taches retirées, sa teinte rapprochée des parois) | https://ambientcg.com/a/Rock031 (Lennart Demes) |
| `eboulis/eboulis_1`, le tas de la brèche, monté à partir de rochers scannés | https://polyhaven.com/a/rock_moss_set_01 et https://polyhaven.com/a/rock_moss_set_02 |
| `falaises/falaise_1` à `falaise_3`, allégées à 4 000 triangles | https://polyhaven.com/a/coastal_cliff_01 |
| `falaises/falaise_4` et `falaise_5`, allégées à 4 500 triangles | https://polyhaven.com/a/coastal_cliff_02 |

Le garde de `garde/` n'est **pas** libre de droits : « Armored Guard Knight Rig », de DM-913, sous [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/), page https://sketchfab.com/3d-models/b7bba7eddb13470b88eb8b24531cb6b3 consultée le 2026-12-29. Lance retirée, allégé, terni par le jeu. Il faut citer son auteur, y compris dans le jeu distribué (`assets/CREDITS.md`).

Les cavaliers de l'aube (`cavaliers/`, et `cavaliers*` dans `assets/mondes/grand_siege/`), faits par `outils/grand_siege/cavalier.py` :

| Partie | Original |
|---|---|
| Le cheval et ses gestes (galop, cabré, attente) | Mesh2Motion et ses contributeurs, CC0 1.0, version 342da149 de https://github.com/Mesh2Motion/mesh2motion-app ; copie et preuve de licence dans `banque/mesh2motion/cheval/` |
| Le cavalier | le garde ci-dessus, de DM-913, CC-BY 4.0 : assis, allégé pour les rangs du fond |
| Housse, chanfrein, lance, fanion, cape | dessinés pour ce jeu, unis, sans emblème |

La pierre, le bois et les toits sont les matières de la Forteresse du Nord (`assets/chateau_nord/SOURCES.md`).

La catapulte de la cour basse (`catapulte.glb`, licence dans `catapulte_LICENCE.txt`) n'est **pas** libre de droits : « Medival Catapult », de Daniel Patyk (SirPytan), sous [CC-BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/) (pas d'usage commercial), page https://sketchfab.com/3d-models/medival-catapult-115b5f1895034365b8b34c495f6ee48d, choisie par l'utilisateur le 2026-12-30. Images réduites à 1024, mise à 5,5 m de long, son geste renommé « tir ». Il faut citer son auteur, y compris dans le jeu distribué (`assets/CREDITS.md`).
