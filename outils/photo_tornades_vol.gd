extends SceneTree
## =============================================================================
## photo_tornades_vol.gd — Les tornades vues par le joueur en vol, de jour et de nuit
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_tornades_vol.gd -- dossier
## Carte d'essai, tornades.gd seul (sans les dragons), le héros en planeur et sa propre
## caméra : à 30, 70 et 150 m de la plus proche, chaque fois d'une autre direction, de jour
## (la carte telle qu'elle est éclairée) puis de nuit ; et une de dessous, à pied. Avant
## chaque vue, la caméra est vérifiée : ni dans une île, ni dans la forêt, rien entre elle
## et la colonne ; sinon on tourne autour de la tornade. Écrit les vues dans le dossier, une
## planche (planche.jpg) et, au texte, ce que coûte une tornade : dessins et triangles avec
## elle seule, puis sans aucune. Sur le serveur, une image se dessine en secondes : on ne
## dessine que les vues, le reste du temps passe sans dessin (render_loop_enabled).

const Tornades := preload("res://scripts/duel_dragons/tornades.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1280, 720)
const CASE := Vector2i(640, 360)
const DISTANCES := [30.0, 70.0, 150.0]
const HAUT_M := 45.0         # le héros plane à cette hauteur au-dessus du sol
const AU_DESSUS_M := 22.0    # la caméra, plus haut que la forêt
const ATTENTE_S := 1.5

var _dossier := "photos_tornades"
var _joueur: CharacterBody3D
var _vol: Node
var _tornades: Node3D
var _monde: Node3D
var _vues: Array[Image] = []
var _noms: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	var sauvegarde := root.get_node_or_null("Sauvegarde")
	if sauvegarde != null:
		sauvegarde.actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_monde = current_scene as Node3D
	_joueur = current_scene.get_node("Player")
	_vol = _joueur.get_node("VolPlane")
	_joueur.get_node("StatsVitales").invincible = true
	await _attendre(2.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	for toile in root.find_children("*", "CanvasLayer", true, false):
		toile.visible = false
	_tornades = Tornades.new()
	current_scene.add_child(_tornades)
	var eau := float(JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/dragon_attaques.json"))["mur"]["niveau_eau_m"])
	if "niveau_eau" in _tornades:
		_tornades.niveau_eau = eau
	var sec := eau + float(_tornades.reglages["souffles"]["sec_m"])
	_tornades.preparer(func(p: Vector3) -> float: return _sol(p), [], Callable(), func(p: Vector3) -> bool: return p.y >= sec)
	_tornades.commencer()
	await _attendre(1.0)
	# Elles ne meurent pas pendant les photos ; elles dérivent comme en jeu.
	for tornade: Node3D in _tornades.tornades:
		tornade.vie_s = 100000.0
	await _attendre(3.0)
	print("%d tornades vives" % _tornades.vives().size())
	var centre := Vector3(float(_tornades.reglages["centre"][0]), 0.0, float(_tornades.reglages["centre"][2]))
	for nuit in [false, true]:
		if nuit:
			_faire_nuit()
			await _attendre(1.0)
		for k in DISTANCES.size():
			# Une autre tornade et une autre direction à chaque vue : du lac, de la rive, de côté.
			var une: Node3D = _tornades.vives()[(k + (3 if nuit else 0)) % _tornades.vives().size()]
			var dehors: Vector3 = ((une.pied() - centre) * Vector3(1, 0, 1)).normalized()
			var angle := atan2(dehors.x, dehors.z) + k * TAU / 3.0 + (PI / 3.0 if nuit else 0.0)
			await _vue_en_vol(une, DISTANCES[k], angle, "%s-%03dm" % ["nuit" if nuit else "jour", int(DISTANCES[k])])
		if not nuit:
			await _cout(_tornades.vives()[0])
	await _vue_de_dessous(_tornades.vives()[1 % _tornades.vives().size()])
	_planche()
	print("photos écrites dans ", _dossier)
	quit()


# Le héros plane à [param loin] mètres du pied de [param une], du côté [param angle], face à
# elle ; sa caméra derrière lui. Si la vue est bouchée, on tourne de 40° autour d'elle.
func _vue_en_vol(une: Node3D, loin: float, angle: float, nom: String) -> void:
	var pied: Vector3 = une.pied()
	var ou := Vector3.ZERO
	var essais := 0
	var raison := ""
	for k in 9:
		essais = k + 1
		var plat := pied + Vector3(sin(angle), 0.0, cos(angle)) * (loin - 5.0)
		ou = Vector3(plat.x, maxf(_sol(plat), pied.y) + HAUT_M, plat.z)
		raison = _bouchee(ou, une)
		if raison == "":
			break
		angle += deg_to_rad(40.0)
	await _planer(ou, pied)
	var camera := _joueur.get_viewport().get_camera_3d()
	var vrai := Vector2(camera.global_position.x - pied.x, camera.global_position.z - pied.z).length()
	var verifie := _camera_libre(camera.global_position, une)
	print("%s : caméra à %.0f m de l'axe, %.0f m au-dessus du sol (%.0f m au-dessus du pied), %s, %d essai(s) de place%s" % [
		nom, vrai, camera.global_position.y - _sol(camera.global_position), camera.global_position.y - pied.y,
		"vue libre" if verifie == "" else "VUE BOUCHÉE : " + verifie, essais, "" if raison == "" else " (" + raison + ")"])
	await _prendre(nom)


func _vue_de_dessous(une: Node3D) -> void:
	var pied: Vector3 = une.pied()
	_vol.arreter()
	var centre := Vector3(float(_tornades.reglages["centre"][0]), 0.0, float(_tornades.reglages["centre"][2]))
	var dehors := ((pied - centre) * Vector3(1, 0, 1)).normalized()
	var plat := pied + dehors * 16.0
	var ou := Vector3(plat.x, _sol(plat) + 1.0, plat.z)
	for k in 30:
		_joueur.global_position = ou
		_joueur.velocity = Vector3.ZERO
		_tourner_vers(pied, 38.0)
		await physics_frame
	_joueur.reset_physics_interpolation()
	await _attendre(ATTENTE_S)
	var camera := _joueur.get_viewport().get_camera_3d()
	print("dessous : à pied, caméra à %.0f m de l'axe, %.1f m au-dessus du sol, regard levé de 38°" % [
		Vector2(camera.global_position.x - pied.x, camera.global_position.z - pied.z).length(),
		camera.global_position.y - _sol(camera.global_position)])
	await _prendre("dessous")


func _planer(ou: Vector3, vers: Vector3) -> void:
	_vol.arreter()
	_tourner_vers(vers, 6.0)
	_vol.decoller()
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_vol._derniere_position = ou
	_vol._planer()
	# Tenu sur place, face à elle, le temps que la caméra s'installe et que la poussière vive.
	for i in roundi(ATTENTE_S * 60.0):
		_joueur.global_position = ou
		_tourner_vers(vers, 6.0)
		_vol._derniere_position = ou
		await physics_frame


func _tourner_vers(cible: Vector3, regard_deg: float) -> void:
	var f := (cible - _joueur.global_position) * Vector3(1, 0, 1)
	_joueur.cap = atan2(f.x, f.z)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(regard_deg)


# Pourquoi cette place ne va pas, ou "" : dans une île, sous la cime des arbres, ou quelque
# chose entre elle et la colonne.
func _bouchee(ou: Vector3, une: Node3D) -> String:
	var espace := _monde.get_world_3d().direct_space_state
	var point := PhysicsPointQueryParameters3D.new()
	point.position = ou
	if not espace.intersect_point(point, 1).is_empty():
		return "dans quelque chose"
	var dessous := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ou, ou + Vector3.DOWN * AU_DESSUS_M))
	if not dessous.is_empty():
		return "à moins de %.0f m de %s" % [AU_DESSUS_M, dessous["collider"].name]
	return _camera_libre(ou + Vector3.UP * 2.0, une)


func _camera_libre(camera: Vector3, une: Node3D) -> String:
	var espace := _monde.get_world_3d().direct_space_state
	var axe: Vector3 = une.pied() + Vector3.UP * clampf(camera.y - une.pied().y, 5.0, 140.0)
	var rayon := PhysicsRayQueryParameters3D.create(camera, axe)
	rayon.exclude = [_joueur.get_rid()]
	var touche := espace.intersect_ray(rayon)
	return "" if touche.is_empty() else "%s entre elle et la colonne" % touche["collider"].name


# Ce que coûte une tornade : la caméra sur [param une], les autres cachées, elle seule puis
# aucune (souffles chauds et décor restent).
func _cout(une: Node3D) -> void:
	var pied: Vector3 = une.pied()
	var centre := Vector3(float(_tornades.reglages["centre"][0]), 0.0, float(_tornades.reglages["centre"][2]))
	var dehors := ((pied - centre) * Vector3(1, 0, 1)).normalized()
	for loin in [70.0, 150.0]:
		await _planer(pied + dehors * loin + Vector3.UP * (HAUT_M + maxf(_sol(pied + dehors * loin) - pied.y, 0.0)), pied)
		var avec := {}
		var sans := {}
		for t: Node3D in _tornades.tornades:
			t.visible = t == une
		avec = await _mesurer()
		une.visible = false
		sans = await _mesurer()
		print("COÛT d'une tornade vue à %.0f m : %d dessins, %d triangles (avec elle : %d dessins, %d triangles ; sans : %d, %d)" % [
			loin, avec["dessins"] - sans["dessins"], avec["triangles"] - sans["triangles"],
			avec["dessins"], avec["triangles"], sans["dessins"], sans["triangles"]])
		for t: Node3D in _tornades.tornades:
			t.visible = true


func _mesurer() -> Dictionary:
	var dessins := 0
	var triangles := 0
	RenderingServer.render_loop_enabled = true
	await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
		dessins = maxi(dessins, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		triangles = maxi(triangles, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	RenderingServer.render_loop_enabled = false
	return {"dessins": dessins, "triangles": triangles}


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := image.save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "écrite" if erreur == OK else "erreur %d" % erreur])
	var petite := image.duplicate() as Image
	petite.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
	_vues.append(petite)
	_noms.append(nom)


func _planche() -> void:
	var colonnes := 4
	var lignes := ceili(_vues.size() / float(colonnes))
	var planche := Image.create(CASE.x * colonnes, CASE.y * lignes, false, Image.FORMAT_RGB8)
	for i in _vues.size():
		planche.blit_rect(_vues[i], Rect2i(Vector2i.ZERO, CASE), Vector2i(i % colonnes * CASE.x, i / colonnes * CASE.y))
	planche.save_jpg(_dossier.path_join("planche.jpg"), 0.88)
	print("planche : ", " | ".join(_noms))


# Comme outils/photo_tornades.gd : le soleil presque éteint, le ciel sombre.
func _faire_nuit() -> void:
	for soleil: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		soleil.light_energy *= 0.06
	var airs: Array = [_joueur.get_world_3d().environment]
	for monde: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		airs.append(monde.environment)
	for air: Environment in airs.filter(func(a: Variant) -> bool: return a != null):
		air.ambient_light_energy *= 0.25
		air.background_energy_multiplier *= 0.15


# Le sol sous un point, jamais le dessus d'une île (tirée d'en dessous des îles).
func _sol(point: Vector3) -> float:
	var touche := _monde.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(Vector3(point.x, 15.0, point.z), Vector3(point.x, -60.0, point.z), 1))
	return touche.position.y if not touche.is_empty() else 0.0


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame
