extends SceneTree
## =============================================================================
## test_decoincer.gd — Le héros coincé deux secondes est remis sur son propre chemin
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_decoincer.gd
## Sur la carte d'essai, au vrai contrôleur (la touche « avancer » tenue) : le héros marche, et
## un enclos de lisses serré, posé pour l'essai, le prend de tous côtés ; il doit revenir, 2 m au plus, en
## arrière sur son chemin, avec sa ligne au journal. Pris de même avec une porte refermée
## derrière lui : il reste de son côté. Pris avec un ennemi au contact : remis après 4 s. Encerclé
## d'ennemis, dos à un mur ou dans un coin, étourdi, ou mené par autre chose : jamais. Poussant un mur
## de face, exprès, ou le longeant de biais : rien. Entré sous une forme en pente trop basse (la rampe
## du phare, 31/12), touche tenue ou tapotée : il en ressort. Partie rouverte déjà coincé, sans
## chemin gardé : remis à côté, jamais de l'autre côté d'une herse.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")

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
		if ennemi is Node3D and ennemi.global_position.distance_to(_joueur.global_position) < 60.0:
			ennemi.global_position += Vector3(0.0, 80.0, 0.0)  # au-dessus des essais : un ennemi proche l'éteint
	_verifier(_joueur.has_node("Decoincer"), "le filet est sur le héros")
	var depart: Vector3 = _joueur.global_position
	await _pris()
	await _pris_porte_fermee()
	await _pris_ennemi_au_contact()
	await _mur_pousse_expres()
	await _le_mur_de_biais()
	await _sous_une_forme_basse(false)
	await _sous_une_forme_basse(true)
	for barrage in ["", "herse tout autour", "herse derrière", "porte derrière"]:
		await _rouvert_deja_coince(barrage)
	_joueur.global_position = depart
	await _pris_un_mort_a_cote()
	await _encercle(false)
	await _encercle(true)
	await _pris_sans_pouvoir_pousser()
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
	corps.name = "MurDEssai%d" % get_nodes_in_group("murs_d_essai").size()
	corps.add_to_group("murs_d_essai")
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	corps.add_child(forme)
	current_scene.add_child(corps)
	corps.global_transform = Transform3D(Basis(Vector3.UP, tour), centre)
	return corps


# Un enclos de lisses serré sur lui (1 cm de jeu) : il ne peut aller dans aucun sens, et voit
# son chemin entre les lisses, aux pieds, à la taille, à la tête. Des blocs pleins ne vont pas :
# le moteur l'en sort de lui-même.
func _prendre(c: Vector3) -> Array[StaticBody3D]:
	var lisses: Array[StaticBody3D] = []
	var bord := 0.35 + 0.01 + 0.03
	for haut: float in [0.6, 1.2]:
		for cote: float in [-1.0, 1.0]:
			lisses.append(_mur(c + Vector3(0.0, haut, cote * bord), Vector3(0.84, 0.2, 0.06)))
			lisses.append(_mur(c + Vector3(cote * bord, haut, 0.0), Vector3(0.06, 0.2, 0.84)))
	return lisses


# Il marche une seconde vers -z, puis est pris, la touche toujours tenue, au plus 5 s.
func _marcher_puis_prendre(decale: Vector3, avec: Callable) -> Dictionary:
	await _poser(_joueur.global_position + decale)
	_lignes.clear()
	Input.action_press("avancer")
	await _images(60)
	var pris_en: Vector3 = _joueur.global_position
	var blocs := _prendre(pris_en)
	var autres: Array = avec.call(pris_en)
	var ligne := ""
	var images := 0
	for i in 60 * 7:
		await physics_frame
		images += 1
		for l in _lignes:
			if "[heros] coincé" in l:
				ligne = l
		if ligne != "":
			break
	await physics_frame
	var apres: Vector3 = _joueur.global_position
	Input.action_release("avancer")
	print("        ", ligne if ligne != "" else "(rien au journal)")
	for corps in blocs + autres:
		if corps is StaticBody3D:
			corps.queue_free()
	await _images(5)
	return {"ligne": ligne, "pris_en": pris_en, "apres": apres, "secondes": images / 60.0}


func _pris() -> void:
	print("-- pris de tous côtés --")
	var fin: Dictionary = await _marcher_puis_prendre(Vector3.ZERO, func(_c: Vector3) -> Array: return [])
	var ligne: String = fin["ligne"]
	var dz: float = fin["apres"].z - fin["pris_en"].z
	_verifier("remis" in ligne and "MurDEssai" in ligne, "pris : remis, au journal, avec les lisses touchées")
	_verifier(dz > 0.6 and dz < 2.2, "en arrière sur son chemin, hors de l'enclos (%.2f m)" % dz)


