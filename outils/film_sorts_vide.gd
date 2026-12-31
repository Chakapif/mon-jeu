extends SceneTree
## =============================================================================
## film_sorts_vide.gd — Les versions des sorts du Tisseombre, filmées dans le jeu
## =============================================================================
##   godot --fixed-fps 30 --path . -s res://outils/film_sorts_vide.gd -- dossier trait_du_vide
##   ... -- dossier malediction
##   ... -- dossier malediction jour : de jour seulement (ou « nuit »)
##   ... -- dossier trait_du_vide court : une seule version neuve, de jour, 45 images (vérifier
##   que tout se dessine avant le long tournage)
## Sur la carte d'essai, de jour puis de nuit, sur un vrai squelette qui ne bouge pas : la
## version d'aujourd'hui, puis chaque version de data/effets_vide.json. Une image par image
## affichée, dans dossier/<sort>-<jour|nuit>-<version>/0000.jpg ; montage_sorts_vide.py en
## fait les vidéos. Chaque image porte son étiquette. N'écrit que ces images.

const Tisseombre := preload("res://scripts/tisseombre.gd")
const EffetsVide := preload("res://scripts/effets_vide.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const IPS := 30
const IMAGES := 120           # 4 s : le serveur dessine sans carte graphique, 4 s par image
const ECART_M := 5.0          # du héros au squelette, la caméra assez près pour voir sa main
const NOMS := {"trait_du_vide": "Trait du Vide", "malediction": "Malédiction"}

var _dossier := "films"
var _sort := Tisseombre.TRAIT
var _scene: Node
var _joueur: CharacterBody3D
var _t: Node
var _cible: Node3D
var _etiquette: Label
var _p: Personnage
var _images := IMAGES
var _nuit := false


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() > 0:
		_dossier = mots[0]
	if mots.size() > 1:
		_sort = mots[1]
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
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	_p = root.get_node("Joueur").personnage
	_p.gagner_niveaux(29)
	_p.immortel = true
	for retour in get_nodes_in_group("retour_sur"):
		retour._repit = 0.0
	_p.repit = false
	_t = _scene.get_node("FaconsDeJouer/Tisseombre")
	_t.explique = true
	_t.talents.tout_su = true
	_scene.get_node("FaconsDeJouer").prendre("tisseombre")
	await _attendre(0.5)
	_poser_la_cible()
	_cadrer()
	await _attendre(1.0)
	var versions: Array = [EffetsVide.AUJOURDHUI] + EffetsVide.donnees()["versions"][_sort].keys()
	var moments := ["jour", "nuit"]
	for m: String in ["jour", "nuit"]:
		if m in mots:
			moments = [m]
	if "court" in mots:
		versions = [versions[1]]
		moments = ["jour"]
		_images = 45
	for moment: String in moments:
		if moment == "nuit" and not _nuit:
			_nuit = true
			_eteindre_le_soleil()
		for v: String in versions:
			await _tourner(moment, v)
	print("film_sorts_vide : fini, %d versions" % versions.size())
	quit()


# Un squelette ordinaire, qui ne meurt pas, ne bouge pas et ne frappe pas.
func _poser_la_cible() -> void:
	_cible = load("res://scenes/ennemi.tscn").instantiate()
	_cible.id_pnj = "squelette_guerrier"
	var parent: Node = _scene.get_node_or_null("Ennemis")
	(parent if parent != null else _scene).add_child(_cible)
	_cible.global_position = _joueur.global_position + _joueur.devant() * ECART_M + Vector3.UP * 0.3
	_cible.reapparition = 0.0
	_cible.vitesse = 0.001
	_cible.portee_attaque = 0.0
	_cible.personnage.immortel = true
	_joueur.get_node("Ciblage").choisir(_cible)


func _cadrer() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false
	var camera := Camera3D.new()
	camera.fov = 45.0
	_scene.add_child(camera)
	var devant: Vector3 = _joueur.devant()
	var cote: Vector3 = devant.cross(Vector3.UP).normalized()
	var milieu: Vector3 = _joueur.global_position + devant * ECART_M * 0.5
	camera.look_at_from_position(milieu + cote * 4.0 - devant * 0.3 + Vector3.UP * 1.5, milieu + Vector3.UP * 1.1)
	camera.current = true
	var calque := CanvasLayer.new()
	calque.layer = 120
	root.add_child(calque)
	_etiquette = Label.new()
	_etiquette.position = Vector2(24, 18)
	_etiquette.add_theme_font_size_override("font_size", 30)
	_etiquette.add_theme_color_override("font_color", Color.WHITE)
	_etiquette.add_theme_color_override("font_outline_color", Color.BLACK)
	_etiquette.add_theme_constant_override("outline_size", 8)
	calque.add_child(_etiquette)


func _eteindre_le_soleil() -> void:
	for lampe: DirectionalLight3D in _scene.find_children("*", "DirectionalLight3D", true, false):
		lampe.light_energy *= 0.05
	for monde: WorldEnvironment in _scene.find_children("*", "WorldEnvironment", true, false):
		monde.environment = monde.environment.duplicate()
		monde.environment.ambient_light_energy *= 0.1
		monde.environment.background_energy_multiplier *= 0.1


# Une version, cinq secondes : deux traits, ou une malédiction qui mord.
func _tourner(moment: String, version: String) -> void:
	var effets: Node = _t.get_node("Signes").effets
	effets.forcer(_sort, version)
	_t._maudits.clear()
	var combat := _joueur.get_node("CombatJoueur")
	combat._recharges.clear()
	_p.restaurer_tout()
	await _attendre(1.6)  # ce qui restait de la version d'avant s'en va
	var nom: String = "aujourd'hui" if version == EffetsVide.AUJOURDHUI \
		else str(EffetsVide.donnees()["versions"][_sort][version]["nom"])
	_etiquette.text = "%s — %s — %s" % [NOMS.get(_sort, _sort), nom, moment]
	var ici := _dossier.path_join("%s-%s-%s" % [_sort, moment, version])
	DirAccess.make_dir_recursive_absolute(ici)
	print("film_sorts_vide : %s" % ici)
	RenderingServer.render_loop_enabled = true
	var debut := Time.get_ticks_msec()
	var dessins: Array[float] = []
	var triangles: Array[float] = []
	for i in _images:
		if i == 4 or (_sort == Tisseombre.TRAIT and i == 64):
			combat._recharges.clear()
			_p.restaurer_tout()
			_joueur.get_node("Ciblage").choisir(_cible)
			if not combat.lancer(_sort):
				print("film_sorts_vide : %s refusé à l'image %d" % [_sort, i])
		await process_frame
		await RenderingServer.frame_post_draw
		dessins.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		root.get_texture().get_image().save_jpg(ici.path_join("%04d.jpg" % i), 0.88)
	RenderingServer.render_loop_enabled = false
	print("film_sorts_vide : %s, %d images en %d ms ; appels de dessin moyen %.0f, au plus %.0f ; triangles moyen %.0f, au plus %.0f" % [
		ici, _images, Time.get_ticks_msec() - debut, _moyenne(dessins), dessins.max(), _moyenne(triangles), triangles.max()])


func _moyenne(l: Array[float]) -> float:
	var somme := 0.0
	for x in l:
		somme += x
	return somme / maxi(l.size(), 1)


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame
