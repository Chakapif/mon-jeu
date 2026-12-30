extends SceneTree
## Cethiel du jeu et Cethiel HD côte à côte, au bord du lac de la carte d'essai, dans la même
## pose (« attente », au même instant) et la même lumière : en plein jour, puis de nuit.
## La nuit n'est que pour la photo : la lumière de la carte est baissée et bleuie.
## Il faut un écran (réel ou virtuel), pas « --headless » :
##   godot --path . --fixed-fps 60 --resolution 1600x900 --audio-driver Dummy \
##         -s res://outils/dragons/cethiel_hd_photos.gd -- <dossier existant>
## Rend jour_*.png, nuit_*.png et la planche cethiel-hd-lac.jpg.

const AVANT := "res://scenes/boss_dragon_resculpte.tscn"
const APRES := "res://scenes/boss_dragon_hd.tscn"
## Là où Cethiel se promène (fiche « cethiel_resculpte »), et le côté du lac d'où on la voit.
const LAC := Vector3(139.5, 0, -101.5)
const ECART := 9.0                 # m de chaque côté du milieu
const POSE := ["attente", 1.2]     # geste et instant, les mêmes pour les deux
## (nom, œil, but, champ) : par rapport au milieu des deux, au sol.
const PLANS := [["ensemble", Vector3(4, 7.5, 38), Vector3(0, 4.5, 0), 50.0],
	["tetes", Vector3(2, 8.5, 22), Vector3(0, 6.5, -1), 52.0],
	["profil", Vector3(34, 6, 6), Vector3(0, 4, 0), 50.0]]
const CASE := Vector2i(800, 450)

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
	for systeme in ["vagues", "meteores_boss", "terminal", "horloge_du_monde"]:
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
	_joueur.global_position = _sol(_ici + Vector3(-1.5, 0, 14))
	_joueur.velocity = Vector3.ZERO
	_joueur.look_at(Vector3(_ici.x, _joueur.global_position.y, _ici.z))
	_joueur.set_physics_process(false)
	_joueur.reset_physics_interpolation()
	for cote in [[AVANT, -1.0], [APRES, 1.0]]:
		var bete: Node3D = load(cote[0]).instantiate()
		_carte.add_child(bete)
		bete.global_position = _sol(_ici + Vector3(cote[1] * ECART, 0, 0))
		bete.rotation.y = deg_to_rad(-35.0)          # la tête vers la caméra, de trois quarts
		var lecteur: AnimationPlayer = bete.get_node("Modele/AnimationPlayer")
		lecteur.play(POSE[0])
		lecteur.seek(POSE[1], true)
		lecteur.pause()
		print("posée : ", cote[0].get_file(), " en ", bete.global_position.snapped(Vector3.ONE * 0.1))
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_carte.add_child(_cam)
	_cam.make_current()
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	await _attendre(30)
	var noms: Array[String] = []
	for moment in ["jour", "nuit"]:
		if moment == "nuit":
			_nuit()
			await _attendre(10)
		for plan: Array in PLANS:
			_cam.fov = plan[3]
			_cam.look_at_from_position(_ici + plan[1], _ici + plan[2])
			await _attendre(4)
			await _photo("%s_%s" % [moment, plan[0]])
			noms.append("%s_%s" % [moment, plan[0]])
	_reunir(noms)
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


func _reunir(noms: Array[String]) -> void:
	var colonnes := PLANS.size()
	var planche := Image.create_empty(CASE.x * colonnes, CASE.y * 2, false, Image.FORMAT_RGB8)
	for i in noms.size():
		var case := Image.load_from_file(_dossier.path_join(noms[i] + ".png"))
		if case == null:
			print("[ECHEC] photo absente : ", noms[i])
			continue
		case.convert(Image.FORMAT_RGB8)
		case.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(case, Rect2i(Vector2i.ZERO, CASE), Vector2i(i % colonnes, i / colonnes) * CASE)
	planche.save_jpg(_dossier.path_join("cethiel-hd-lac.jpg"), 0.9)
