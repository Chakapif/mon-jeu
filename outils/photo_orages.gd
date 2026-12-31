extends SceneTree
## =============================================================================
## photo_orages.gd — Le gardien des orages fendu, en images, sur la carte d'essai
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_orages.gd -- dossier
## Six vues, puis une planche (dossier/planche.jpg) : de près sur sa roche, puis fendu (le signe
## « frappe maintenant », signe_vulnerable.gd) de près et à trente mètres, de jour, puis de nuit.
## La nuit est faite ici : le soleil et le ciel baissés, rien d'autre ne change.
## Puis, de jour et de nuit, à trente mètres et dans la même image, ce qu'il ne faut pas confondre
## avec lui : un ennemi ralenti par le givre, un éclair du cercle, le signe « parer »
## (dossier/comparer.jpg).
##   ... -- dossier temps     son corps fendu : il chancelle, à genou, il se relève ; de près et à
##                            trente mètres, de jour et de nuit (dossier/temps.jpg)

const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const ControlesEnnemi := preload("res://scripts/controles_ennemi.gd")
const Signes := preload("res://scripts/lieux/signes_duel.gd")
const FoudreDuCiel := preload("res://scripts/lieux/foudre_du_ciel.gd")
## Dans la rangée, depuis le gardien : le ralenti à gauche, l'éclair et « parer » à droite.
const RANG_M := 5.0
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1600, 900)
const DESSINEES := 4

var _dossier := "photos_orages"
var _scene: Node
var _joueur: CharacterBody3D
var _lieu: Node3D
var _gardien: CharacterBody3D
var _camera: Camera3D
var _photos: Array[String] = []
var _comparees: Array[String] = []
var _ralenti: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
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
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	p.invulnerable = true
	await _attendre(2.0)
	for lieu: Node3D in get_nodes_in_group(LieuVivant.GROUPE):
		if lieu.get("gardien") != null:
			_lieu = lieu
	if _lieu == null:
		print("ECHEC : pas de cercle des orages sur la carte d'essai")
		quit(1)
		return
	_gardien = _lieu.gardien
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_scene.add_child(_camera)
	_camera.make_current()

	# Le héros à côté de lui : le combat commence ; le gardien ne frappe plus de lui-même.
	_joueur.global_position = _gardien.global_position + Vector3(0.0, 0.3, 6.0)
	_joueur.reset_physics_interpolation()
	for i in 600:
		if _gardien.fait_quoi == _gardien.Gardien.MARCHE:
			break
		await physics_frame
	await _attendre(0.5)
	if mots.size() > 1 and mots[1] == "temps":
		await _les_temps()
		quit()
		return
	_tenir()
	await _prendre("1-roche-de-pres-jour", 6.0)
	await _fendre()
	await _prendre("2-fendu-de-pres-jour", 6.0)
	await _prendre("3-fendu-a-30-m-jour", 30.0)
	await _attendre_la_fin()
	_poser_le_ralenti()
	await _comparer("7-comparer-jour")
	await _attendre_la_fin()
	_nuit()
	await _attendre(0.5)
	_tenir()
	await _prendre("4-roche-de-pres-nuit", 6.0)
	await _fendre()
	await _prendre("5-fendu-de-pres-nuit", 6.0)
	await _prendre("6-fendu-a-30-m-nuit", 30.0)
	await _attendre_la_fin()
	await _comparer("8-comparer-nuit")
	_planche()
	_planche_comparee()
	quit()


# Chaque temps de son corps fendu, de près puis à trente mètres ; le jour, puis la nuit.
func _les_temps() -> void:
	var r: Dictionary = _gardien.regles["a_genou"]
	for heure: String in ["jour", "nuit"]:
		if heure == "nuit":
			_nuit()
		_tenir()
		await _attendre(0.5)
		_gardien.foudroyer(float(_lieu.fiche["foudre"]["fend_s"]))
		await _attendre(float(r["chancelle_s"]) * 0.5)
		await _deux_vues("chancelle", heure)
		for i in 300:
			if _gardien.genou == _gardien.Genou.A_GENOU:
				break
			await physics_frame
		await _attendre(0.6)
		await _deux_vues("a-genou", heure)
		for i in 600:
			if _gardien.genou == _gardien.Genou.RELEVE:
				break
			await physics_frame
		await _attendre(float(r["releve_s"]) * 0.5)
		await _deux_vues("se-releve", heure)
		await _attendre_la_fin()
	_planche_des_temps()


func _deux_vues(temps: String, heure: String) -> void:
	await _prendre("%s-de-pres-%s" % [temps, heure], 6.0)
	await _prendre("%s-a-30-m-%s" % [temps, heure], 30.0)


