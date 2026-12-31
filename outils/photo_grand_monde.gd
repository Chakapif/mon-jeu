extends SceneTree
## =============================================================================
## photo_grand_monde.gd — Des images du grand monde de l'alpha (scenes/grand_monde/grand_monde.tscn)
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_grand_monde.gd -- <vue> <image.jpg> [<vue> <image.jpg>…]
## <vue> : depart (le héros au départ, quadrillage allumé) ou coin (il vient de courir dans le
## coin sud-est, la caméra derrière lui). La carte ne s'ouvre qu'une fois. Il faut un écran,
## même virtuel. Aucune partie n'est lue ni écrite.

const Cartes := preload("res://scripts/cartes.gd")


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args.size() % 2 != 0:
		printerr("photo_grand_monde.gd -- <depart|coin> <image.jpg> [<vue> <image.jpg>…]")
		quit(2)
		return
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_monde"]["scene"])
	for i in 120:
		await process_frame
	var carte := current_scene
	if carte == null or not carte.has_node("Repere"):
		printerr("le grand monde ne s'est pas ouvert")
		quit(1)
		return
	carte.get_node("Repere").allumer_quadrillage(true, "photo")
	var ratees := 0
	for i in range(0, args.size(), 2):
		if not await _photographier(carte, args[i], args[i + 1]):
			ratees += 1
	quit(1 if ratees > 0 else 0)


func _photographier(carte: Node3D, vue: String, chemin: String) -> bool:
	var heros: CharacterBody3D = carte.get_node("Player")
	var demi: float = float(carte.reglages["cote_m"]) / 2.0
	match vue:
		"depart":
			pass  # tel qu'il naît, au centre
		"coin":
			await _courir(heros, Vector3(demi - 30.0, 0.2, demi - 30.0), atan2(1.0, 1.0), 4.0)
		_:
			printerr("vue inconnue : %s" % vue)
			return false
	for i in 60:
		await process_frame
	var image := root.get_texture().get_image()
	var sortie := chemin if chemin.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(chemin)
	print("photo : %s, héros en %s, %dx%d -> %s" % [vue, heros.global_position.round(), image.get_width(), image.get_height(), sortie])
	return image.save_jpg(sortie, 0.9) == OK


# Le héros court [param duree] secondes selon [param cap] : la caméra revient derrière lui.
func _courir(heros: CharacterBody3D, depart: Vector3, cap: float, duree: float) -> void:
	heros.global_position = depart
	heros.velocity = Vector3.ZERO
	heros.cap = cap
	heros.knight.rotation.y = cap + heros.decalage_orientation
	heros.reset_physics_interpolation()
	for i in 10:
		await physics_frame
	Input.action_press("avancer")
	for i in int(duree * Engine.physics_ticks_per_second):
		await physics_frame
	Input.action_release("avancer")
