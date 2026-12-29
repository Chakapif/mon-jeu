extends RefCounted
## =============================================================================
## abri_du_heros.gd — Le héros est-il sur les îles, ou dans un bâtiment ouvert ?
## =============================================================================
## Chaque ennemi se le demande à chaque pas de physique, et la réponse est la même pour
## tous : elle n'est cherchée qu'une fois par pas, tant que le héros ne bouge pas entre-temps
## (ennemi.gd, « _est_perche »).

static var _pas_iles := -1
static var _ici_iles := Vector3.INF
static var _iles := 0           # le nœud des îles pour lequel la réponse vaut
static var _sur_les_iles := false
static var _pas_batiments := -1
static var _ici_batiments := Vector3.INF
static var _heros := 0
static var _batiments: Array[Node] = []


static func sur_les_iles(heros: Node3D) -> bool:
	var iles := heros.get_tree().get_first_node_in_group("iles_volantes")
	if iles == null:
		return false
	var ici := heros.global_position
	if _pas_iles != Engine.get_physics_frames() or _ici_iles != ici or _iles != iles.get_instance_id():
		_pas_iles = Engine.get_physics_frames()
		_ici_iles = ici
		_iles = iles.get_instance_id()
		_sur_les_iles = iles.porte(ici)
	return _sur_les_iles


## Les bâtiments où il est, à l'intérieur ou sur le toit ; presque toujours aucun.
static func batiments(heros: Node3D) -> Array[Node]:
	var ici := heros.global_position
	if _pas_batiments != Engine.get_physics_frames() or _ici_batiments != ici or _heros != heros.get_instance_id():
		_pas_batiments = Engine.get_physics_frames()
		_ici_batiments = ici
		_heros = heros.get_instance_id()
		_batiments.assign(heros.get_tree().get_nodes_in_group("batiments_ouverts").filter(
			func(batiment: Node) -> bool: return batiment.porte(ici)))
	return _batiments
