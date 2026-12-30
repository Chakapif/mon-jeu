extends SceneTree
## =============================================================================
## photo_acte3.gd — Les scènes de l'acte 3 de l'histoire (quêtes 12 à 15), dans le jeu
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_acte3.gd -- dossier [12 13 14 15]
## La carte d'essai, l'histoire mise au début de la quête (comme le bouton « À tester »), les
## scènes jouées pour de vrai (scripts/histoire/acte3/), plus vite. Une image par quête, la
## scène la plus forte : 12 Morvan et ses portails dans la cour ; 13 Aldric en travers du
## chemin du lac ; 14 Mélusine qui s'en va, son livre par terre ; 15 Maëlle au bord de la route.
## Rien n'est dessiné pendant la mise en place. N'écrit que ces images.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const DESSINEES := 4

var _dossier := "photos"
var _scene: Node
var _joueur: CharacterBody3D
var _histoire: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	var voulues := Array(mots.slice(1)) if mots.size() > 1 else ["12", "13", "14", "15"]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	_histoire = root.get_node_or_null("Histoire")
	if _histoire == null:
		print("photo_acte3 : pas d'histoire sur cette carte")
		quit(1)
		return
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	for quete: String in voulues:
		_calmer()
		match quete:
			"12": await _le_visiteur()
			"13": await _aldric()
			"14": await _melusine()
			"15": await _maelle()
	quit()


# Ni ennemis, ni vague, ni répit qui fige l'écran.
func _calmer() -> void:
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for retour in get_nodes_in_group("retour_sur"):
		retour._repit = 0.0
	root.get_node("Joueur").personnage.repit = false


func _deroulement():
	return _histoire.deroulement


func _scene_acte3(nom: String) -> Node:
	for i in 300:
		var trouve := _histoire.get_node_or_null(nom)
		if trouve != null:
			return trouve
		await physics_frame
	print("photo_acte3 : scène %s pas trouvée" % nom)
	return null


func _poser_heros(x: float, z: float, regarde: Vector3) -> void:
	var sol := _sol(Vector3(x, 0.0, z))
	_joueur.global_position = sol + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	var vers := regarde - sol
	if "cap" in _joueur:
		_joueur.cap = atan2(-vers.x, -vers.z)
	await _attendre(0.5)


func _sol(point: Vector3) -> Vector3:
	var espace := _scene.get_viewport().world_3d.direct_space_state
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 60.0, point + Vector3.DOWN * 60.0)
	rayon.exclude = [_joueur.get_rid()]
	var touche := espace.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else point


func _camera(de: Vector3, vers: Vector3, fov := 50.0) -> Camera3D:
	var camera := Camera3D.new()
	camera.fov = fov
	_scene.add_child(camera)
	camera.look_at_from_position(de, vers)
	camera.current = true
	return camera


func _cacher_l_interface() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = calque.get_parent() == _histoire  # les sous-titres restent


# --- 12 : Morvan dans la cour, ses portails ouverts derrière lui -----------------------------
func _le_visiteur() -> void:
	_deroulement().preparer(12)
	await _poser_heros(66.5, -8.0, Vector3(66.5, 0.0, -30.0))
	var scene: Node = await _scene_acte3("Acte3_Visiteur")
	if scene == null:
		return
	for cle: String in ["parle_au_plus_tard_s", "entre_phrases_s", "attend_s", "geste_s"]:
		scene.reglages[cle] = 0.6
	scene.reglages["apres_portails_s"] = 30.0
	for i in 900:
		if scene.temps == scene.Temps.PORTAILS:
			break
		await physics_frame
	await _attendre(2.5)
	_cacher_l_interface()
	var morvan: Node3D = scene.morvan
	var vers := (morvan.global_position - _joueur.global_position)
	vers.y = 0.0
	vers = vers.normalized()
	var de := _joueur.global_position - vers * 3.2 + vers.cross(Vector3.UP) * 1.1 + Vector3.UP * 1.9
	var camera := _camera(de, morvan.global_position + Vector3.UP * 1.6 + vers * 3.0, 55.0)
	await _prendre("12-le-visiteur")
	camera.queue_free()


