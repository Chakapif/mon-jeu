extends SceneTree
## Cethiel du jeu et Cethiel HD, chacune à son tour au même endroit du bord du lac (carte
## d'essai), dans les mêmes cadrages, la même pose et la même lumière : en plein jour, puis de
## nuit (la lumière de la carte est baissée et bleuie, pour la photo seulement).
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   xvfb-run godot --path . --fixed-fps 60 --resolution 1280x720 --audio-driver Dummy \
##         -s res://outils/dragons/cethiel_hd_photos.gd -- <dossier existant>
## Rend <moment>_<cadrage>_<avant|apres>.png, et une planche avant / après par moment.

const MODELES := [["avant", "res://scenes/boss_dragon_resculpte.tscn"], ["apres", "res://scenes/boss_dragon_hd.tscn"]]
## Là où Cethiel se promène (fiche « cethiel_resculpte »).
const LAC := Vector3(139.5, 0, -101.5)
## (nom, geste, instant, œil, but, champ) ; œil et but par rapport à ses pieds. Elle regarde vers +Z.
const PLANS := [["trois_quarts", "attente", 1.2, Vector3(10, 5.5, 13), Vector3(0, 4.0, 0.5), 50.0],
	["profil", "attente", 1.2, Vector3(19, 4.5, 0.5), Vector3(0, 3.8, -0.5), 50.0],
	["arriere", "attente", 1.2, Vector3(-10, 7.5, -12.5), Vector3(0, 3.8, -0.5), 50.0],
	["tete", "attente", 1.2, Vector3(3.0, 7.6, 8.5), Vector3(0, 6.6, 3.6), 38.0],
	["marche", "marche", 0.5, Vector3(10, 5.5, 13), Vector3(0, 4.0, 0.5), 50.0]]
const CASE := Vector2i(640, 360)

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _dossier := ""
var _ici := LAC


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_dossier = OS.get_cmdline_user_args()[0]
	root.disable_3d = true
	Catalogue.choisir_reglages("essai")
	# rien que la carte et sa lumière de jour : ni récit à l'écran, ni ciel d'orage ou d'étoiles
	for systeme in ["vagues", "meteores_boss", "terminal", "horloge_du_monde", "suivi_quetes", "decouverte_guidee", "histoire",
			"boss_final", "ciel_spatial", "orage_electrique", "lieu_orages", "meteorites"]:
		Catalogue.forcer_systeme(systeme, false)
	root.get_node("Joueur").reinitialiser()
	_carte = load("res://scenes/essai.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	_joueur = _carte.get_node("Player")
	await _attendre(30)
	for groupe in ["boss", "ennemis"]:
		for e in get_nodes_in_group(groupe):
			e.queue_free()
	await _attendre(5)
	_ici = _sol(LAC)
	_joueur.global_position = _ici + Vector3(0, 0, 400)
	_joueur.set_physics_process(false)
	_joueur.reset_physics_interpolation()
	var betes := {}
	for m: Array in MODELES:
		var bete: Node3D = load(m[1]).instantiate()
		_carte.add_child(bete)
		bete.global_position = _ici
		bete.visible = false
		betes[m[0]] = bete
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_carte.add_child(_cam)
	_cam.make_current()
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	await _attendre(30)
	for moment in ["jour", "nuit"]:
		if moment == "nuit":
			_nuit()
			await _attendre(10)
		for plan: Array in PLANS:
			for m: Array in MODELES:
				for nom: String in betes:
					betes[nom].visible = nom == m[0]
				var lecteur: AnimationPlayer = betes[m[0]].get_node("Modele/AnimationPlayer")
				lecteur.play(plan[1])
				lecteur.seek(plan[2], true)
				lecteur.pause()
				_cam.fov = plan[5]
				_cam.look_at_from_position(_ici + plan[3], _ici + plan[4])
				await _attendre(6)
				await _photo("%s_%s_%s" % [moment, plan[0], m[0]])
		_reunir(moment)
	print("PHOTOS FINIES")
	quit()


func _nuit() -> void:
	for soleil: DirectionalLight3D in _carte.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.16
		soleil.light_color = soleil.light_color.lerp(Color(0.55, 0.65, 1.0), 0.75)
	for air: WorldEnvironment in _carte.find_children("*", "WorldEnvironment", true, false):
		air.environment.ambient_light_energy *= 0.3
		air.environment.background_energy_multiplier *= 0.15


func _attendre(images: int) -> void:
	for i in images:
		await process_frame


func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3.UP * 60, lieu + Vector3.DOWN * 60, 1, [_joueur.get_rid()])
	var touche := root.world_3d.direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche.position


func _photo(nom: String) -> void:
	root.disable_3d = false
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dossier.path_join(nom + ".png"))
	root.disable_3d = true
	print("PHOTO ", nom)


# Une ligne par cadrage : l'ancienne à gauche, la nouvelle à droite.
func _reunir(moment: String) -> void:
	var planche := Image.create_empty(CASE.x * 2, CASE.y * PLANS.size(), false, Image.FORMAT_RGB8)
	for i in PLANS.size():
		for j in MODELES.size():
			var nom := "%s_%s_%s" % [moment, PLANS[i][0], MODELES[j][0]]
			var case := Image.load_from_file(_dossier.path_join(nom + ".png"))
			if case == null:
				print("[ECHEC] photo absente : ", nom)
				continue
			case.convert(Image.FORMAT_RGB8)
			case.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
			planche.blit_rect(case, Rect2i(Vector2i.ZERO, CASE), Vector2i(j, i) * CASE)
	planche.save_jpg(_dossier.path_join("planche_%s.jpg" % moment), 0.9)
