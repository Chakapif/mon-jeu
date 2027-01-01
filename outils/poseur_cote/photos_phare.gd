extends SceneTree
## Le phare de près, pour le juge : le pied de la rampe, ses marches, le sommet, le foyer
## éteint puis allumé, et le passage du modèle à sa version légère (à 40 et 51 m).
## Dans photos_cote/. godot --path . -s res://outils/poseur_cote/photos_phare.gd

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_cam = Camera3D.new()
	_carte.add_child(_cam)
	_cam.make_current()
	_poser(phare.to_global(Vector3(30.0, 0.0, 30.0)))
	await _attendre(40)
	var loin := float(phare.reglages["tour"]["loin_m"])
	await _photo("phare-rampe-pied", phare.to_global(Vector3(0.0, 0.8, 4.3)), phare.to_global(Vector3(7.5, 1.7, 8.5)), 60.0)
	await _photo("phare-rampe-marches", phare.to_global(Vector3(-3.0, 4.5, 3.0)), phare.to_global(Vector3(-9.0, 6.5, 7.5)), 60.0)
	await _photo("phare-rampe-haut", phare.to_global(Vector3(0.0, phare.hauteur - 1.0, 4.3)), phare.to_global(Vector3(-4.0, phare.hauteur + 2.5, 8.0)), 60.0)
	await _photo("phare-creneaux", phare.to_global(Vector3(0.0, phare.hauteur + 0.6, -3.2)), phare.to_global(Vector3(1.5, phare.hauteur + 2.2, 0.5)), 65.0)
	await _photo("phare-foyer-eteint", phare.to_global(Vector3(0.0, phare.hauteur + 0.6, 0.0)), phare.to_global(Vector3(1.6, phare.hauteur + 1.9, 0.9)), 60.0)
	for d: float in [loin - 5.0, loin + 6.0]:
		var dir := Vector3(-0.8, 0.0, -0.6)
		await _photo("phare-a-%d-m" % roundi(d), phare.to_global(Vector3(0.0, 8.0, 0.0)), phare.to_global(dir * d + Vector3.UP * 5.0), 45.0)
	phare.call("_allumer", false)
	await _attendre(20)
	await _photo("phare-foyer-allume", phare.to_global(Vector3(0.0, phare.hauteur + 0.6, 0.0)), phare.to_global(Vector3(1.6, phare.hauteur + 1.9, 0.9)), 60.0)
	print("=== photos faites ===")
	quit(0)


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
