extends Node3D
## =============================================================================
## rochers_roulants.gd — Où sont les rochers qu'on fait rouler, et leur retour
## =============================================================================
## Système « rochers_roulants » (data/systemes.json), réglages et places dans
## data/rochers_roulants.json. Un rocher par place, en haut d'une pente ; loin de tous
## les héros, il y revient « retour_s » secondes après s'être arrêté.
##  - /rocher : t'emmène derrière le suivant, tous remis à leur place ;
##  - /rocher ici : en pose un devant toi.

const Calques := preload("res://scripts/calques.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const ROCHER := preload("res://scenes/essais/rocher_roulant.tscn")

var rochers: Array[Node3D] = []

var _reglages: Dictionary
var _suivant := 0
var _attente := 0.0


func _ready() -> void:
	set_physics_process(false)
	if not Catalogue.systeme_actif("rochers_roulants"):
		return
	_reglages = Catalogue.reglages_rochers_roulants()
	add_to_group("systeme_rochers_roulants")  # « rochers_roulants » : les rochers eux-mêmes
	Commandes.ajouter("rocher", "t'emmène derrière un rocher à pousser (ici : en pose un devant toi)", commande)
	await get_tree().physics_frame  # le sol doit exister
	for place: Dictionary in _reglages["places"]:
		var sol = sol_sous(place["x"], place["z"])
		if sol == null:
			push_warning("rochers_roulants.gd : pas de sol à la place « %s »" % place["nom"])
			continue
		_creer(sol).set_meta("vers", Vector3(place["vers_x"], 0.0, place["vers_z"]))
	set_physics_process(true)


## Le sol à cet endroit, sous le ciel ; null s'il n'y en a pas.
func sol_sous(x: float, z: float, depuis := 60.0) -> Variant:
	var requete := PhysicsRayQueryParameters3D.create(Vector3(x, depuis, z), Vector3(x, -20.0, z), Calques.DECOR)
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [heros.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(requete).get("position")


func commande(arguments: PackedStringArray) -> String:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		return "Personne sur la carte."
	if not arguments.is_empty() and arguments[0].to_lower() == "ici":
		return _poser_devant(heros)
	if rochers.is_empty():
		return "Aucun rocher sur cette carte."
	for rocher in rochers:
		rocher.revenir()
	var rocher := rochers[_suivant % rochers.size()]
	_suivant += 1
	_emmener(heros, rocher)
	return "Un rocher, une pente : clic droit dessus."


func _poser_devant(heros: CharacterBody3D) -> String:
	var devant := Vector3(sin(heros.cap), 0.0, cos(heros.cap))
	var point := heros.global_position + devant * (float(_reglages["rayon_m"]) + 2.5)
	var sol = sol_sous(point.x, point.z, heros.global_position.y + 6.0)
	if sol == null:
		return "Pas de sol devant toi."
	_creer(sol).set_meta("vers", point + devant * 10.0)
	return "Un rocher est posé devant toi."


func _creer(sol: Vector3) -> Node3D:
	var rocher: Node3D = ROCHER.instantiate()
	rocher.name = "GrosRocher%d" % (rochers.size() + 1)
	add_child(rocher)
	rocher.poser(sol, rochers.size() * 2.1)
	rochers.append(rocher)
	return rocher


# Derrière le rocher, face à la pente et à ce qui l'attend en bas.
func _emmener(heros: CharacterBody3D, rocher: Node3D) -> void:
	var sens: Vector3 = ((rocher.get_meta("vers") - rocher.maison()) * Vector3(1.0, 0.0, 1.0)).normalized()
	var point: Vector3 = rocher.maison() - sens * (float(_reglages["rayon_m"]) + 3.5)
	var sol = sol_sous(point.x, point.z)
	if heros.get_node_or_null("VolPlane") != null:
		heros.get_node("VolPlane").arreter()
	heros.global_position = (sol if sol != null else rocher.maison()) + Vector3.UP * 0.1
	heros.velocity = Vector3.ZERO
	heros.cap = atan2(sens.x, sens.z)
	heros.camera_rig.tourner(angle_difference(heros.camera_rig.rotation.y, heros.cap + PI), 0.0, false)
	heros.reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = 1.0
	for rocher in rochers:
		if rocher.attend_depuis() > float(_reglages["retour_s"]) and _personne_pres(rocher.global_position) \
				and _personne_pres(rocher.maison()):
			rocher.revenir()


func _personne_pres(point: Vector3) -> bool:
	return get_tree().get_nodes_in_group("joueur").all(func(heros: Node3D) -> bool:
		return heros.global_position.distance_to(point) > float(_reglages["retour_loin_m"]))