func _pris_porte_fermee() -> void:
	print("-- pris, une porte refermée derrière lui --")
	var porte_z := [0.0]
	var fin: Dictionary = await _marcher_puis_prendre(Vector3(6.0, 0.0, 0.0), func(c: Vector3) -> Array:
		porte_z[0] = c.z + 0.85
		var porte := _mur(Vector3(c.x, c.y + 1.5, c.z + 0.85), Vector3(4.0, 3.0, 0.2))
		porte.name = "PorteDEssai"
		return [porte])
	var ligne: String = fin["ligne"]
	_verifier("aucune place" in ligne and "PorteDEssai" in ligne, "la porte cache toutes les places : il n'est pas remis, le journal la nomme")
	_verifier(fin["apres"].z < porte_z[0], "il reste de son côté de la porte (z %.2f, porte %.2f)" % [fin["apres"].z, porte_z[0]])


func _pris_ennemi_au_contact() -> void:
	print("-- pris, un ennemi au contact --")
	var pris := [null, Vector3.ZERO]
	var fin: Dictionary = await _marcher_puis_prendre(Vector3(6.0, 0.0, 0.0), func(c: Vector3) -> Array:
		for e in get_nodes_in_group("ennemis"):
			if e is Node3D and is_instance_valid(e):
				pris[0] = e
				pris[1] = e.global_position
				e.global_position = c + Vector3(1.0, 0.0, 0.0)
				break
		return [])
	if pris[0] == null:
		_verifier(false, "un ennemi sur la carte d'essai, pour l'essai")
		return
	if is_instance_valid(pris[0]):
		pris[0].global_position = pris[1]
	_verifier("remis" in fin["ligne"] and "malgré le combat" in fin["ligne"], "pris par le décor, un ennemi vivant à un mètre : remis quand même, et le journal le dit")
	_verifier(fin["secondes"] > 3.8 and fin["secondes"] < 4.6, "pas avant d'avoir poussé quatre secondes (%.1f s)" % fin["secondes"])
	_verifier(fin["apres"].distance_to(fin["pris_en"]) < 2.2, "à %.1f m de là, pas plus" % fin["apres"].distance_to(fin["pris_en"]))


# Abattu, il reste dans le groupe tant que son corps est là : il ne retient plus le filet.
func _pris_un_mort_a_cote() -> void:
	print("-- pris, un mort à côté --")
	var mort: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	mort.id_pnj = "squelette_guerrier"
	mort.position = _joueur.global_position + Vector3(0.0, 80.0, 0.0)
	current_scene.add_child(mort)
	await _images(5)
	mort.subir_degats(9999999)
	var fin: Dictionary = await _marcher_puis_prendre(Vector3(6.0, 0.0, 0.0), func(c: Vector3) -> Array:
		mort.process_mode = Node.PROCESS_MODE_DISABLED
		mort.global_position = c + Vector3(1.5, 0.0, 0.0)
		return [])
	_verifier(is_instance_valid(mort) and mort.is_in_group("ennemis") and not mort.est_vivant(), "son corps est encore là, dans le groupe des ennemis")
	_verifier("remis" in str(fin["ligne"]), "un mort ne se bat plus : le héros est remis")
	if is_instance_valid(mort):
		mort.queue_free()
	await _images(5)


