extends Node
## =============================================================================
## bousculade.gd — Un choc envoie quelqu'un plus loin (charge, explosion...)
## =============================================================================
##     Bousculade.bousculer(cible, direction, 7.0, 0.8)
## Vaut pour le héros et pour les ennemis. Un mur arrête celui qui est projeté. Un
## gros, ou un ennemi qui se dit non repoussable (repoussable()), ne bouge pas.
## Un ennemi qui sait déjà reculer (repousser(), etourdir()) le fait lui-même.

const Etourdissement := preload("res://scripts/etourdissement.gd")
const CorpsLong := preload("res://scripts/corps_long.gd")
const NOM := "Bousculade"
const DUREE := 0.45  # secondes, quelle que soit la distance
const SAUT := 5.0    # m/s vers le haut : les pieds du héros quittent le sol

var _vitesse := Vector3.ZERO  # au départ ; elle tombe à zéro en DUREE
var _reste := 0.0


## Envoie [param cible] à [param metres] dans [param direction] (à plat). Renvoie
## faux si rien ne l'ébranle.
static func bousculer(cible: Node3D, direction: Vector3, metres: float, etourdit_s := 0.0) -> bool:
	var a_plat := Vector3(direction.x, 0.0, direction.z).normalized()
	if not cible is CharacterBody3D or cible.has_method("repoussable") and not cible.repoussable() \
			or "rayon_corps" in cible and cible.rayon_corps > 0.0:
		return false
	if cible.has_method("repousser"):
		cible.repousser(a_plat, metres)
		if etourdit_s > 0.0 and cible.has_method("etourdir"):
			cible.etourdir(etourdit_s)
		return true
	var elan := cible.get_node_or_null(NOM)
	if elan == null:
		elan = (load("res://scripts/bousculade.gd") as GDScript).new()
		elan.name = NOM
		cible.add_child(elan)
	elan._vitesse = a_plat * metres * 2.0 / DUREE
	elan._reste = DUREE
	elan.set_physics_process(true)
	if cible.is_in_group("joueur"):
		cible.velocity.y = SAUT
		Etourdissement.appliquer(cible, etourdit_s)
	return true


func _physics_process(delta: float) -> void:
	var corps := get_parent() as CharacterBody3D
	_reste -= delta
	if _reste <= 0.0:
		set_physics_process(false)
		return
	CorpsLong.glisser(corps, _vitesse * (_reste / DUREE) * delta)
