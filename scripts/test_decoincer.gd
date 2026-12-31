extends SceneTree
## =============================================================================
## test_decoincer.gd — Le héros coincé deux secondes est remis sur son propre chemin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_decoincer.gd
## Sur la carte d'essai, au vrai contrôleur (la touche « avancer » tenue) : le héros marche dans
## un coin de murs posés pour l'essai et y reste planté ; il doit revenir, 2 m au plus, du côté
## d'où il vient, avec sa ligne au journal. Puis contre un mur seul, de biais : il glisse, rien
## ne le déplace.

const Cartes := preload("res://scripts/cartes.gd")

var _joueur: CharacterBody3D
var _lignes: Array[String] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	for nom in ["meteorites", "vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _lignes.append(t))
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_verifier(_joueur.has_node("Decoincer"), "le filet est sur le héros")
	await _le_coin()
	await _le_mur_de_biais()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Un lieu plat et libre, assez loin de tout : le héros y est posé, tourné vers -z.
func _poser(ou: Vector3) -> void:
	_joueur.velocity = Vector3.ZERO
	_joueur.global_position = ou
	_joueur.reset_physics_interpolation()
	_joueur.cap = PI  # devant() = (0, 0, -1)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	await _images(30)


func _mur(centre: Vector3, taille: Vector3, tour := 0.0) -> StaticBody3D:
	var corps := StaticBody3D.new()
	corps.name = "MurDEssai"
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	current_scene.add_child(corps)
	corps.global_transform = Transform3D(Basis(Vector3.UP, tour), centre)
	return corps


func _le_coin() -> void:
	print("-- dans un coin --")
	var depart: Vector3 = _joueur.global_position
	await _poser(depart)
	depart = _joueur.global_position
	# Un coin fermé, 5 m devant : deux murs en V qui se rejoignent sur l'axe.
	var pointe := depart + Vector3(0.0, 1.0, -5.0)
	var murs := [_mur(pointe + Vector3(-0.7, 0.0, 0.7), Vector3(0.3, 3.0, 2.2), PI / 4.0),
		_mur(pointe + Vector3(0.7, 0.0, 0.7), Vector3(0.3, 3.0, 2.2), -PI / 4.0)]
	_lignes.clear()
	Input.action_press("avancer")
	var coince_a := Vector3.INF
	var remis := false
	for i in 60 * 8:
		await physics_frame
		if coince_a == Vector3.INF and _lignes.any(func(l: String) -> bool: return "[heros] coincé" in l):
			remis = true
			break
	var apres: Vector3 = _joueur.global_position
	Input.action_release("avancer")
	var ligne: String = ""
	for l in _lignes:
		if "[heros] coincé" in l:
			ligne = l
	print("        ", ligne)
	_verifier(remis and "remis" in ligne and "MurDEssai" in ligne, "planté dans le coin : remis, au journal, avec les murs touchés")
	_verifier(apres.z > pointe.z + 0.3 and apres.distance_to(depart) < 5.5, "du côté d'où il vient, pas au-delà du coin (z %.2f, pointe %.2f)" % [apres.z, pointe.z])
	for mur in murs:
		mur.queue_free()
	await _images(5)


func _le_mur_de_biais() -> void:
	print("-- contre un mur seul, de biais --")
	await _poser(_joueur.global_position + Vector3(6.0, 0.0, 0.0))
	var ici: Vector3 = _joueur.global_position
	var mur := _mur(ici + Vector3(0.0, 1.0, -1.5), Vector3(4.0, 3.0, 0.3), 0.4)
	_lignes.clear()
	Input.action_press("avancer")
	await _images(60 * 3)
	Input.action_release("avancer")
	_verifier(not _lignes.any(func(l: String) -> bool: return "[heros] coincé" in l), "il glisse le long du mur : rien ne le déplace")
	mur.queue_free()
