extends SceneTree
## =============================================================================
## test_longue_vue_sans_arret.gd — Ouvrir la longue-vue ne refait aucune matière du décor
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_longue_vue_sans_arret.gd
## Godot fabrique une version de chaque matière avec brume et une sans, une avec la brume « de
## distance » et une avec l'autre. La visée garde donc la brume du jeu, du même genre, et la repousse :
## on voit aussi clair, sans attendre. Mesuré avec un écran : outils/fluidite/longue_vue.gd.

const Cartes := preload("res://scripts/cartes.gd")
const LongueVue := preload("res://scripts/longue_vue.gd")
const PLUS_LOIN_QUE_TOUT := 1.0e6

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


# Ce que le rendu ajoute comme brume à un point, à [param loin] mètres (scene.glsl, fog_process).
func _brume(air: Environment, loin: float) -> float:
	if not air.fog_enabled:
		return 0.0
	var part := 1.0 - exp(-loin * air.fog_density)
	if air.fog_mode == Environment.FOG_MODE_DEPTH:
		part = pow(smoothstep(air.fog_depth_begin, air.fog_depth_end, loin), air.fog_depth_curve) * air.fog_density
	return maxf(part, 1.0 if absf(air.fog_height_density) >= 0.0001 else 0.0)


func _lancer() -> void:
	print("=== La longue-vue sans arrêt ===")
	root.get_node("Sauvegarde").actif = false
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		await process_frame
	await _images(30)
	var vue: Node
	for n in current_scene.get_children():
		if n.get_script() == LongueVue:
			vue = n
	var monde := current_scene.get_node("WorldEnvironment") as WorldEnvironment
	var jeu := root.get_camera_3d()
	var donnees := root.get_node("Joueur")
	if not donnees.longue_vue_en_main:
		donnees.basculer_la_longue_vue()
	await _images(3)
	_verifier(donnees.longue_vue_en_main, "témoin : la longue-vue est en main")
	_verifier(vue != null and monde.environment.fog_enabled, "témoin : la carte a sa longue-vue et sa brume")
	await _regarder(vue, monde.environment, jeu, "sur la carte")

	var ailleurs := Environment.new()  # un monde à part, à la brume d'un autre genre
	ailleurs.fog_enabled = true
	ailleurs.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	ailleurs.fog_density = 0.02
	ailleurs.fog_height_density = 0.1
	ailleurs.fog_sky_affect = 1.0
	jeu.environment = ailleurs
	await _regarder(vue, ailleurs, jeu, "dans un monde à part")

	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _regarder(vue: Node, air: Environment, jeu: Camera3D, ou: String) -> void:
	print("\n-- %s --" % ou)
	var avant := [air.fog_mode, air.fog_density, air.fog_depth_begin, air.fog_depth_end, air.fog_height_density, air.fog_sky_affect]
	_verifier(_brume(air, 400.0) > 0.0, "témoin : le jeu a de la brume à 400 m (%.2f)" % _brume(air, 400.0))
	_droit(true)
	for i in 120:
		await process_frame
		if vue.est_ouverte():
			break
	await _images(3)
	var vise: Environment = vue.camera.environment
	_verifier(vue.est_ouverte() and vise != null and vise != air, "visée ouverte, avec sa propre ambiance")
	if vise != null:
		_verifier(vise.fog_enabled and vise.fog_mode == air.fog_mode, "la brume reste allumée, du même genre : aucune matière à refaire")
		_verifier(_brume(vise, PLUS_LOIN_QUE_TOUT) == 0.0 and vise.fog_sky_affect == 0.0, "et pourtant aucune brume, jusqu'à %d km" % roundi(PLUS_LOIN_QUE_TOUT / 1000.0))
		_verifier(vise.sky == air.sky and vise.ambient_light_color == air.ambient_light_color, "le ciel et la lumière du lieu où l'on est")
	_droit(false)
	await _images(30)
	_verifier(not vue.est_ouverte() and root.get_camera_3d() == jeu, "fermée, la caméra du jeu revient")
	_verifier(avant == [air.fog_mode, air.fog_density, air.fog_depth_begin, air.fog_depth_end, air.fog_height_density, air.fog_sky_affect],
		"et la brume du jeu n'a pas changé")


# Le bouton droit tenu : la visée ne reste ouverte qu'ainsi.
func _droit(tenu: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = MOUSE_BUTTON_RIGHT
	clic.pressed = tenu
	clic.position = root.get_visible_rect().get_center()
	clic.global_position = clic.position
	Input.parse_input_event(clic)
