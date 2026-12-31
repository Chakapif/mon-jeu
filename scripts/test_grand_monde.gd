extends SceneTree
## =============================================================================
## test_grand_monde.gd — Le grand monde de l'alpha : s'ouvre vite, se traverse sans trembler
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_grand_monde.gd
## Ouvert depuis le bouton de l'accueil, comme un joueur. Puis : d'un bord à l'autre (ouest-est et
## nord-sud), aux quatre coins à pied et en planant, le quadrillage, le journal, et aucune partie
## touchée. La traversée entière se fait plus vite que le héros (VITESSE_TRAVERSEE) pour tenir en
## peu de temps ; les coins, à sa vitesse. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Repere := preload("res://scripts/grand_monde/repere.gd")
const Accueil := preload("res://scripts/accueil.gd")
const CHOIX := "user://test_grand_monde_accueil.cfg"
const CARTE := "grand_monde"
## Depuis le bouton de l'accueil, la scène lue en fond pendant qu'on choisit (accueil.gd).
const OUVERTURE_VISEE_MS := 2000
const OUVERTURE_MAX_MS := 2000
const LECTURE_EN_FOND_MAX_S := 60.0
const VITESSE_TRAVERSEE := 60.0  # m/s : 8 km en un peu plus de deux minutes de jeu
## Une image à l'autre, le pas ne s'écarte pas plus de cela de celui attendu (part).
const TREMBLEMENT_MAX := 0.02
## Ce qui ne doit jamais être chargé ici.
const INTERDITS := ["res://scenes/essai.tscn", "res://scenes/main.tscn", "res://scenes/terrain.tscn",
	"res://scenes/chateau.tscn", "res://scenes/decors.tscn", "res://scenes/forest_far.tscn"]

var _echecs := 0
var _lignes: Array[String] = []
var _carte: Node3D
var _heros: CharacterBody3D
var _demi := 4096.0


func _initialize() -> void:
	_tout.call_deferred()


