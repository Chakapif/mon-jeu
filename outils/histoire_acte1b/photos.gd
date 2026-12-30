extends SceneTree
## Quêtes 4 à 6 de l'histoire, sur la vraie carte d'essai, la nuit : trois photos pour le juge.
##   phare-mur.png    dans le phare : la phrase écrite des dizaines de fois, le gardien debout
##   phare-feu-*.png  le phare allumé, ses faisceaux, la côte (trois vues)
##   messe*.png       la messe : le prêtre et ses fidèles ; -entree, -fideles, -autel pour la galerie
## « -- messe » après le script : la messe seule.
## Dans photos_acte1b/. godot --path . -s res://outils/histoire_acte1b/photos.gd

const DOSSIER := "res://photos_acte1b/"
const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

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
	for nom in ["vagues", "tout_perdu_a_la_mort"]:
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
		if t.begins_with("[histoire]"):
			print("    ", t))
	_histoire = root.get_node_or_null("Histoire")
	_acte = _carte.get_node_or_null("LieuxActe1b")
	if _histoire == null or _acte == null or not _acte.pret:
		print("[ECHEC] l'histoire ou les lieux des quêtes 4 à 6 manquent")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for calque: CanvasLayer in _carte.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	_nuit()
	_cam = Camera3D.new()
	_carte.add_child(_cam)
	_cam.make_current()
	if not "messe" in OS.get_cmdline_user_args():  # « -- messe » : la messe seule, pour la galerie
		await _photos_du_phare()
	await _photos_de_la_messe()
	print("=== photos faites ===")
	quit(0)


func _photos_du_phare() -> void:
	# Quête 4 : la porte ouverte, avant le feu.
	_histoire._commande({"numero": 4})
	await _attendre(40)
	var phare: Node3D = _acte.phare
	phare.porte.finir()
	if phare.gardien == null:
		phare._poser_le_gardien()  # les ennemis de la carte ont été retirés
	_poser(phare.to_global(Vector3(30.0, 0.0, 30.0)))
	await _attendre(60)
	var r: float = phare.reglages["tour"]["rayon_m"]
	# Depuis la porte abattue, vers le mur du fond : le gardien, la bougie à ses pieds.
	var lune := OmniLight3D.new()  # la nuit qui entre par la brèche, à peine
	lune.light_color = Color(0.55, 0.62, 0.8)
	lune.light_energy = 0.5
	lune.omni_range = 9.0
	phare.add_child(lune)
	lune.position = Vector3(r - 0.6, 2.4, 0.0)
	await _photo("phare-mur", phare.to_global(Vector3(-r, 1.3, 0.0)), phare.to_global(Vector3(r - 1.0, 1.7, 0.6)), 72.0)
	lune.queue_free()
	# Le feu.
	# Le feu, vu de la mer : l'épave devant, un faisceau en travers de l'image.
	phare._allumer(true)
	await _attendre(30)
	phare.set_process(false)
	var clair := DirectionalLight3D.new()  # la lune derrière l'objectif : la pierre se voit
	clair.light_color = Color(0.5, 0.58, 0.8)
	clair.light_energy = 0.35
	_carte.add_child(clair)
	var vues := {"phare-feu-a": Vector3(-26.0, 2.5, -4.0), "phare-feu-b": Vector3(22.0, 2.0, -26.0), "phare-feu-c": Vector3(-10.0, 1.8, 40.0)}
	for nom: String in vues:
		var depuis: Vector3 = vues[nom]
		var faisceau := Vector3(depuis.x, 0.0, depuis.z).normalized().rotated(Vector3.UP, deg_to_rad(50.0))
		phare.get_node("Feu/Faisceau").rotation.y = atan2(-faisceau.x, -faisceau.z)
		clair.look_at_from_position(phare.to_global(depuis) + Vector3.UP * 20.0, phare.global_position)
		await _photo(nom, phare.to_global(Vector3(0.0, phare.hauteur * 0.55, 0.0)), phare.to_global(depuis), 60.0)
	clair.queue_free()
	phare.set_process(true)


func _photos_de_la_messe() -> void:
	# Quête 6 : la messe.
	_histoire.deroulement.tout_jouer = true  # la quête 6 est « à venir » tant que l'église n'est pas là
	_histoire._commande({"numero": 6})
	await _attendre(10)
	var messe: Node3D = _acte.messe
	_poser(messe.global_position + Vector3(0.0, 0.0, 40.0))
	await _attendre(60)
	for e in get_nodes_in_group("ennemis"):
		e.set_physics_process(false)
		e.set_process(false)
	var ici := messe.global_position
	# Derrière les rangs : leurs dos, l'autel et ses cierges, le prêtre en face.
	await _photo("messe", ici + Vector3(0.0, 0.8, 1.2), ici + Vector3(3.6, 3.0, 9.5), 52.0)
	# Pour la galerie : de l'entrée, de près sur les fidèles, l'autel.
	await _photo("messe-entree", ici + Vector3(0.0, 1.0, 2.0), ici + Vector3(0.6, 2.2, 15.0), 48.0)
	await _photo("messe-fideles", ici + Vector3(-0.8, 1.25, 4.4), ici + Vector3(1.6, 1.45, 1.8), 50.0)
	await _photo("messe-autel", ici + Vector3(0.0, 1.15, 0.8), ici + Vector3(1.9, 1.7, 3.3), 48.0)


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
