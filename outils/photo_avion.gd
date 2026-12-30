extends SceneTree
## =============================================================================
## photo_avion.gd — L'avion du soldat en images, dans la carte d'essai, au même vol pour tous
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_avion.gd -- dossier [tern lanner falconet]
## Pour chaque avion (« modele.avions » de soldat_du_futur.json ; tous sans liste), trois vues
## aux mêmes réglages : de derrière en vol, de face en vol, au sol à côté du Soldat. Puis une
## planche qui les range, un avion par ligne. N'écrit que ces images.

const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1600, 900)
const DESSINEES := 4

var _dossier := "photos"
var _avion: Node
var _soldat: Node
var _joueur: CharacterBody3D
var _prises: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	var scene := current_scene
	_joueur = scene.get_node("Player")
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	root.get_node("Joueur").personnage.immortel = true
	scene.get_node("FaconsDeJouer").prendre("soldat")
	await _attendre(0.5)
	_soldat = scene.get_node("FaconsDeJouer/SoldatDuFutur")
	_avion = _soldat.avion
	_avion.fiche["duree_s"] = 600.0
	_avion.fiche["riposte"]["chance"] = 0.0
	var ids: Array = Array(mots.slice(1)) if mots.size() > 1 else _avion.fiche["modele"]["avions"].keys()
	for id: String in ids:
		await _photographier(id)
	_planche(ids)
	quit()


func _photographier(id: String) -> void:
	_avion.fiche["modele"]["actuel"] = id
	_avion._vue.choisir(id)
	for i in 1800:
		if _avion._vue.modele_pret():
			break
		await process_frame
	_avion.attente = 0.0
	if not _avion.appeler():
		print("%s : l'avion ne vient pas (%s)" % [id, _avion.refus()])
		return
	print("%s : %s" % [id, _avion._vue.nom()])
	var pilote: RefCounted = _avion._pilote
	_avion._decollage = 0.0
	_avion._vue.en_vol()
	pilote.place = pilote.centre + Vector3(0, 70, 40)
	_orienter(-0.1, 0.4)
	await _attendre(1.2)
	await _prendre(id + "-1-derriere")
	# De face, en vol : le jeu arrêté, une caméra devant le nez.
	_soldat.set_process(false)
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	var nez: Vector3 = _avion.nez()
	var cote := nez.cross(Vector3.UP).normalized()
	var ici: Vector3 = pilote.place + nez * 24.0 + cote * 7.0 + Vector3.UP * 2.0
	cam.global_transform = Transform3D(Basis.looking_at(pilote.place - ici), ici)
	cam.fov = 45.0
	cam.current = true
	await _prendre(id + "-2-face")
	# Au sol, à côté du Soldat : train sorti, verrière ouverte.
	var sol: Vector3 = _joueur.global_position
	var a_cote := sol + _joueur.devant().cross(Vector3.UP).normalized() * 9.0
	_avion._vue.decoller()
	_avion._vue._verriere = 1.0
	var base := Basis.from_euler(Vector3(0.0, pilote.cap, 0.0))
	_avion._vue.placer_l_appareil(Transform3D(base, a_cote + Vector3.UP * _avion._vue.hauteur_des_roues()))
	_joueur.knight.visible = true
	var de := sol + _joueur.devant() * 22.0 + Vector3.UP * 3.5 + _joueur.devant().cross(Vector3.UP).normalized() * 4.0
	cam.global_transform = Transform3D(Basis.looking_at((sol + a_cote) / 2.0 + Vector3.UP * 1.5 - de), de)
	await _prendre(id + "-3-au-sol")
	cam.queue_free()
	_soldat.set_process(true)
	_avion.couper("photo")
	await _attendre(0.5)


func _orienter(tangage: float, cap: float) -> void:
	_avion._pilote.tangage = tangage
	_avion._pilote.cap = cap
	_avion._pilote.roulis = 0.0
	_soldat._rig.pitch_pivot.rotation.x = tangage
	_soldat._rig.rotation.y = cap


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	_prises.append(chemin)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])


# Un avion par ligne, ses trois vues côte à côte.
func _planche(ids: Array) -> void:
	var case := Vector2i(533, 300)
	var planche := Image.create(case.x * 3, case.y * ids.size(), false, Image.FORMAT_RGB8)
	for ligne in ids.size():
		for colonne in 3:
			var chemin := _dossier.path_join("%s-%d-%s.jpg" % [ids[ligne], colonne + 1, ["derriere", "face", "au-sol"][colonne]])
			if not FileAccess.file_exists(chemin):
				continue
			var vue := Image.load_from_file(chemin)
			vue.resize(case.x, case.y)
			planche.blit_rect(vue, Rect2i(Vector2i.ZERO, case), Vector2i(colonne * case.x, ligne * case.y))
	planche.save_jpg(_dossier.path_join("planche.jpg"), 0.88)
	print("%s : ok" % _dossier.path_join("planche.jpg"))
