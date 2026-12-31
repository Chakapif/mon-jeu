extends SceneTree
## =============================================================================
## test_bouclier_camera.gd — Le bouclier du héros se voit toujours, sauf collé à la caméra
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouclier_camera.gd
## Sur la vraie carte d'essai, un héros avec l'écu. Fabriqué : le héros est posé, et pour la seconde partie une
## caméra d'essai est posée près de l'écu. 1. Contre les murs de la porte de gauche, la vraie caméra tourne d'un
## tour : l'écu reste dessiné. 2. Une caméra à 15 cm de lui, puis dedans : il ne se dessine plus ; à un mètre, si.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame


func _ecu() -> Node3D:
	return _heros.get_node("Knight").find_child("Equipement_bouclier", true, false) as Node3D


func _se_voit() -> bool:
	return (_ecu().get_child(0) as Node3D).is_visible_in_tree()


func _boite() -> AABB:
	var tout := AABB()
	for maille: MeshInstance3D in _ecu().find_children("*", "MeshInstance3D", true, false):
		var une := maille.global_transform * maille.get_aabb()
		tout = une if tout.size == Vector3.ZERO else tout.merge(une)
	return tout


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	await _images(120)
	_heros = get_first_node_in_group("joueur")
	var joueur := root.get_node("Joueur")
	joueur.personnage.immortel = true
	_heros.get_node("CombatJoueur").intouchable = true
	for ennemi: Node in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	joueur.inventaire.ajouter("ecu:epique")
	joueur.equiper("bouclier", "ecu:epique")
	await _images(10)
	_verifier(_ecu() != null, "le héros porte l'écu")

	var porte: Node3D = get_first_node_in_group("chateau_cassable").portes.values().filter(func(p: Node3D) -> bool: return p.name == "PorteGauche")[0]
	var caches := 0
	var pres := INF
	for face in 4:
		_heros.global_position = porte.global_position - porte.global_basis.z.normalized() * 1.8 + porte.global_basis.x.normalized() * 4.5 + Vector3.UP * 0.3
		_heros.velocity = Vector3.ZERO
		_heros.tourner(angle_difference(_heros.cap, TAU * face / 4.0))
		await _images(30)
		for k in 12:
			_heros.camera_rig.global_rotation.y = TAU * k / 12.0
			_heros.camera_rig.pitch_pivot.rotation.x = -0.25
			await _images(24)
			var boite := _boite()
			var oeil := root.get_camera_3d().global_position
			pres = minf(pres, (oeil.clamp(boite.position, boite.end) - oeil).length())
			if not _se_voit():
				caches += 1
	_verifier(caches == 0, "contre le mur, la caméra à %.2f m de lui au plus près : il se voit dans les 48 vues (caché dans %d)" % [pres, caches])

	var essai := Camera3D.new()
	current_scene.add_child(essai)
	essai.make_current()
	for cas: Array in [["à 15 cm", 0.15, false], ["dedans", -0.05, false], ["à un mètre", 1.0, true]]:
		var boite := _boite()
		essai.global_position = Vector3(boite.end.x + float(cas[1]), boite.get_center().y, boite.get_center().z)
		await _images(3)
		_verifier(_se_voit() == cas[2], "la caméra %s de l'écu : il %s" % [cas[0], "se voit" if cas[2] else "ne se dessine plus"])

	# Le jeu le range pour porter un objet (porteur.gd) ou couper du bois (bucheron.gd) : il reste rangé.
	_ecu().visible = false
	await _images(5)
	_verifier(not _se_voit(), "rangé par le jeu, il ne revient pas tout seul, la caméra loin de lui")
	_ecu().visible = true
	await _images(5)
	_verifier(_se_voit(), "ressorti, il se voit")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
