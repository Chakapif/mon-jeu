extends SceneTree
## Quête 5, la nuit, sur la vraie carte d'essai : ce qui montre au joueur le chemin à bord.
##   navire-mat.png        de la grève : le navire, son mât brisé dans l'eau et sa lanterne
##   navire-escalier.png   en haut du mât : le pont, l'escalier du flanc et sa lanterne
##   navire-trappe.png     en haut de l'escalier : la trappe, la lueur entre les planches
## Dans photos_acte1b/. godot --path . -s res://outils/histoire_acte1b/photos_navire.gd

const DOSSIER := "res://photos_acte1b/"
const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")

var _carte: Node3D
var _joueur: CharacterBody3D
var _cam: Camera3D
var _histoire: Node
var _acte: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	Engine.max_fps = 0
	RenderingServer.render_loop_enabled = false  # sans carte graphique, chaque image coûte : seulement les photos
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
		if t.begins_with("[histoire]") or t.begins_with("[navire]"):
			print("    ", t))
	_histoire = root.get_node_or_null("Histoire")
	_acte = _carte.get_node_or_null("LieuxActe1b")
	if _histoire == null or _acte == null or not _acte.pret:
		print("[ECHEC] l'histoire ou les lieux des quêtes 4 à 6 manquent")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	_nuit()
	_cam = Camera3D.new()
	_carte.add_child(_cam)
	_cam.make_current()
	_histoire._commande({"numero": 5})
	await _attendre(30)
	var cale: Node3D = _acte.cale
	var navire: Node = cale.navire()
	if navire == null:
		print("[ECHEC] pas de navire sur la carte d'essai")
		quit(1)
		return
	Horloge.imposee = 1
	var horloge: Node = Horloge.de(cale)
	for i in 600:
		if navire.pont != null:
			break
		if horloge.etat("navire") == "signes":
			horloge.avancer(0.5)
		await physics_frame
	if navire.pont == null:
		print("[ECHEC] le navire ne vient pas")
		quit(1)
		return
	var pont: Node3D = navire.pont
	_poser(Vector3(float(navire.reglages["couloir"]["cote_x"]) + 6.0, 0.0, pont.global_position.z + 40.0))
	await _attendre(30)
	navire.set_physics_process(false)  # il ne bouge plus pendant les photos
	for e in get_nodes_in_group("ennemis"):
		e.set_physics_process(false)
		e.set_process(false)
	var cote_x: float = navire.reglages["couloir"]["cote_x"]
	var pied := pont.to_global(Vector3(10.0, 1.0, 3.0))
	var greve := Vector3(cote_x + 3.0, 0.0, pied.z + 14.0)
	var sol: Variant = PlaceDeCombat.terrain(_carte, Vector3(greve.x, 60.0, greve.z))
	greve.y = maxf(float(sol) if sol != null else 0.0, pied.y) + 1.7
	await _photo("navire-mat", pied + Vector3(0.0, 1.5, 0.0), greve, 60.0)
	await _photo("navire-escalier", pont.to_global(Vector3(2.9, 4.2, -1.0)), pont.to_global(Vector3(4.5, 5.6, 3.6)), 64.0)
	await _photo("navire-trappe", navire.trappe.global_position, pont.to_global(Vector3(2.9, 6.6, -1.6)), 60.0)
	print("=== photos faites ===")
	quit(0)


func _nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.08
	for ciel: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		ciel.environment = ciel.environment.duplicate()
		ciel.environment.background_energy_multiplier *= 0.06
		ciel.environment.ambient_light_energy *= 0.15
		ciel.environment.fog_light_energy *= 0.1


func _poser(ou: Vector3) -> void:
	var sol: Variant = PlaceDeCombat.terrain(_carte, Vector3(ou.x, 60.0, ou.z))
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = Vector3(ou.x, (float(sol) if sol != null else ou.y) + 0.3, ou.z)
	_joueur.reset_physics_interpolation()


# Sans rendu, les images filent : on attend en temps (le jeu regarde deux fois par seconde).
func _attendre(images: int) -> void:
	await create_timer(images / 30.0).timeout


func _photo(nom: String, but: Vector3, depuis: Vector3, champ: float) -> void:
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
	print("PHOTO ", nom)