# Trois colonnes (chancelle, à genou, se relève), quatre rangées (de près et loin, jour puis nuit).
func _planche_des_temps() -> void:
	var moitie := TAILLE / 2
	var planche := Image.create(moitie.x * 3, moitie.y * 4, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var photo := Image.load_from_file(_photos[i])
		photo.convert(Image.FORMAT_RGB8)
		photo.resize(moitie.x, moitie.y, Image.INTERPOLATE_LANCZOS)
		var colonne := (i / 2) % 3
		var rangee := (i % 2) + (i / 6) * 2
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, moitie), Vector2i(colonne * moitie.x, rangee * moitie.y))
	var chemin := _dossier.path_join("temps.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.88) == OK else "erreur"])


# Il reste au milieu, face au héros, sans frapper.
func _tenir() -> void:
	_gardien._reste = 1000.0
	_gardien.regles["marche_m_s"] = 0.0
	_gardien.global_position = _gardien.centre


func _fendre() -> void:
	_gardien.foudroyer(float(_lieu.fiche["foudre"]["fend_s"]))
	await _attendre(0.15)  # au plus fort du premier battement


func _attendre_la_fin() -> void:
	for i in 900:
		if not _gardien.signe_vulnerable.allume:
			break
		await physics_frame
	await _attendre(1.0)


func _nuit() -> void:
	for lumiere: DirectionalLight3D in _scene.find_children("*", "DirectionalLight3D", true, false):
		lumiere.light_energy *= 0.04
	for monde: WorldEnvironment in _scene.find_children("*", "WorldEnvironment", true, false):
		var air := monde.environment
		air.ambient_light_energy *= 0.12
		air.background_energy_multiplier *= 0.08


# Un squelette ordinaire, à gauche du gardien, qui ne bouge ni ne frappe.
func _poser_le_ralenti() -> void:
	_ralenti = load("res://scenes/ennemi.tscn").instantiate()
	_ralenti.id_pnj = "squelette_guerrier"
	_scene.add_child(_ralenti)
	_ralenti.global_position = _gardien.centre + Vector3(-RANG_M, 0.5, 0.0)
	_ralenti.reapparition = 0.0
	_ralenti.vitesse = 0.001
	_ralenti.portee_attaque = 0.0


# Les quatre en même temps, à trente mètres : le gardien fendu, le ralenti, un éclair, « parer ».
func _comparer(nom: String) -> void:
	_tenir()
	_joueur.global_position = _gardien.centre + Vector3(0.0, 0.3, -6.0)  # derrière lui, hors de la vue
	_joueur.reset_physics_interpolation()
	_ralenti.global_position = _au_sol(_gardien.centre + Vector3(-RANG_M, 0.0, 0.0)) + Vector3.UP * 0.3
	ControlesEnnemi.de(_ralenti).ralentir(0.5, 30.0)
	var pied := Marker3D.new()
	_scene.add_child(pied)
	pied.global_position = _au_sol(_gardien.centre + Vector3(RANG_M * 2.0, 0.0, 0.0))
	var parer: Node3D = Signes.parer(_scene, pied, _gardien.centre)
	for i in 50:
		parer.accompagner(pied, minf(i / 50.0, 0.8))
		await physics_frame
	await _fendre()
	var bas: Vector3 = _au_sol(_gardien.centre + Vector3(RANG_M, 0.0, 0.0))
	FoudreDuCiel.tomber(_scene, bas + Vector3(2.0, 32.0, -3.0), bas, _gardien.BLEU)
	await physics_frame
	var milieu: Vector3 = _gardien.centre + Vector3(RANG_M * 0.5, 2.0, 0.0)
	_camera.global_position = milieu + Vector3(0.0, 4.2, 30.0)
	_camera.look_at(milieu)
	await _photographier(nom, _comparees)
	parer.lacher(_scene, false)
	pied.queue_free()


# De face, un peu au-dessus, à [param loin] mètres.
func _viser(loin: float) -> void:
	var milieu: Vector3 = _gardien.global_position + Vector3.UP * 2.0
	_camera.global_position = milieu + Vector3(0.0, 0.6 + loin * 0.12, loin)
	_camera.look_at(milieu)
	_camera.reset_physics_interpolation()


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String, loin: float) -> void:
	_viser(loin)
	await _photographier(nom, _photos)


func _photographier(nom: String, ou: Array[String]) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s, signe %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur, _gardien.signe_vulnerable.allume])
	if erreur == OK:
		ou.append(chemin)
	RenderingServer.render_loop_enabled = false


# Les photos trois par trois, à moitié de leur taille.
func _planche() -> void:
	var moitie := TAILLE / 2
	var planche := Image.create(moitie.x * 3, moitie.y * 2, false, Image.FORMAT_RGB8)
	for i in _photos.size():
		var photo := Image.load_from_file(_photos[i])
		photo.convert(Image.FORMAT_RGB8)
		photo.resize(moitie.x, moitie.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, moitie), Vector2i(i % 3 * moitie.x, i / 3 * moitie.y))
	var chemin := _dossier.path_join("planche.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.88) == OK else "erreur"])


# Jour au-dessus, nuit au-dessous, chacune entière.
func _planche_comparee() -> void:
	var planche := Image.create(TAILLE.x, TAILLE.y * 2, false, Image.FORMAT_RGB8)
	for i in _comparees.size():
		var photo := Image.load_from_file(_comparees[i])
		photo.convert(Image.FORMAT_RGB8)
		planche.blit_rect(photo, Rect2i(Vector2i.ZERO, TAILLE), Vector2i(0, i * TAILLE.y))
	var chemin := _dossier.path_join("comparer.jpg")
	print("%s : %s" % [chemin, "ok" if planche.save_jpg(chemin, 0.88) == OK else "erreur"])


# Le sol sous ce point : les bords du cercle montent.
func _au_sol(ici: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(ici + Vector3.UP * 30.0, ici + Vector3.DOWN * 30.0)
	rayon.exclude = [_gardien.get_rid(), _joueur.get_rid()]
	var vu: Dictionary = (_scene as Node3D).get_world_3d().direct_space_state.intersect_ray(rayon)
	return vu["position"] + Vector3.UP * 0.05 if not vu.is_empty() else ici