# Un ennemi qui bloque n'est pas un décor qui bloque : douze secondes à pousser, le filet ne fait rien.
func _encercle(dans_un_coin: bool) -> void:
	var nom := "dans un coin" if dans_un_coin else "dos à un mur"
	print("-- encerclé d'ennemis, %s --" % nom)
	await _poser(_joueur.global_position + Vector3(-6.0, 0.0, 0.0))
	var c: Vector3 = _joueur.global_position
	# Devant lui (-z) les ennemis ; derrière (+z) le mur, et un second à +x dans le coin.
	var murs: Array = [_mur(c + Vector3(0.0, 1.5, 0.36 + 0.15), Vector3(6.0, 3.0, 0.3))]
	if dans_un_coin:
		murs.append(_mur(c + Vector3(0.36 + 0.15, 1.5, 0.0), Vector3(0.3, 3.0, 6.0)))
	var autour: Array[Node3D] = []
	for i in 9:
		var angle := PI * i / 8.0
		var place := c + Vector3(cos(angle), 0.0, -sin(angle)) * 0.77  # corps à corps : 0,35 m de rayon pour lui, 0,40 pour eux
		if dans_un_coin and place.x > c.x + 0.2:
			continue
		# Un vrai squelette, sans ses gestes ni ses pas ; son corps est posé à part, pour qu'il soit tout de suite là.
		var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
		ennemi.id_pnj = "squelette_guerrier"
		ennemi.position = place
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		current_scene.add_child(ennemi)
		var corps := StaticBody3D.new()
		corps.collision_layer = 2
		var forme := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.4
		capsule.height = 1.7
		forme.shape = capsule
		forme.position.y = 0.85
		corps.add_child(forme)
		corps.process_mode = Node.PROCESS_MODE_ALWAYS
		ennemi.add_child(corps)
		autour.append(ennemi)
	_joueur.global_position = c
	await _images(2)
	_lignes.clear()
	var filet: Node = _joueur.get_node("Decoincer")
	var pris: bool = filet._pris_de_tous_cotes()
	var decor: bool = filet._pris_par_le_decor()
	var saut := 0.0
	for touche: String in ["avancer", "reculer", "pas_droite"]:
		Input.action_press(touche)
		for i in 60 * 4 + 30:
			var avant: Vector3 = _joueur.global_position
			await physics_frame
			saut = maxf(saut, _joueur.global_position.distance_to(avant))
		Input.action_release(touche)
	print("        bloqué de tous côtés : %s, par le décor seul : %s ; %d ennemis autour" % [pris, decor, autour.size()])
	_verifier(pris and not decor, "%s : bloqué de tous côtés, mais pas par le décor" % nom)
	_verifier(not _lignes.any(func(l: String) -> bool: return "[heros] coincé" in l) and saut < 0.3, "le filet ne l'a jamais déplacé (%.2f m au plus en une image)" % saut)
	for n: Node in murs + autour:
		n.queue_free()
	await _images(5)


# Dans l'enclos : étourdi, ou mené par un autre script, il ne pousse pas vraiment.
func _pris_sans_pouvoir_pousser() -> void:
	for cas: String in ["étourdi", "mené par autre chose (assis, une scène)"]:
		print("-- pris, %s --" % cas)
		await _poser(_joueur.global_position + Vector3(-6.0, 0.0, 0.0))
		Input.action_press("avancer")
		await _images(60)
		var la: Vector3 = _joueur.global_position
		var blocs := _prendre(la)
		_lignes.clear()
		if cas != "étourdi":
			_joueur.set_physics_process(false)
		for i in 60 * 8:
			if cas == "étourdi" and i % 30 == 0:
				Etourdissement.appliquer(_joueur, 2.0)
			await physics_frame
		_verifier(_joueur.global_position.distance_to(la) < 0.15 and not _lignes.any(func(l: String) -> bool: return "[heros] coincé" in l), "%s : rien" % cas)
		_joueur.set_physics_process(true)
		Input.action_release("avancer")
		for b: Node in blocs:
			b.queue_free()
		await _images(200)


func _mur_pousse_expres() -> void:
	print("-- un mur poussé de face, exprès --")
	await _poser(_joueur.global_position + Vector3(6.0, 0.0, 0.0))
	var ici: Vector3 = _joueur.global_position
	var mur := _mur(ici + Vector3(0.0, 1.0, -1.5), Vector3(4.0, 3.0, 0.3))
	_lignes.clear()
	Input.action_press("avancer")
	await _images(60 * 4)
	var apres: Vector3 = _joueur.global_position
	Input.action_release("avancer")
	_verifier(not _lignes.any(func(l: String) -> bool: return "[heros] coincé" in l), "adossé, il peut reculer : rien ne se passe")
	_verifier(apres.z < ici.z - 0.5, "il est resté contre le mur (avancé de %.2f m)" % (ici.z - apres.z))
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