func _tout() -> void:
	print("=== Grand monde ===")
	print("moteur physique : %s" % ProjectSettings.get_setting("physics/3d/physics_engine"))
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	var avant := _parties()
	root.get_node("Sauvegarde")._automatique = true  # comme une vraie partie, avec fenêtre
	await _ouvrir_depuis_l_accueil()
	if _carte == null:
		print("RESUME : la carte ne s'ouvre pas, %d échec(s)" % (_echecs + 1))
		quit(1)
		return
	_verifier_le_lieu()
	await _tester_quadrillage_et_envol()
	await _traverser(Vector3(-_demi + 3.0, 0.0, 0.0), PI / 2.0, "d'ouest en est")
	await _traverser(Vector3(0.0, 0.0, -_demi + 3.0), 0.0, "du nord au sud")
	var marche := true
	for coin: Vector2 in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
		await _a_pied_au_coin(coin, marche)
		marche = not marche
		await _en_planant_au_coin(coin)
	_verifier_le_journal()
	await _revenir_a_l_accueil()
	_verifier(_parties() == avant and not FileAccess.file_exists(Cartes.CARTES[CARTE]["sauvegarde"]),
		"aucune partie n'a changé, et le grand monde n'en a écrit aucune")
	root.get_node("Sauvegarde")._automatique = false
	Accueil.chemin_choix = ""
	DirAccess.remove_absolute(CHOIX)
	print("RESUME : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


# Chaque fichier de partie et sa date : rien ne doit bouger.
func _parties() -> Dictionary:
	var vues := {}
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("sauvegarde"):
			vues[fichier] = FileAccess.get_modified_time("user://" + fichier)
	return vues


func _ouvrir_depuis_l_accueil() -> void:
	print("\n-- Ouverture --")
	# Comme un joueur qui y a déjà joué : sans fenêtre, l'accueil ne lit en fond que la dernière choisie.
	var choix := ConfigFile.new()
	choix.set_value("accueil", "carte", CARTE)
	choix.save(CHOIX)
	Accueil.chemin_choix = CHOIX
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(5)
	var scene: String = Cartes.CARTES[CARTE]["scene"]
	var debut_fond := Time.get_ticks_msec()
	while ResourceLoader.load_threaded_get_status(scene) == ResourceLoader.THREAD_LOAD_IN_PROGRESS \
			and Time.get_ticks_msec() - debut_fond < LECTURE_EN_FOND_MAX_S * 1000.0:
		await process_frame
	for chemin: String in Cartes.CARTES[CARTE].get("lire_aussi", []):
		while ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_IN_PROGRESS \
				and Time.get_ticks_msec() - debut_fond < LECTURE_EN_FOND_MAX_S * 1000.0:
			await process_frame
	var etat := ResourceLoader.load_threaded_get_status(scene)
	print("MESURE : lue en fond pendant l'accueil en %d ms (état %d)" % [Time.get_ticks_msec() - debut_fond, etat])
	_verifier(etat == ResourceLoader.THREAD_LOAD_LOADED, "l'accueil lit la carte en fond pendant qu'on choisit (%d ms)" % (Time.get_ticks_msec() - debut_fond))
	var bouton: Button = null
	for b: Button in current_scene.find_children("Bouton", "Button", true, false):
		if b.text == Cartes.CARTES[CARTE]["nom"]:
			bouton = b
	_verifier(bouton != null and bouton.is_visible_in_tree(), "l'accueil a le bouton « %s »" % Cartes.CARTES[CARTE]["nom"])
	if bouton == null:
		return
	var debut := Time.get_ticks_msec()
	bouton.pressed.emit()
	for i in 60 * 30:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[CARTE]["scene"] \
				and current_scene.is_node_ready():
			break
	var duree := Time.get_ticks_msec() - debut
	if current_scene == null or current_scene.scene_file_path != Cartes.CARTES[CARTE]["scene"]:
		_verifier(false, "la carte s'ouvre depuis l'accueil")
		return
	_carte = current_scene
	_heros = _carte.get_node("Player")
	_demi = float(_carte.reglages["cote_m"]) / 2.0
	root.get_node("Debug").noter("carte", "test : grand monde ouvert en %d ms depuis le bouton de l'accueil (dont %d ms pour la carte elle-même)" % [
		duree, _carte.duree_ouverture_ms])
	print("MESURE : ouvert en %d ms depuis le bouton (but : %d ms), dont %d ms pour la carte elle-même%s" % [
		duree, OUVERTURE_VISEE_MS, _carte.duree_ouverture_ms, "" if duree < OUVERTURE_VISEE_MS else " — PAS ENCORE ATTEINT"])
	_verifier(duree < OUVERTURE_MAX_MS, "ouvert en %d ms depuis le bouton (moins de %d ms)" % [duree, OUVERTURE_MAX_MS])
	var charges := INTERDITS.filter(func(chemin: String) -> bool: return ResourceLoader.has_cached(chemin))
	_verifier(charges.is_empty(), "rien de la carte de 500 m ni de la carte d'essai n'est chargé %s" % [charges])
	await _images(30)


func _verifier_le_lieu() -> void:
	print("\n-- Le lieu --")
	var reglages: String = Cartes.CARTES[CARTE]["reglages"]
	_verifier(reglages == "essai+mondes/grand_monde" and Catalogue._surcouche == reglages, "réglages « %s » : ceux de la carte d'essai, comme le grand siège" % reglages)
	_verifier(Catalogue.systeme_actif("heros_realiste") and Catalogue.systeme_actif("themes_interface"), "le héros réaliste et l'interface de la carte d'essai")
	_verifier(Catalogue.systeme_actif("longue_vue") and not Catalogue.systeme_actif("gare") and not Catalogue.systeme_actif("vagues")
		and not Catalogue.systeme_actif("histoire") and not Catalogue.systeme_actif("tout_perdu_a_la_mort"),
		"longue-vue allumée ; gare, vagues, histoire et partie perdue à la mort éteintes")
	_verifier(get_nodes_in_group("prechauffage").is_empty(), "aucun écran « Chargement… »")
	var forme := _carte.get_node("Terrain/Sol/Collision").shape as WorldBoundaryShape3D
	var dessin: PlaneMesh = _carte.get_node("Terrain/Sol/Mesh").mesh
	_verifier(forme != null and forme.plane == Plane(Vector3.UP, 0.0) and dessin.size == Vector2(_demi * 2.0, _demi * 2.0),
		"sol de %d m × %d m, centré sur l'origine, sur un plan exact" % [dessin.size.x, dessin.size.y])
	_verifier(get_nodes_in_group("ennemis").is_empty() and get_nodes_in_group("pnj_amicaux").is_empty()
		and not _carte.has_node("Vagues") and not _carte.has_node("Gare"), "ni ennemi, ni habitant, ni vague, ni gare")
	_verifier(not _carte.get_node("Minimap/ZoneMinimap/Cadre").visible, "la minicarte est éteinte")
	_verifier(_carte.has_node("LongueVue") and _heros.has_node("VolMJ"), "la longue-vue est posée")
	_verifier(not root.get_node("Sauvegarde").actif, "la sauvegarde est éteinte")
	var depart := _heros.global_position
	_verifier(_heros.is_on_floor() and absf(depart.y) < 0.1 and absf(depart.x) < 0.01 and absf(depart.z) < 0.01,
		"le héros est debout au centre exact : (%.3f ; %.3f), y %.3f" % [depart.x, depart.z, depart.y])
	var limite: StaticBody3D = _carte.get_node("Limite")
	_verifier(limite.get_child_count() == 12 and absf(((limite.get_node("Est") as CollisionShape3D).shape as WorldBoundaryShape3D).plane.distance_to(Vector3(_demi, 0.0, 0.0))) < 0.001,
		"le bord est à %.0f m du centre, tiré du même côté" % _demi)
	var etiquette: Label = _carte.get_node("Repere").etiquette
	_verifier(etiquette.visible and "bord à %d m" % roundi(_demi) in etiquette.text, "position et bord affichés : %s" % etiquette.text.replace("\n", " / "))


func _touche(code: Key) -> void:
	var appui := InputEventKey.new()
	appui.physical_keycode = code
	appui.pressed = true
	Input.parse_input_event(appui)
	await process_frame
	var relache := appui.duplicate()
	relache.pressed = false
	Input.parse_input_event(relache)
	await process_frame


func _tester_quadrillage_et_envol() -> void:
	print("\n-- Quadrillage et envol --")
	var repere: Node = _carte.get_node("Repere")
	var sol: ShaderMaterial = _carte.get_node("Terrain/Sol/Mesh").mesh.material
	_verifier(not repere.quadrillage and not sol.get_shader_parameter("quadrillage"), "quadrillage éteint au départ")
	await _touche(KEY_L)
	_verifier(repere.quadrillage and sol.get_shader_parameter("quadrillage"), "L l'allume")
	await _touche(KEY_L)
	_verifier(not repere.quadrillage, "L l'éteint")
	await _touche(KEY_L)  # allumé pour la suite, comme pour les photos
	await _touche(KEY_U)
	var vol: Node = _heros.get_node("VolPlane")
	_verifier(vol.actif(), "U lance le vol plané")
	var plus_haut := 0.0
	for i in 60 * 30:
		await physics_frame
		plus_haut = maxf(plus_haut, _heros.global_position.y)
		if not vol.actif() and _heros.is_on_floor():
			break
	_verifier(plus_haut > 30.0 and _heros.is_on_floor() and absf(_heros.global_position.y) < 0.05,
		"il monte à %.0f m, plane et se pose debout en %s" % [plus_haut, Repere.texte_lieu(_heros.global_position)])


func _poser(lieu: Vector3, cap: float) -> void:
	_heros.global_position = lieu + Vector3(0.0, 0.2, 0.0)
	_heros.velocity = Vector3.ZERO
	_heros.cap = cap
	_heros.knight.rotation.y = cap + _heros.decalage_orientation
	_heros.reset_physics_interpolation()
	await _images(20)


## Toujours dedans, et la caméra aussi.
func _dedans(point: Vector3) -> bool:
	return absf(point.x) < _demi and absf(point.z) < _demi


func _camera() -> Camera3D:
	return _heros.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


func _squelette_net() -> bool:
	for squelette: Skeleton3D in _heros.knight.find_children("*", "Skeleton3D", true, false):
		for n in squelette.get_bone_count():
			if not squelette.get_bone_global_pose(n).origin.is_finite():
				return false
	return true


## D'un bord à l'autre en ligne droite, jusqu'au mur d'en face.
func _traverser(depart: Vector3, cap: float, nom: String) -> void:
	print("\n-- Traversée %s --" % nom)
	await _poser(depart, cap)
	var sens := Vector3(sin(cap), 0.0, cos(cap))
	var travers := sens.cross(Vector3.UP)
	var vitesse_du_heros: float = _heros.vitesse
	_heros.vitesse = VITESSE_TRAVERSEE
	var attendu := VITESSE_TRAVERSEE / Engine.physics_ticks_per_second
	Input.action_press("avancer")
	var avant := _heros.global_position
	var ecart_pas := 0.0
	var y_min := INF
	var y_max := -INF
	var ou_bas := ""
	var en_l_air := 0
	var ou_l_air := ""
	var sauts := 0
	var derive := 0.0
	var chevalier_min := Vector3.INF
	var chevalier_max := -Vector3.INF
	var dehors := 0
	var images := 0
	var limite := int(2.0 * _demi / VITESSE_TRAVERSEE * Engine.physics_ticks_per_second * 1.2)
	while images < limite:
		await physics_frame
		images += 1
		var ici := _heros.global_position
		var pas := (ici - avant) * Vector3(1, 0, 1)
		var reste := _demi - ici.dot(sens)
		if images > 30 and reste > 2.0:  # en régime, loin du mur
			ecart_pas = maxf(ecart_pas, absf(pas.length() - attendu) / attendu)
			var decale: Vector3 = _heros.knight.global_position - ici
			chevalier_min = chevalier_min.min(decale)
			chevalier_max = chevalier_max.max(decale)
		if pas.length() > 5.0:
			sauts += 1  # ramené ailleurs : tombé au travers
		if ici.y < y_min:
			y_min = ici.y
			ou_bas = "image %d, %s" % [images, Repere.texte_lieu(ici)]
		y_max = maxf(y_max, ici.y)
		if not _heros.is_on_floor():
			en_l_air += 1
			ou_l_air = "image %d, %s" % [images, Repere.texte_lieu(ici)]
		derive = maxf(derive, absf((ici - depart).dot(travers)))
		dehors += 0 if _dedans(ici) and _dedans(_camera().global_position) else 1
		avant = ici
		if reste < 1.0 and pas.length() < attendu * 0.1:
			break  # contre le mur
	# Contre le mur, la touche tenue : il ne passe pas, ne vibre pas.
	var contre := _heros.global_position
	var bouge := 0.0
	var y_contre := INF
	for i in 60:
		await physics_frame
		bouge = maxf(bouge, _heros.global_position.distance_to(contre))
		y_contre = minf(y_contre, _heros.global_position.y)
		dehors += 0 if _dedans(_heros.global_position) and _dedans(_camera().global_position) else 1
	Input.action_release("avancer")
	_heros.vitesse = vitesse_du_heros
	var camera := _camera().global_position
	var camera_bouge := 0.0
	await _images(30)
	camera = _camera().global_position
	for i in 30:
		await physics_frame
		camera_bouge = maxf(camera_bouge, _camera().global_position.distance_to(camera))
	var arrive := _demi - _heros.global_position.dot(sens)
	_verifier(arrive < 1.0 and arrive > 0.0, "arrivé au bord d'en face en %d images (%.1f s de jeu), à %.2f m du bord" % [
		images, float(images) / Engine.physics_ticks_per_second, arrive])
	_verifier(sauts == 0 and y_min > -0.05 and y_max < 0.25 and en_l_air <= 2,
		"jamais au travers du sol : y de %.3f (%s) à %.3f m, %d images en l'air (la dernière : %s), %d sauts de place" % [
			y_min, ou_bas, y_max, en_l_air, ou_l_air, sauts])
	_verifier(ecart_pas < TREMBLEMENT_MAX and derive < 0.05,
		"sans trembler : le pas s'écarte d'au plus %.2f %% de %.3f m, %.3f m de dérive" % [ecart_pas * 100.0, attendu, derive])
	_verifier((chevalier_max - chevalier_min).length() < 0.01,
		"le chevalier reste net sur le héros : écart %.4f m d'un bout à l'autre" % (chevalier_max - chevalier_min).length())
	_verifier(dehors == 0 and bouge < 0.01 and y_contre > -0.05, "le mur l'arrête sans vibrer (%.4f m, y min %.3f) ; héros et caméra toujours dedans (%d images dehors)" % [
		bouge, y_contre, dehors])
	_verifier(camera_bouge < 0.002 and _dedans(camera) and _squelette_net(),
		"au bord, la caméra est immobile (%.4f m) et le squelette net" % camera_bouge)


## Pousser vers le coin, en courant ou en marchant (Maj), jusqu'à y être coincé.
func _a_pied_au_coin(coin: Vector2, en_marchant: bool) -> void:
	var nom := "coin (%+d ; %+d)" % [coin.x, coin.y]
	print("\n-- %s, %s --" % [nom, "en marchant" if en_marchant else "en courant"])
	var cap := atan2(coin.x, coin.y)
	var recul := 8.0 if en_marchant else 20.0
	await _poser(Vector3(coin.x * (_demi - recul), 0.0, coin.y * (_demi - recul)), cap)
	if en_marchant:
		Input.action_press("marcher")
	Input.action_press("avancer")
	var y_min := INF
	var dehors := 0
	var lieux: Array[Vector3] = []
	var ou_bas := ""
	for i in 60 * 8:
		await physics_frame
		if _heros.global_position.y < y_min:
			y_min = _heros.global_position.y
			ou_bas = "image %d, %s" % [i, Repere.texte_lieu(_heros.global_position)]
		dehors += 0 if _dedans(_heros.global_position) and _dedans(_camera().global_position) else 1
		lieux.append(_heros.global_position)
	Input.action_release("avancer")
	Input.action_release("marcher")
	var fin := lieux[-1]
	var bouge := 0.0
	for lieu: Vector3 in lieux.slice(-60):
		bouge = maxf(bouge, lieu.distance_to(fin))
	var bords := Vector2(_demi - absf(fin.x), _demi - absf(fin.z))
	_verifier(bords.x < 1.0 and bords.y < 1.0 and dehors == 0, "%s : coincé dans le coin (%.2f m ; %.2f m des bords), héros et caméra dedans" % [nom, bords.x, bords.y])
	_verifier(bouge < 0.01 and y_min > -0.05 and _heros.is_on_floor(), "%s : sans vibrer (%.4f m sur la dernière seconde), debout (y min %.3f, %s)" % [nom, bouge, y_min, ou_bas])
	_verifier(_squelette_net(), "%s : le squelette reste net" % nom)


## Planer vers le coin depuis 100 m de chaque bord : le mur arrête le vol, il retombe dedans.
func _en_planant_au_coin(coin: Vector2) -> void:
	var nom := "coin (%+d ; %+d) en planant" % [coin.x, coin.y]
	await _poser(Vector3(coin.x * (_demi - 100.0), 0.0, coin.y * (_demi - 100.0)), atan2(coin.x, coin.y))
	var vol: Node = _heros.get_node("VolPlane")
	_verifier(_carte.get_node("Repere").s_envoler(), "%s : il s'envole" % nom)
	var dehors := 0
	var sauts := 0
	var y_min := INF
	var avant := _heros.global_position
	var images := 0
	while images < 60 * 40:
		await physics_frame
		images += 1
		var ici := _heros.global_position
		dehors += 0 if _dedans(ici) and _dedans(_camera().global_position) else 1
		sauts += 1 if ici.distance_to(avant) > 5.0 else 0
		y_min = minf(y_min, ici.y)
		avant = ici
		if images > 30 and not vol.actif() and _heros.is_on_floor():
			break
	var fin := _heros.global_position
	_verifier(not vol.actif() and _heros.is_on_floor() and absf(fin.y) < 0.05,
		"%s : posé debout en %s après %.1f s" % [nom, Repere.texte_lieu(fin), float(images) / Engine.physics_ticks_per_second])
	_verifier(dehors == 0 and sauts == 0 and y_min > -0.05, "%s : jamais dehors ni au travers du sol (y min %.3f, %d images dehors)" % [nom, y_min, dehors])


func _verifier_le_journal() -> void:
	print("\n-- Journal --")
	for attendu: String in ["se lit en fond pendant l'accueil", "lue en fond depuis", "grand monde ouvert en", "aucune partie lue ni écrite", "quadrillage du grand monde allumé",
			"décollage", "bord du grand monde atteint", "grand monde, héros en"]:
		_verifier(_lignes.any(func(l: String) -> bool: return attendu in l), "au journal : « %s »" % attendu)


func _revenir_a_l_accueil() -> void:
	print("\n-- Retour à l'accueil --")
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	_verifier(Catalogue._surcouche == "" and root.get_node("Sauvegarde").carte == "", "à l'accueil, plus rien du grand monde")
