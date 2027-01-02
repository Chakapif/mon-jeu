extends MultiMeshInstance3D
## =============================================================================
## tas_d_os.gd — Ce qui reste d'un squelette qui a volé en éclats
## =============================================================================
## effets_os.gd cache le corps : il ne resterait que l'étoile, et le héros se pencherait
## sur le vide. Le tas reste tant que ses os sont à ramasser. Créé par equarrisseur.gd, un
## seul par carte et un seul dessin pour tous les tas. Réglages : « tas_d_os » de data/metiers.json.

var _reglages: Dictionary


func _init(reglages: Dictionary) -> void:
	_reglages = reglages
	name = "TasDOs"
	var modele: Node = (load(reglages["modele"]) as PackedScene).instantiate()
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	multimesh.instance_count = int(reglages["max"])
	modele.free()
	material_override = load(reglages["matiere"])
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


## Un tas par ennemi de [param tombes] dont le corps est caché, les plus proches de
## [param point] d'abord.
func montrer(tombes: Array, point: Vector3) -> void:
	var loin := pow(float(_reglages["vue_m"]), 2.0)
	var a_dessiner := tombes.filter(func(e: Node3D) -> bool:
		var modele = e.get("modele_racine")
		return modele is Node3D and not modele.visible and e.global_position.distance_squared_to(point) < loin)
	if a_dessiner.size() > multimesh.instance_count:
		a_dessiner.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_squared_to(point) < b.global_position.distance_squared_to(point))
		a_dessiner.resize(multimesh.instance_count)
	for i in a_dessiner.size():
		var tour := fposmod(a_dessiner[i].get_instance_id() * 0.618, 1.0) * TAU
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, tour), a_dessiner[i].global_position))
	multimesh.visible_instance_count = a_dessiner.size()
	visible = not a_dessiner.is_empty()