# Un plafond en pente : 2,3 m d'un côté, 1,5 m de l'autre, comme sous la rampe du phare. Il y entre en
# marchant, et s'y prend.
func _sous_une_forme_basse(tapote: bool) -> void:
	print("-- entré sous une forme trop basse, touche %s --" % ("tapotée" if tapote else "tenue"))
	await _poser(_joueur.global_position + Vector3(8.0, 0.0, 0.0))
	var ici: Vector3 = _joueur.global_position
	var plafond := StaticBody3D.new()
	plafond.name = "PlafondDEssai"
	var forme := CollisionShape3D.new()
	var coque := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x: float in [-1.5, 1.5]:
		for bout: Array in [[-1.5, 2.3], [-4.5, 1.46]]:  # z devant lui, hauteur du dessous
			points.append(ici + Vector3(x, bout[1], bout[0]))
			points.append(ici + Vector3(x, bout[1] + 0.3, bout[0]))
	coque.points = points
	forme.shape = coque
	plafond.add_child(forme)
	current_scene.add_child(plafond)
	_lignes.clear()
	var ligne := ""
	var fond := ici
	for i in 60 * 9:
		if not tapote or i % 40 < 28:
			Input.action_press("avancer")
		else:
			Input.action_release("avancer")
		await physics_frame
		for l in _lignes:
			if "[heros] coincé" in l:
				ligne = l
		if ligne != "":
			break
		if _joueur.global_position.z < fond.z:
			fond = _joueur.global_position
	Input.action_release("avancer")
	await _images(5)
	var pres := get_nodes_in_group("ennemis").filter(func(e: Node) -> bool: return e is Node3D and e.global_position.distance_to(fond) < 6.0)
	print("        ", ligne if ligne != "" else "(rien au journal)", " ; le plus loin : %.2f m ; %d ennemi(s) à moins de 6 m" % [ici.z - fond.z, pres.size()])
	_verifier(ici.z - fond.z > 1.8, "il est entré dessous")
	_verifier("remis" in ligne and "PlafondDEssai" in ligne, "remis, le journal nomme la forme")
	_verifier(_joueur.global_position.z > fond.z + 0.2, "en arrière sur son chemin (%.2f m)" % (_joueur.global_position.z - fond.z))
	plafond.queue_free()
	await _images(5)


# Pris dès l'ouverture : le filet n'a aucun chemin gardé. Une herse (des barreaux tous les 20 cm) ou une
# porte fermée juste derrière lui, ou une herse tout autour : il ne passe jamais de l'autre côté.
func _rouvert_deja_coince(barrage: String) -> void:
	print("-- partie rouverte déjà coincé%s --" % (", " + barrage if barrage != "" else ""))
	# Il revient sur ses pas pour les deux derniers : plus à l'est, c'est le village et ses ennemis.
	await _poser(_joueur.global_position + Vector3(-8.0 if barrage.ends_with("derrière") else 8.0, 0.0, 0.0))
	var ici: Vector3 = _joueur.global_position
	var blocs := _prendre(ici)
	if barrage.begins_with("herse"):
		for cote in (4 if barrage.ends_with("autour") else 1):
			var demi := 4 if barrage.ends_with("autour") else 20
			for k in range(-demi, demi + 1):
				var barreau := _mur(ici + Vector3(k * 0.2, 1.25, 0.75).rotated(Vector3.UP, cote * TAU / 4.0), Vector3(0.05, 2.5, 0.05))
				barreau.name = "Herse"
				blocs.append(barreau)
	elif barrage.begins_with("porte"):
		var porte := _mur(ici + Vector3(0.0, 1.25, 0.75), Vector3(8.0, 2.5, 0.12))
		porte.name = "PorteDEssai"
		blocs.append(porte)
	var filet := _joueur.get_node("Decoincer")
	filet.set("_chemin", [ici + Vector3(0.0, 0.0, 9.0)] as Array[Vector3])  # un pas, mais loin d'ici
	filet.set("_immobile", 0.0)
	_lignes.clear()
	Input.action_press("avancer")
	var ligne := ""
	for i in 60 * 5:
		await physics_frame
		for l in _lignes:
			if "[heros] coincé" in l:
				ligne = l
		if ligne != "":
			break
	await physics_frame
	var loin: float = Vector2(_joueur.global_position.x - ici.x, _joueur.global_position.z - ici.z).length()
	Input.action_release("avancer")
	print("        ", ligne if ligne != "" else "(rien au journal)")
	if barrage.ends_with("autour"):
		_verifier("aucune place" in ligne and loin < 0.5, "il reste dans la herse (%.2f m)" % loin)
	else:
		if barrage != "":
			_verifier(_joueur.global_position.z < ici.z + 0.75 - 0.3, "du même côté : z %+.2f, le barrage à +0.75" % (_joueur.global_position.z - ici.z))
		_verifier("sans chemin gardé" in ligne and loin > 0.4 and loin < 2.3, "remis à côté, en vue (%.2f m)" % loin)
	for corps in blocs:
		corps.queue_free()
	await _images(5)
