extends Node3D
## =============================================================================
## gardes_de_la_porte.gd — Des chevaliers en armure gardent la grande porte du château
## =============================================================================
## Système « gardes_de_la_porte », carte d'essai. Réglages : data/gardes_de_la_porte.json.
## Ils sont posés une fois la carte prête (la Forteresse du Nord remplace le château dans
## main.gd après les enfants) : de part et d'autre du passage, dehors, sur le sol mesuré
## sous chacun. Ce ne sont que des figures : ni vie ni coups. Tout est au journal.

const SYSTEME := "gardes_de_la_porte"
const DONNEES := "res://scripts/bdd/data/gardes_de_la_porte.json"
const Calques := preload("res://scripts/calques.gd")
const RAYON := 0.4      # m : on ne le traverse pas
const HAUTEUR := 1.9

var gardes: Array[Node3D] = []


func _ready() -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	poser()


## Pose les gardes devant la porte ; renvoie combien sont posés.
func poser() -> int:
	var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	var scene := get_tree().current_scene
	var porte := scene.get_node_or_null(str(reglages["porte"])) as Node3D if scene != null else null
	if porte == null:
		_noter("pas de porte ici (%s) : aucun garde posé" % reglages["porte"])
		return 0
	var vu := {}
	for fiche: Dictionary in reglages["gardes"]:
		var lequel := str(fiche["scene"])
		if vu.has(lequel):
			_noter("%s : déjà posé à côté, pas deux fois le même" % lequel.get_file())
			continue
		vu[lequel] = true
		var base := porte.global_transform.basis.orthonormalized()
		var dehors := -base.z   # la porte regarde la cour par +Z
		var place := porte.global_position + base.x * float(fiche["cote"]) * float(fiche["de_cote_m"]) + dehors * float(fiche["devant_m"])
		var sol: Variant = _sol_sous(place, float(reglages["sol_depuis_m"]))
		if sol == null:
			_noter("%s : pas de sol sous (%.1f, %.1f), posé à la hauteur de la porte" % [lequel.get_file(), place.x, place.z])
		else:
			place.y = (sol as Vector3).y
		var garde := _corps_qui_arrete(load(lequel).instantiate())
		garde.set("geste", str(fiche.get("geste", "Idle")))
		add_child(garde)
		garde.global_position = place
		garde.look_at(place + dehors, Vector3.UP, true)   # face au chemin (+Z du modèle)
		gardes.append(garde)
		_noter("garde posé à la porte : %s, à (%.1f, %.2f, %.1f), sol mesuré %s" % [lequel.get_file().get_basename(), place.x, place.y, place.z,
			"oui" if sol != null else "non"])
	return gardes.size()


# Un cylindre que le héros ne traverse pas, sur le calque des personnages.
func _corps_qui_arrete(garde: Node3D) -> Node3D:
	var corps := StaticBody3D.new()
	corps.name = "Butee"
	corps.collision_layer = Calques.PERSONNAGES
	corps.collision_mask = 0
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = RAYON
	cylindre.height = HAUTEUR
	forme.shape = cylindre
	forme.position.y = HAUTEUR / 2.0
	corps.add_child(forme)
	garde.add_child(corps)
	return garde


func _sol_sous(place: Vector3, depuis: float) -> Variant:
	var requete := PhysicsRayQueryParameters3D.create(place + Vector3.UP * depuis, place + Vector3.DOWN * 30.0, Calques.DECOR)
	for heros: CollisionObject3D in get_tree().get_nodes_in_group("joueur"):
		requete.exclude += [heros.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(requete).get("position")


func _noter(texte: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("chevaliers", texte)
	else:
		print("[chevaliers] ", texte)
