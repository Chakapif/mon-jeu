extends SceneTree
## =============================================================================
## photo_histoire_acte2a.gd — Les quêtes 7 à 9 en images : la scène la plus forte de chacune
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_histoire_acte2a.gd -- dossier
## Trois vues, sur la carte d'essai :
##   7-voix-dans-l-orage  : sous le nuage qui ne bouge pas, un éclair muet, « Nous sommes cinq. »
##   8-nuit-des-ombres    : la porte entrouverte, la file des ombres, celle qui montre la main gauche
##   9-l-armee-se-leve    : les morts sortent de terre autour du tumulus
## Chaque quête est commencée par son bouton (/histoire N), puis jouée jusqu'au moment voulu.
## N'écrit que ces images, et une ligne par image.

const Cartes := preload("res://scripts/cartes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 6
const ACCELERE := 6.0

var _dossier := "photos"
var _histoire: Node
var _heros: CharacterBody3D
var _camera: Camera3D
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _journal.append(t))
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _attendre(1.0)
	_histoire = root.get_node_or_null("Histoire")
	_heros = get_first_node_in_group("joueur") as CharacterBody3D
	if _histoire == null or _heros == null:
		print("ECHEC : pas d'histoire ou pas de héros sur la carte d'essai")
		quit(1)
		return
	_heros.set_physics_process(true)
	await _voix_dans_l_orage()
	await _nuit_des_ombres()
	await _l_armee_se_leve()
	Engine.time_scale = 1.0
	quit(0)


func _attendre(secondes: float) -> void:
	await create_timer(secondes, true, false, true).timeout


func _jusqu_a(condition: Callable, images: int) -> bool:
	for i in images:
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _etape() -> String:
	return str(_histoire.deroulement.etape_en_cours().get("id", ""))


func _poser_le_heros(x: float, z: float, regarde: Vector3) -> void:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	var ici := Vector3(x, (0.0 if y == null else float(y)) + 0.2, z)
	var vers := Vector3(regarde.x, ici.y, regarde.z)
	OutilsJoueur.poser(_heros, Transform3D(Basis.looking_at(vers - ici, Vector3.UP) if vers.distance_to(ici) > 0.1 else Basis.IDENTITY, ici))


func _viser(de: Vector3, vers: Vector3, fov := 50.0) -> void:
	if _camera == null or not is_instance_valid(_camera):
		_camera = Camera3D.new()
		current_scene.add_child(_camera)
	_camera.fov = fov
	_camera.far = 900.0
	_camera.look_at_from_position(de, vers, Vector3.UP)
	_camera.current = true


func _photo(nom: String) -> void:
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


func _sol(x: float, z: float) -> float:
	var y: Variant = PlaceDeCombat.terrain(current_scene, Vector3(x, 60.0, z))
	return 0.0 if y == null else float(y)


# --- 7 ------------------------------------------------------------------------------------

func _voix_dans_l_orage() -> void:
	_histoire.deroulement.preparer(7)
	_histoire.replique("pnj_montreur")
	var orages := LieuVivant.trouver(self, "orages")
	if orages == null:
		print("ECHEC : pas de cercle des orages")
		return
	var c := orages.global_position
	await _attendre(0.3)
	for mort: Node in current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("EnChemin")):
		mort.queue_free()
	_poser_le_heros(c.x + 2.0, c.z + 34.0, c)
	await _jusqu_a(func() -> bool: return _etape() != "nuage", 120)
	if _etape() == "gardien":
		root.get_node("Debug").noter("lieu", "orages : gagné en 1 s (photo)")
		orages.passer_a("calme")
	_poser_le_heros(c.x + 1.5, c.z + 4.0, c + Vector3(0, 0, -10))
	Engine.time_scale = ACCELERE
	var dit := func() -> bool: return _journal.any(func(t: String) -> bool: return "Nous sommes cinq" in t)
	await _jusqu_a(dit, 60 * 60)
	Engine.time_scale = 1.0
	var voix: Node = null
	for n: Node in _histoire.get_children() + current_scene.get_children():
		if n.has_method("_eclairer"):
			voix = n
	_viser(_heros.global_position + Vector3(3.5, 1.2, 6.0), _heros.global_position + Vector3(-2.0, 9.0, -14.0), 62.0)
	if voix != null:
		voix._eclairer()
	await _attendre(0.08)
	await _photo("7-voix-dans-l-orage")


# --- 8 ------------------------------------------------------------------------------------

func _nuit_des_ombres() -> void:
	_histoire.deroulement.preparer(8)
	_histoire.replique("pnj_enchanteresse")
	await _jusqu_a(func() -> bool: return current_scene.get_node_or_null("RuinesSousLaNeige") != null, 120)
	var ruines := current_scene.get_node_or_null("RuinesSousLaNeige") as Node3D
	if ruines == null:
		print("ECHEC : pas de ruines")
		return
	for mort: Node in current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("GratteLaPorte")):
		mort.queue_free()
	var devant := ruines.global_transform * Vector3(0.0, 0.0, 9.0)
	var porte := ruines.global_transform * Vector3(0.0, 2.5, 0.0)
	_poser_le_heros(devant.x, devant.z, porte)
	await _jusqu_a(func() -> bool: return _etape() == "garm", 120)
	root.get_node("Debug").noter("garm", "gagné en 1 s (photo)")
	await _jusqu_a(func() -> bool: return _etape() == "ombres", 60)
	Engine.time_scale = ACCELERE
	var arretee := func() -> bool: return _histoire.deroulement.memoire().sait("vu:soeur_isaure_ombre")
	await _jusqu_a(arretee, 60 * 80)
	Engine.time_scale = 1.0
	await _attendre(2.2)
	var h := _heros.global_position
	_viser(h + _heros.global_transform.basis.x * 2.4 + _heros.global_transform.basis.z * 3.2 + Vector3.UP * 1.7,
		h + _heros.global_transform.basis.z * -3.0 + Vector3.UP * 1.1, 58.0)
	await _photo("8-nuit-des-ombres")


# --- 9 ------------------------------------------------------------------------------------

func _l_armee_se_leve() -> void:
	_histoire.deroulement.preparer(9)
	_histoire.replique("pnj_marchand_armures")
	var tumulus := LieuVivant.trouver(self, "tumulus")
	if tumulus == null:
		print("ECHEC : pas de tumulus")
		return
	var c := tumulus.global_position
	var dehors := tumulus.global_transform * Vector3(0.0, 0.0, 30.0)
	_poser_le_heros(dehors.x, dehors.z, c)
	await _jusqu_a(func() -> bool: return _etape() == "roi", 120)
	root.get_node("Debug").noter("lieu", "tumulus : gagné en 1 s (photo)")
	await _jusqu_a(func() -> bool: return _etape() == "armee", 30)
	Engine.time_scale = ACCELERE
	await _jusqu_a(func() -> bool: return current_scene.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("LeveDuTumulus")).size() >= 5, 60 * 30)
	Engine.time_scale = 1.0
	_heros.set_physics_process(false)  # qu'ils ne le renversent pas avant l'image
	var dos := tumulus.global_transform * Vector3(0.0, 0.0, 40.0)
	_viser(Vector3(dos.x, _sol(dos.x, dos.z) + 6.0, dos.z), c + Vector3.UP * 2.0, 62.0)
	await _photo("9-l-armee-se-leve")
	_heros.set_physics_process(true)
