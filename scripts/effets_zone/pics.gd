extends RefCounted
## pics.gd — Des pics de roche qui percent une zone peu à peu, sans jamais en sortir, même
## penchés : les plus hauts au milieu, les plus bas au bord. Les formes : roche.gd.

const SolBrise := preload("res://scripts/effets_zone/sol_brise.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const POINTE := preload("res://scripts/effets_zone/pointe.gdshader")


## [param effet] : la zone (effet_zone.gd), déjà découpée. [param r] : une ligne « pics » d'effets_zone.json. [param haut_max] : le plus haut.
static func planter(effet: Node3D, r: Dictionary, haut_max: float) -> Array[MultiMeshInstance3D]:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = effet.pieces.size()
	var places := []
	for piece: Array in effet.pieces:
		if hasard.randf() < absf(SolBrise._aire(piece[0])) * float(r["par_m2"]):
			places.append(SolBrise._milieu(piece[0]))
	while places.size() > int(r["max"]):
		places.remove_at(hasard.randi() % places.size())
	var habit: ShaderMaterial = effet.matiere(POINTE)
	habit.set_shader_parameter("roche", Color(r["roche"]))
	for nom in ["tient_s", "defait_s", "affleure", "jaillit", "veine_force"]:
		habit.set_shader_parameter(nom, r[nom])
	if r.has("veine"):
		for nom in ["magie", "couleur"]:
			habit.set_shader_parameter(nom, Color(r["veine"]))
	var tas := []
	for i in Roche.FORMES:
		tas.append([])
	for place: Vector2 in places:
		var forme := hasard.randi() % Roche.FORMES
		tas[forme].append(_planter(effet, Vector3(place.x, 0.0, place.y), r, haut_max, Roche.bouts(forme, int(r["eclats"])), hasard))
	var forets: Array[MultiMeshInstance3D] = []
	for i in Roche.FORMES:
		if not tas[i].is_empty():
			forets.append(effet.semer_des_formes(Roche.pic(i, int(r["eclats"])), tas[i], habit))
	return forets


# [sa place et sa taille, son moment et sa hauteur]
static func _planter(effet: Node3D, place: Vector3, r: Dictionary, haut_max: float, bouts: PackedVector3Array, hasard: RandomNumberGenerator) -> Array:
	var milieu := clampf(effet.jusqu_au_bord(place) / float(r["plein_a_m"]), 0.0, 1.0)
	var haut := haut_max * lerpf(0.3, 1.0, milieu) * hasard.randf_range(0.62, 1.0)
	var vers: Vector3 = (place - effet.origine).normalized()
	if vers == Vector3.ZERO:
		vers = Vector3.RIGHT
	# Il penche dans le sens du coup, un peu de travers.
	var sens := vers.rotated(Vector3.UP, hasard.randf_range(-1.1, 1.1))
	var angle := hasard.randf_range(0.08, 0.5)
	var tour := hasard.randf() * TAU
	var gros := haut * hasard.randf_range(0.8, 1.25)
	var pose := Transform3D()
	# Tant qu'un de ses éclats dépasse de la zone, il se redresse et s'amincit.
	for essai in 8:
		pose = Transform3D(Basis(Vector3.UP.cross(sens).normalized(), angle) * Basis(Vector3.UP, tour)
			* Basis.from_scale(Vector3(gros, haut, gros)), place)
		if not Array(bouts).any(func(bout: Vector3) -> bool: return effet.jusqu_au_bord(pose * bout) < 0.0):
			break
		angle *= 0.4
		gros *= 0.65
	pose.origin.y = effet.hauteur_ici(place)
	return [pose, Color(place.distance_to(effet.origine) / effet.portee, hasard.randf(), haut, 0.0)]
