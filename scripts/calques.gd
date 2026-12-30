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
const CLIC_PNJ := 128     # zones de clic des PNJ amicaux
## Les créneaux des remparts : ils arrêtent les corps (héros, ennemis, habitants), ni la
## vue, ni les tirs, ni les sorts, ni la caméra. Forteresse du Nord (chateau_nord.tscn).
const CRENEAUX := 256
## Le terrain seul, en plus de DECOR. Posé par longue_vue.gd (carte d'essai) : le vol
## de MJ traverse tout le reste.
const SOL := 1 << 19

## Ce qui arrête un tir, une vue ou un personnage. La caméra, elle, ne regarde
## que DECOR.
const OBSTACLES := DECOR | ARBRES
