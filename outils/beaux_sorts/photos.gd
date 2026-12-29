extends SceneTree
## Quatre photos des beaux sorts dans la vraie carte d'essai, puis la planche qui les réunit :
## feu dans la main, explosion, foudre dans la main, éclair.
## La lumière est baissée pour la photo (« soir ») ; « jour » garde celle du jeu.
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   godot --path . --fixed-fps 60 --resolution 1600x900 --rendering-method gl_compatibility \
##         --audio-driver Dummy -s res://outils/beaux_sorts/photos.gd -- <dossier existant> [soir|jour]
## Avec le système « squelettes_realistes », les ennemis prennent tout seuls leur nouvelle allure.

## Une plaine dégagée, trouvée une fois pour toutes sur la carte.
const LIEU := Vector3(-96, 0, -48)
const ENNEMIS := ["squelette_guerrier", "squelette_hache", "squelette_bretteur", "squelette_mage_feu", "squelette_hache_bouclier", "squelette_arbaletrier"]
const DEVANT_LE_FEU := [Vector3(0, 0, -13.5), Vector3(1.6, 0, -12.4), Vector3(-1.5, 0, -14.8), Vector3(2.4, 0, -15.6), Vector3(-6.5, 0, -13), Vector3(6.4, 0, -14)]
const DEVANT_LA_FOUDRE := [Vector3(0, 0, -10), Vector3(4.5, 0, -12.5), Vector3(-4.5, 0, -12.5)]
const LOIN := Vector3(200, 0, 200)
const CASE := Vector2i(960, 540)
## Celles de la planche, de gauche à droite puis de haut en bas.
const PLANCHE := ["1_feu_main", "2_explosion_b", "3_foudre_main", "4_eclair_b"]

var _carte: Node3D
var _joueur: CharacterBody3D
var _combat: Node
var _cam: Camera3D
var _dossier := ""
var _ici := LIEU
var _troupe: Array[CharacterBody3D] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	var demandes := OS.get_cmdline_user_args()
	_dossier = demandes[0]
	root.disable_3d = true
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "meteores_boss", "terminal"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	_carte = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	_joueur = _carte.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	await _attendre(30)
	_preparer()
	if demandes.size() < 2 or demandes[1] != "jour":
		_baisser_la_lumiere()
	await _attendre(20)
	print("PRET, vrais squelettes : ", Catalogue.systeme_actif("squelettes_realistes"))
	await _feu()
	await _foudre()
	_reunir()
	print("PHOTOS FINIES")
	quit()


func _preparer() -> void:
	for e in get_nodes_in_group("ennemis"):
		e.free()
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	_carte.get_node("BulleEnnemis").set_physics_process(false)
	_ici = _sol(LIEU)
	_joueur.global_position = _ici
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	for id: String in ENNEMIS:
		var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = id
		_carte.add_child(e)
		e.set_physics_process(false)
		e.personnage.definir_pv_max(9000)
		e.get_node("BarreVie").visible = false
		_troupe.append(e)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_carte.add_child(_cam)
	_cam.make_current()
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false


# La carte d'essai garde la même heure : ceci ne vaut que pour la photo.
func _baisser_la_lumiere() -> void:
	for soleil: DirectionalLight3D in _carte.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.35
		soleil.light_color = soleil.light_color.lerp(Color(0.6, 0.7, 1.0), 0.6)
	for air: WorldEnvironment in _carte.find_children("*", "WorldEnvironment", true, false):
		air.environment.ambient_light_energy *= 0.5


func _feu() -> void:
	_ranger(DEVANT_LE_FEU)
	_cadrer(Vector3(1.8, 1.9, -2.9), Vector3(0, 1.0, 0), 45.0)
	await _attendre(4)
	print("feu lancé : ", _combat.lancer("boule_de_feu"))
	await _attendre(78)
	await _photo("1_feu_main")
	_cadrer(Vector3(5.2, 3.6, -6.2), Vector3(0, 0.7, -13.4), 55.0)
	var tir := await _attendre_le_tir()
	for i in 240:
		if not is_instance_valid(tir):
			break
		await process_frame
	for cas in [[6, "a"], [5, "b"], [7, "c"], [30, "d"]]:
		await _attendre(cas[0])
		await _photo("2_explosion_" + cas[1])
	await _attendre(200)


func _foudre() -> void:
	_ranger(DEVANT_LA_FOUDRE)
	root.get_node("Joueur").personnage.restaurer_tout()
	_cadrer(Vector3(1.8, 2.0, -2.9), Vector3(0, 1.3, 0), 45.0)
	await _attendre(4)
	var parti := [false]
	_combat.capacite_appliquee.connect(func(_capacite) -> void: parti[0] = true)
	print("foudre lancée : ", _combat.lancer("foudre"))
	await _attendre(100)
	await _photo("3_foudre_main")
	_cadrer(Vector3(6.5, 3.2, -1.5), Vector3(0, 1.3, -5.5), 65.0)
	for i in 240:
		if parti[0]:
			break
		await process_frame
	for cas in [[1, "a"], [2, "b"], [3, "c"]]:
		await _attendre(cas[0])
		await _photo("4_eclair_" + cas[1])


func _attendre_le_tir() -> Node3D:
	for i in 240:
		var tirs := get_nodes_in_group("projectiles_joueur")
		if not tirs.is_empty():
			return tirs[0]
		await process_frame
	print("[ECHEC] la boule de feu n'est pas partie")
	return null


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3.UP * 30, lieu + Vector3.DOWN * 40, 1, [_joueur.get_rid()])
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _ranger(places: Array) -> void:
	for i in _troupe.size():
		var e := _troupe[i]
		e.global_position = _sol(_ici + places[i]) if i < places.size() else _ici + LOIN + Vector3(i * 3, 0, 0)
		e.look_at(Vector3(_ici.x, e.global_position.y, _ici.z))
		e.personnage.restaurer_tout()
		e.reset_physics_interpolation()


func _cadrer(oeil: Vector3, but: Vector3, champ: float) -> void:
	_cam.fov = champ
	_cam.look_at_from_position(_ici + oeil, _ici + but)


func _photo(nom: String) -> void:
	root.disable_3d = false
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dossier.path_join(nom + ".png"))
	root.disable_3d = true
	print("PHOTO ", nom)


func _reunir() -> void:
	var planche := Image.create_empty(CASE.x * 2, CASE.y * 2, false, Image.FORMAT_RGB8)
	for i in PLANCHE.size():
		var case := Image.load_from_file(_dossier.path_join(PLANCHE[i] + ".png"))
		if case == null:
			print("[ECHEC] photo absente : ", PLANCHE[i])
			continue
		case.convert(Image.FORMAT_RGB8)
		case.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(case, Rect2i(Vector2i.ZERO, CASE), Vector2i(i % 2, i / 2) * CASE)
	planche.save_jpg(_dossier.path_join("planche-beaux-sorts.jpg"), 0.9)
