extends RefCounted
## =============================================================================
## calques.gd — Calques de collision 3D (noms dans project.godot, [layer_names])
## =============================================================================
## Valeurs binaires, pour les masques et les rayons. Les scènes écrivent les
## mêmes nombres dans leurs collision_layer / collision_mask.

const DECOR := 1          # terrain, murs, rochers, buissons ; le joueur aussi
const PERSONNAGES := 2    # corps des ennemis et des PNJ
const ARBRES := 4         # la caméra les traverse
const FEU := 16            # feu qui barre le passage : n'arrête que le joueur
const DOME := 32          # la limite du dôme magique : n'arrête que le joueur
const HERSE := 64         # la herse du château : n'arrête que les ennemis (devant_la_herse.gd)
const CLIC_PNJ := 128     # zones de clic des PNJ amicaux
## Créneaux et parapets des remparts : ils arrêtent les corps (héros, ennemis, PNJ), ni la vue,
## ni les flèches, ni les sorts. Un mur plein reste DECOR.
const CRENEAUX := 256
## Le terrain seul, en plus de DECOR. Posé par longue_vue.gd (carte d'essai) : le vol
## de MJ traverse tout le reste.
const SOL := 1 << 19

## Ce qui arrête un tir, une vue ou un personnage. La caméra, elle, ne regarde
## que DECOR.
const OBSTACLES := DECOR | ARBRES
## Ce qui arrête un corps qui marche : les obstacles, et les créneaux.
const CORPS := OBSTACLES | CRENEAUX
