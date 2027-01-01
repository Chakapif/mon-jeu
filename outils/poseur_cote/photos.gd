extends SceneTree
## Les modèles posés sur la côte de la quête 4 (le phare, la carcasse, la coque), sur la vraie
## carte d'essai : deux photos de chacun pour le juge, une de près, une à distance de jeu.
## Écrit aussi la hauteur de la grève autour du phare (tous les 4 m), pour choisir les places.
## Dans photos_cote/. godot --path . -s res://outils/poseur_cote/photos.gd [-- carcasse phare]

const DOSSIER := "res://photos_cote/"
const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	Engine.max_fps = 0
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	for nom in ["vagues", "tout_perdu_a_la_mort", "quete_refaite_a_la_mort"]:
		Catalogue.forcer_systeme(nom, false)
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_joueur.get_node("StatsVitales").invincible = true
	for i in 120:
		await physics_frame
	for poste in get_nodes_in_group("postes_ennemis"):
		poste.set_physics_process(false)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		if t.begins_with("[histoire] phare"):
			print("    ", t))
	var acte: Node = _carte.get_node_or_null("LieuxActe1b")
	if acte == null or not acte.pret:
		print("[ECHEC] les lieux des quêtes 4 à 6 manquent")
		quit(1)
		return
	var phare: Node3D = acte.phare
	_greve(phare)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam = Camera3D.new()
	_carte.add_child(_cam)
	_cam.make_current()
	_poser(phare.to_global(Vector3(30.0, 0.0, 30.0)))
	await _attendre(40)
	var sujets := Array(OS.get_cmdline_user_args())
	if sujets.is_empty():
		sujets = ["carcasse", "phare"]
	for sujet: String in sujets:
		match sujet:
			"carcasse":
				var epave := _epave_de(phare, "carcasse.glb")
				if epave == null:
					print("[ECHEC] la carcasse n'est pas posée")
					continue
				var c := epave.global_position
				var long := epave.global_basis.x.normalized()
				var large := epave.global_basis.z.normalized()
				await _photo("carcasse-pres", c + Vector3.UP * 0.8, c + large * 9.0 + long * 4.0 + Vector3.UP * 3.5, 60.0)
				await _photo("carcasse-loin", c + Vector3.UP * 1.0, c - large * 26.0 + long * 10.0 + Vector3.UP * 7.0, 55.0)
				await _photo("carcasse-phare", phare.global_position + Vector3.UP * 5.0, c + (c - phare.global_position).normalized() * 18.0 + Vector3.UP * 3.0, 60.0)
			"phare":
				await _photo("phare-pres", phare.to_global(Vector3(0.0, 4.0, 0.0)), phare.to_global(Vector3(11.0, 2.0, 6.0)), 65.0)
				await _photo("phare-loin", phare.to_global(Vector3(0.0, 9.0, 0.0)), phare.to_global(Vector3(-30.0, 5.0, -18.0)), 55.0)
				await _photo("phare-tres-loin", phare.to_global(Vector3(0.0, 9.0, 0.0)), phare.to_global(Vector3(-55.0, 6.0, -40.0)), 40.0)  # sa version légère
				await _photo("phare-sommet", phare.to_global(Vector3(0.0, phare.hauteur + 1.0, 0.0)), phare.to_global(Vector3(3.4, phare.hauteur + 1.7, 1.6)), 70.0)
	print("=== photos faites ===")
	quit(0)


# La grève autour du phare, en mètres du phare : la hauteur du sol, « ~ » sous l'eau.
func _greve(phare: Node3D) -> void:
	var eau := float(phare.reglages["eau_y"])
	print("grève autour du phare (x de -40 à 20 en colonnes, z de -40 à 40 en lignes, pas 4 m, eau %.1f) :" % eau)
	var z := -40
	while z <= 40:
		var ligne := "  z %4d :" % z
		var x := -40
		while x <= 20:
			var y: Variant = PlaceDeCombat.terrain(phare, phare.to_global(Vector3(x, 0.0, z)) + Vector3.UP * 60.0)
			ligne += "   ~ " if y == null or float(y) < eau else " %4.1f" % float(y)
			x += 4
		print(ligne)
		z += 4


func _epave_de(phare: Node3D, fichier: String) -> Node3D:
	for epave: Node in phare.get_children():
		if not epave.name.begins_with("Epave"):
			continue
		for enfant: Node in epave.get_children():
			if enfant.scene_file_path.get_file() == fichier:
				return epave
	return null


func _poser(ou: Vector3) -> void:
	var sol: Variant = PlaceDeCombat.terrain(_carte, Vector3(ou.x, 60.0, ou.z))
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = Vector3(ou.x, (float(sol) if sol != null else ou.y) + 0.3, ou.z)
	_joueur.reset_physics_interpolation()


func _attendre(images: int) -> void:
	await create_timer(images / 30.0).timeout


func _photo(nom: String, but: Vector3, depuis: Vector3, champ: float) -> void:
	var sol: Variant = PlaceDeCombat.terrain(_carte, Vector3(depuis.x, 80.0, depuis.z))
	if sol != null and depuis.y < float(sol) + 1.6:
		depuis.y = float(sol) + 1.6  # jamais sous la grève
	_cam.fov = champ
	_cam.global_position = depuis
	_cam.look_at(but)
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false  # ni titre ni sous-titre sur la photo
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DOSSIER + nom + ".png")
	RenderingServer.render_loop_enabled = false
	print("PHOTO ", nom, " depuis ", depuis.snapped(Vector3.ONE * 0.1))