# --- 13 : Aldric en travers du chemin, le lac derrière lui ------------------------------------
func _aldric() -> void:
	var d = _deroulement()
	d.preparer(13)
	d.replique("pnj_enchanteresse")  # la pierre lue
	d.replique("pnj_montreur")       # Aldric a parlé : vient le chemin du lac
	var scene: Node = await _scene_acte3("Acte3_Lac")
	if scene == null or scene.aldric == null:
		print("photo_acte3 : Aldric absent")
		return
	var aldric: Node3D = scene.aldric
	var lac := Vector3(100.0, 0.0, -105.0)
	var vers := (lac - aldric.global_position)
	vers.y = 0.0
	vers = vers.normalized()
	await _poser_heros(aldric.global_position.x - vers.x * 6.0, aldric.global_position.z - vers.z * 6.0, aldric.global_position)
	await _attendre(1.0)
	_cacher_l_interface()
	var de := _joueur.global_position - vers * 2.8 + vers.cross(Vector3.UP) * 1.2 + Vector3.UP * 1.8
	var camera := _camera(de, aldric.global_position + Vector3.UP * 1.3 + vers * 6.0, 55.0)
	await _prendre("13-aldric-sur-le-chemin")
	camera.queue_free()


# --- 14 : Mélusine marche seule vers le portail noir, son livre par terre ---------------------
func _melusine() -> void:
	var d = _deroulement()
	d.preparer(14)
	d.sur_trace("[combat] mort du dragon volant en (80, 30, -90)")
	var scene: Node = await _scene_acte3("Acte3_Melusine")
	if scene == null or scene.melusine == null:
		print("photo_acte3 : Mélusine absente")
		return
	scene.reglages["entre_phrases_s"] = 0.6
	scene.reglages["pose_s"] = 0.5
	scene.reglages["marche_s"] = 16.0
	var elle: Node3D = scene.melusine
	await _poser_heros(elle.global_position.x + 2.0, elle.global_position.z + 4.0, elle.global_position)
	for i in 900:
		if scene.temps == scene.Temps.MARCHE:
			break
		await physics_frame
	await _attendre(5.0)
	_cacher_l_interface()
	var livre: Node3D = scene.livre
	var vers := (elle.global_position - livre.global_position)
	vers.y = 0.0
	vers = vers.normalized()
	var camera := _camera(livre.global_position - vers * 2.2 + Vector3.UP * 0.9, elle.global_position + Vector3.UP * 1.2, 50.0)
	await _prendre("14-melusine-s-en-va")
	camera.queue_free()


# --- 15 : Maëlle au bord de la route, qui n'a pas bougé ----------------------------------------
func _maelle() -> void:
	var d = _deroulement()
	d.preparer(15)
	var maelle: Node3D = null
	for pnj: Node in get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == "pnj_villageoise":
			maelle = pnj
	if maelle == null:
		print("photo_acte3 : Maëlle absente")
		return
	var face := maelle.global_transform.basis.z
	face.y = 0.0
	face = face.normalized()
	await _poser_heros(maelle.global_position.x + face.x * 2.5, maelle.global_position.z + face.z * 2.5, maelle.global_position)
	await _attendre(1.0)
	_histoire._montrer_phrase("maelle", "Je ne suis pas revenue seule.", "")
	_cacher_l_interface()
	var de := maelle.global_position + face * 2.2 + face.cross(Vector3.UP) * 0.8 + Vector3.UP * 1.45
	var camera := _camera(de, maelle.global_position + Vector3.UP * 1.25, 40.0)
	await _prendre("15-celle-qui-attendait")
	camera.queue_free()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false
