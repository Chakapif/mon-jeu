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
const AMICAUX := 64       # marchands, Maëlle : en plus de PERSONNAGES, pour arrêter les ennemis
const CLIC_PNJ := 128     # zones de clic des PNJ amicaux
## Le terrain seul, en plus de DECOR. Posé par longue_vue.gd (carte d'essai) : le vol
## de MJ traverse tout le reste.
const SOL := 1 << 19

## Ce qui arrête un tir, une vue ou un personnage. La caméra, elle, ne regarde
## que DECOR.
const OBSTACLES := DECOR | ARBRES
## Ce qui arrête le corps d'un ennemi. Jamais PERSONNAGES : ils se traversent entre eux, et
## se chercher pour s'exclure un par un ralentissait les foules. Les
## gros (boss, éléphant : 65 dans leurs scènes) traversent aussi les arbres.
const MASQUE_ENNEMI := OBSTACLES | AMICAUX
