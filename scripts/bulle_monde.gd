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
const RAYON_ENTREE := 100.0
## Au-delà, on retire. L'écart avec l'entrée évite les va-et-vient à la limite.
const RAYON_SORTIE := 115.0
## Au-delà, ce qui est chargé mais tranquille ne calcule plus rien : ni
## déplacement, ni animation. La distance seule compte, jamais la caméra.
const RAYON_ACTIF := 40.0


## Faut-il que l'élément soit chargé, à cette distance du joueur, sachant
## qu'il l'est déjà ou non ?
static func doit_charger(distance: float, charge: bool) -> bool:
	return distance <= (RAYON_SORTIE if charge else RAYON_ENTREE)


## Distance à plat entre deux positions : la hauteur ne compte pas.
static func distance_a_plat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
