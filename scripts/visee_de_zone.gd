extends RefCounted
## =============================================================================
## visee_de_zone.gd — Vers où part un coup de zone, et qui il peut toucher
## =============================================================================
## Partagé par les styles de Jeanzantest (pouvoirs.gd) et par l'arbre de talents de la
## carte d'essai (sorts_talents.gd). Ne décide de rien : il répond, l'appelant agit.

const Coulisses := preload("res://scripts/coulisses.gd")


## Là où regarde la caméra, à plat ; sinon devant le héros.
static func direction_de_la_camera(joueur: CharacterBody3D) -> Vector3:
	var camera := joueur.get_viewport().get_camera_3d()
	if camera != null:
		var avant := -camera.global_basis.z
		avant.y = 0.0
		if avant.length() > 0.05:
			return avant.normalized()
	return joueur.devant()


## Tous ceux qu'un coup de zone peut toucher. Une créature neutre ne se frappe
## que si on l'a désignée : un moulinet ne réveille pas le dragon.
static func atteignables(combat: Node) -> Array:
	var designe: Node3D = combat._cible_du_clic()
	return combat.get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e.est_vivant() and not Coulisses.y_est(e) \
			and not (e.has_method("hors_d_atteinte") and e.hors_d_atteinte()) \
			and (e == designe or not (e.has_method("est_neutre") and e.est_neutre())))


## Ceux qui sont dans l'éventail. Un gros corps compte dès que son bord y est.
static func devant(combat: Node, direction: Vector3, portee: float, demi_angle: float, hauteur: float) -> Array:
	var joueur: CharacterBody3D = combat.get_parent()
	return atteignables(combat).filter(func(e: Node3D) -> bool:
		if not combat._a_portee(e, portee, hauteur):
			return false
		var vers := e.global_position - joueur.global_position
		vers.y = 0.0
		if vers.length() < 0.6:
			return true
		var marge := atan2(maxf(combat._epaisseur(e), 0.4), vers.length())
		return vers.normalized().angle_to(direction) <= deg_to_rad(demi_angle) + marge)
