extends RefCounted
## =========================================================================
## bulle_monde.gd — Rayon de la « bulle » chargée autour du joueur
## =========================================================================
## Seul ce qui est proche du joueur existe dans la scène. Ce fichier est le
## seul endroit où ces rayons sont réglés (valeurs provisoires) ; les ennemis
## et le décor le lisent :
##
##     const Bulle := preload("res://scripts/bulle_monde.gd")
##
##     charge = Bulle.doit_charger(distance, charge)

## Mètres (à plat) : en deçà, on charge.
const RAYON_ENTREE := 50.0
## Au-delà, on retire. L'écart avec l'entrée évite les va-et-vient à la limite.
const RAYON_SORTIE := 60.0
## Les ennemis, eux, arrivent de plus loin : à 50 m, on les voit apparaître.
const RAYON_ENTREE_ENNEMIS := 80.0
const RAYON_SORTIE_ENNEMIS := 95.0
## Au-delà, ce qui est chargé mais tranquille ne calcule plus rien : ni
## déplacement, ni animation. La distance seule compte, jamais la caméra.
const RAYON_ACTIF := 50.0


## Faut-il que l'ennemi soit chargé, à cette distance du joueur, sachant
## qu'il l'est déjà ou non ?
static func doit_charger(distance: float, charge: bool) -> bool:
	return distance <= (RAYON_SORTIE_ENNEMIS if charge else RAYON_ENTREE_ENNEMIS)


## Distance à plat entre deux positions : la hauteur ne compte pas.
static func distance_a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
