extends "res://scripts/test_donjon_ouvert.gd"
## Piquer et remonter en vol plané, et la jauge de vitesse (carte d'essai).
##   godot --headless --path . -s res://scripts/test_pique.gd
## Code de sortie 1 si un test échoue. Les outils sont ceux du test du donjon.

## Un grand ciel vide, au-dessus de la plaine.
const CIEL := Vector3(-60.0, 90.0, 60.0)
## Au-dessus du château, quatre cents mètres de ciel vers l'ouest.
const LONG_CIEL := Vector3(170.0, 90.0, 60.0)
const PLEIN_PIQUE := -55.0  # degrés du regard
const PLEINE_REMONTEE := 20.0
const SuiviQuetes := preload("res://scripts/suivi_quetes.gd")
const TestThemes := preload("res://scripts/test_themes_interface.gd")

var _vol: Node3D
var _barre: ProgressBar


func _lancer() -> void:
	print("\n-- Carte de jeu : inchangée --")
	await _ouvrir("jeu")
	_preparer()
	await _en_vol(CIEL, PLEIN_PIQUE)
	await _images(60)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0) and not _barre.visible and _vol.jauge() == 0.0,
		"regard vers le bas : il plane comme avant, sans jauge")

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	_verifier(current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"], "carte d'essai chargée")
	_calmer()
	_preparer()
	_ouvrir_le_journal()
	await _tester_pique()
	await _tester_pas_de_vol_infini()
	await _tester_departs()
	await _tester_posers()
	await _tester_vol_de_combat()
	_regarder(-20.0)
	_finir()


func _preparer() -> void:
	# Quatre fois plus vite, avec les mêmes pas de 1/60 s qu'en jeu.
	Engine.physics_ticks_per_second = 240
	Engine.time_scale = 4.0
	_vol = _joueur.get_node("VolPlane")
	_vol._vif = null  # les règles des autres cartes ; allumé, voir test_vol_combat_vif.gd
	_barre = current_scene.get_node("Hud/Racine/ZoneVitales/BarreVitesse")


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _regarder(degres: float) -> void:
	_joueur.camera_rig.pitch_pivot.rotation.x = deg_to_rad(degres)


## En vol plané à [param ou], « avancer » tenu, le regard à [param degres].
func _en_vol(ou: Vector3, degres: float, cap := 0.0, avancer := true) -> void:
	_vol.arreter()
	_vol.decoller()
	_poser(ou)
	_vol._derniere_position = ou
	_vol._planer()
	_joueur.cap = cap
	_vol._cap = cap
	_regarder(degres)
	if avancer:
		Input.action_press("avancer")
	else:
		Input.action_release("avancer")
	await physics_frame


func _tester_pique() -> void:
	print("\n-- Piquer, redresser, remonter --")
	var camera: Camera3D = _bras.get_node("Camera3D")
	var vue := camera.fov
	_verifier(not _barre.visible, "à pied : pas de jauge")
	await _en_vol(CIEL, PLEIN_PIQUE, 0.0, false)
	await _images(60)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0) and _vol.jauge() == 0.0, "regarder vers le bas sans avancer ne pique pas")
	_verifier(_barre.visible and _barre.value == 0.0, "en vol : la jauge se voit, vide")
	var fond := _barre.get_theme_stylebox("background")
	var simple := fond as StyleBoxFlat  # style « Sobre » ; les autres ont un cadre plein
	_verifier(_barre.size.y >= 9.0 and (TestThemes.couleur_de(fond).a > 0.8 if simple == null else simple.border_width_top > 0
		and simple.border_width_bottom > 0 and simple.border_color.a > 0.8 and simple.border_color.get_luminance() > 0.5),
		"même vide, son contour clair la dessine (%.0f px de haut)" % _barre.size.y)
	var mana: Control = _barre.get_node("../BarreMana")
	_verifier(_barre.get_global_rect().position.y >= mana.get_global_rect().end.y
		and _barre.get_global_rect().end.y <= SuiviQuetes.PLACE.y, "elle tient entre la mana et le suivi des quêtes (%s)" % _barre.get_global_rect())
	var vents := _vol.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D)
	var souffle: float = vents[0].volume_db if vents.size() == 1 else INF
	await _en_vol(CIEL, -20.0)
	await _images(60)
	_verifier(is_equal_approx(_joueur.velocity.y, -4.0), "avancer avec la vue de départ (20° vers le bas) ne pique pas")

	await _en_vol(LONG_CIEL, PLEIN_PIQUE, -PI / 2.0)
	var haut := _joueur.global_position.y
	var images := 0
	while _vol.jauge() < 1.0 and images < 300:
		await physics_frame
		images += 1
	_verifier(images < 300, "jauge pleine en %.1f s et %.0f m de descente" % [images / 60.0, haut - _joueur.global_position.y])
	await _images(30)
	var allure := Vector2(_joueur.velocity.x, _joueur.velocity.z).length()
	_verifier(is_equal_approx(_joueur.velocity.y, -25.0) and absf(allure - 35.0) < 0.1,
		"plein piqué : %.0f m/s vers le bas, %.0f m/s en avant" % [-_joueur.velocity.y, allure])
	vents = _vol.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and not n.is_queued_for_deletion())
	_verifier(vents.size() == 1 and vents[0].volume_db > souffle + 5.0, "le vent souffle plus fort")
	_verifier(camera.fov > vue + 8.0 and _joueur.knight.rotation.x > deg_to_rad(95.0), "la vue s'élargit, la tête passe devant")
	_verifier(_barre.value > 0.99, "la barre est pleine")

	# À plat : la vitesse se garde un moment.
	_regarder(-20.0)
	var avant := _joueur.global_position
	images = 0
	while _vol.jauge() > 0.0 and images < 1200:
		await physics_frame
		images += 1
	var parcouru := ((_joueur.global_position - avant) * Vector3(1, 0, 1)).length()
	_verifier(images > 180 and images < 900, "à plat, elle se vide en %.1f s (%.0f m, contre %.0f sans piqué)" % [
		images / 60.0, parcouru, images / 3.0])
	await _images(60)
	_verifier(_vol.actif() and is_equal_approx(_joueur.velocity.y, -4.0) and is_equal_approx(camera.fov, vue),
		"vide : il plane comme avant, la vue aussi (%.2f m/s, %.2f° contre %.2f)" % [_joueur.velocity.y, camera.fov, vue])
	_regarder(PLEINE_REMONTEE)
	await _images(60)
	_verifier(_vol.actif() and is_equal_approx(_joueur.velocity.y, -4.0),
		"vide : regarder vers le haut ne fait plus monter (%.2f m/s)" % _joueur.velocity.y)

	# Piqué puis remontée, tout de suite.
	await _en_vol(CIEL, PLEIN_PIQUE)
	haut = _joueur.global_position.y
	while _vol.jauge() < 1.0:
		await physics_frame
	_regarder(PLEINE_REMONTEE)
	var bas := _joueur.global_position.y
	var remonte := 0.0
	var secousse := 0.0
	var verticale := _joueur.velocity.y
	for i in 300:
		await physics_frame
		if remonte == 0.0:
			bas = minf(bas, _joueur.global_position.y)
		remonte = maxf(remonte, _joueur.global_position.y - bas)
		secousse = maxf(secousse, absf(_joueur.velocity.y - verticale))
		verticale = _joueur.velocity.y
	var part := remonte / (haut - bas)
	_verifier(part > 0.2 and part <= 0.7, "piqué de %.1f m, remontée de %.1f m : %.0f %% de regagné" % [
		haut - bas, remonte, part * 100.0])
	_verifier(secousse < 0.7, "sans décrocher : la vitesse verticale change de %.2f m/s au plus par image" % secousse)
	_vol.arreter()
	_verifier(absf(_vol._bilan["pique"] - (haut - bas)) < 2.0 and absf(_vol._bilan["remonte"] - remonte) < 0.1,
		"le journal garde ce vol : piqué %.0f m, remonté %.0f m" % [_vol._bilan["pique"], _vol._bilan["remonte"]])
	await _images(10)
	_verifier(not _barre.visible, "vol fini : la jauge disparaît")


## Quoi qu'il fasse, hauteur + réserve ne fait que baisser, et chaque sommet est
## plus bas que le précédent.
func _tester_pas_de_vol_infini() -> void:
	print("\n-- Pas de vol infini --")
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 157
	var etat := {"monte": false, "attente": 0, "regard": 0.0}
	var facons := {
		"sans piquer": func() -> float: return -20.0,
		"grands piqués, grandes remontées": func() -> float:
			if _vol.jauge() >= 0.98: etat["monte"] = true
			elif _vol.hauteur_en_reserve() < 0.4: etat["monte"] = false
			return PLEINE_REMONTEE if etat["monte"] else PLEIN_PIQUE,
		"petits piqués, petites remontées": func() -> float:
			if _vol.jauge() >= 0.35: etat["monte"] = true
			elif _vol.hauteur_en_reserve() < 0.4: etat["monte"] = false
			return PLEINE_REMONTEE if etat["monte"] else PLEIN_PIQUE,
		"petits piqués, puis à peine relevé": func() -> float:
			if _vol.jauge() >= 0.35: etat["monte"] = true
			elif _vol.jauge() <= 0.0: etat["monte"] = false
			return 8.7 if etat["monte"] else PLEIN_PIQUE,
		"au hasard": func() -> float:
			etat["attente"] -= 1
			if etat["attente"] <= 0:
				etat["attente"] = hasard.randi_range(5, 90)
				etat["regard"] = hasard.randf_range(-60.0, 20.0)
			return etat["regard"],
	}
	var reference := 0.0
	for nom: String in facons:
		etat["monte"] = false
		await _en_vol(CIEL, -20.0)
		var energie: float = _joueur.global_position.y + _vol.hauteur_en_reserve()
		var gagne := 0.0
		var sommets: Array[float] = [_joueur.global_position.y]
		var avant := _joueur.global_position
		var montait := false
		var parcouru := 0.0
		var images := 0
		while _vol.actif() and images < 7200:
			_regarder(facons[nom].call())
			_joueur.cap += deg_to_rad(20.0) / 60.0  # en rond, loin des bords de la carte
			await physics_frame
			if not _vol.actif():
				break
			images += 1
			var ici := _joueur.global_position
			var lue: float = ici.y + _vol.hauteur_en_reserve()
			gagne = maxf(gagne, lue - energie)
			energie = lue
			parcouru += ((ici - avant) * Vector3(1, 0, 1)).length()
			if montait and ici.y < avant.y:
				sommets.append(avant.y)
			montait = ici.y > avant.y
			avant = ici
		var baisse := true
		for i in range(1, sommets.size()):
			baisse = baisse and sommets[i] < sommets[i - 1]
		if reference == 0.0:
			reference = parcouru
		_verifier(not _vol.actif() and gagne < 0.01 and baisse and parcouru < reference * 1.6,
			"%s : posé en %.1f s et %.0f m (%.0f %% du vol simple), %d remontée(s), toujours plus bas" % [
			nom, images / 60.0, parcouru, 100.0 * parcouru / reference, sommets.size() - 1])


## De chaque départ, avec la vraie souris : il descend plus vite, puis remonte.
## Une fois sur deux « avancer » au clavier avec le clic droit, sinon les deux
## boutons de la souris.
func _tester_departs() -> void:
	print("\n-- Depuis chaque départ, à la souris --")
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	var evenement := current_scene.get_node("Essais/EvenementManche")
	evenement.process_mode = Node.PROCESS_MODE_INHERIT
	evenement.set_process(false)
	evenement._presenter("iles", true)
	evenement._preparer_le_tremplin(false)  # ordinaire, hors du combat du boss
	var sommet: Node3D = iles.get_children().filter(func(n: Node) -> bool: return "vol_de_combat" in n)[0]
	var canon: Node3D = current_scene.get_node("Essais/Canon")
	var tremplins := {"le tremplin de la grande tour": current_scene.get_node("Chateau/Donjon/DonjonOuvert/Haut/Tremplin"),
		"le tremplin du sommet des îles": sommet, "le tremplin du départ": current_scene.get_node("Essais/Tremplin")}
	var clavier := false
	for nom: String in ["le canon"] + tremplins.keys():
		_vol.arreter()
		_regarder(-20.0)
		_joueur.cap = -PI / 2.0  # vers l'ouest, la plaine
		if nom == "le tremplin du sommet des îles":  # vers la vue, pas vers son île
			_joueur.cap = atan2(-sommet.global_basis.z.x, -sommet.global_basis.z.z)
		# Plus bas que les autres (36 m) : le sol arrive avec la jauge pleine. Il redresse
		# plus tôt, et part là où aucune colline ne monte.
		var assez := 0.9
		if nom == "le tremplin du départ":
			assez = 0.5
			_joueur.cap = _cap_degage(tremplins[nom].global_position + Vector3.UP * 8.0)
		_joueur.camera_rig.rotation.y = _joueur.cap + PI
		if nom == "le canon":
			canon._joueur = _joueur
			_poser(canon._place_libre())
			await _images(10)
			canon.entrer()
			canon.lacet = -PI / 2.0
			canon.angle = 60.0
			canon._orienter()
			canon.permis = true
			canon.tirer()
		else:
			_poser(tremplins[nom].global_position + Vector3.UP * 0.3)
		for i in 60:
			await physics_frame
			if _vol.actif():
				break
		while _vol.etat == _vol.Etat.MONTEE:
			await physics_frame
		await _souris(MOUSE_BUTTON_RIGHT, true)
		if clavier:
			Input.action_press("avancer")
		else:
			await _souris(MOUSE_BUTTON_LEFT, true)
		var haut := _joueur.global_position.y
		await _glisser(230.0)
		var plus_vite := 0.0
		for i in 90:
			await physics_frame
			plus_vite = maxf(plus_vite, -_joueur.velocity.y)
			if _vol.jauge() > assez:
				break
		var pleine: float = _vol.jauge()
		var descendu := haut - _joueur.global_position.y
		await _glisser(-520.0)
		var bas := _joueur.global_position.y
		var remonte := 0.0
		for i in 150:
			await physics_frame
			if not _vol.actif():  # posé : courir en montée n'est pas voler
				break
			bas = minf(bas, _joueur.global_position.y)
			remonte = maxf(remonte, _joueur.global_position.y - bas)
		_verifier(plus_vite > 15.0 and pleine > assez and remonte > 4.0 and _vol.jauge() < 0.3,
			"%s, %s : piqué de %.0f m à %.0f m/s, jauge à %.0f %%, puis remontée de %.1f m, jauge à %.0f %%" % [
			nom, "clic droit et Z" if clavier else "les deux boutons", descendu, plus_vite, pleine * 100.0, remonte, _vol.jauge() * 100.0])
		await _souris(MOUSE_BUTTON_LEFT, false)
		await _souris(MOUSE_BUTTON_RIGHT, false)
		Input.action_release("avancer")
		clavier = not clavier
		var avant := _lignes("vol").size()
		_vol.arreter()
		var ecrites := _lignes("vol").slice(avant).filter(func(l: String) -> bool: return "vol plané de" in l)
		_verifier(ecrites.size() == 1 and not ecrites[-1].contains("piqué 0 m")
			and not ecrites[-1].contains("remonté 0 m"), "le fichier de partie l'a noté : « %s »" % (ecrites[-1] if ecrites.size() > 0 else ""))

	# Un simple saut dans le vide n'ouvre pas la voile, comme avant : ni vol, ni piqué.
	_poser(iles.to_global(iles.centre(0)) + Vector3.UP * 0.3)
	await _images(20)
	var bord := _joueur.global_position
	_joueur.cap = -PI / 2.0
	Input.action_press("avancer")
	var vole := false
	for i in 400:
		await physics_frame
		vole = vole or _vol.actif()
	Input.action_release("avancer")
	_verifier(not vole and _joueur.global_position.y < bord.y - 5.0, "sauter d'une île sans tremplin : il tombe, sans voile (inchangé)")
	_regarder(-20.0)


func _souris(bouton: MouseButton, appuye: bool) -> void:
	var clic := InputEventMouseButton.new()
	clic.button_index = bouton
	clic.pressed = appuye
	clic.position = root.get_final_transform() * Vector2(640, 300)
	Input.parse_input_event(clic)
	await process_frame


# [param bas] : pixels vers le bas de l'écran, donc le regard aussi.
func _glisser(bas: float) -> void:
	for i in 10:
		var mouvement := InputEventMouseMotion.new()
		mouvement.position = root.get_final_transform() * Vector2(640, 300)
		mouvement.relative = root.get_final_transform().basis_xform(Vector2(0.0, bas / 10.0))
		Input.parse_input_event(mouvement)
		await process_frame


## À pleine vitesse, sur tout ce qui porte : il se pose dessus, vivant et entier.
func _tester_posers() -> void:
	print("\n-- Se poser en plein piqué --")
	var personnage: Object = root.get_node("Joueur").personnage
	personnage.restaurer_tout()
	personnage.invulnerable = false
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	var buts := {"la plaine": Vector3(-60, 0, 100), "le toit du donjon": _monde(3.0, 0.0, -3.0), "la tour de guet": Vector3(71.5, 0, 13.5),
		"le lac": _lac()}
	for i in range(1, iles.trajets.size()):
		buts["le pont %d des îles" % i] = iles.to_global((iles.trajets[i][1] as Vector3).lerp(iles.trajets[i][2], 0.5))
	for i in iles.positions.size():
		buts["l'île %d" % (i + 1)] = iles.to_global(iles.centre(i)) + Vector3(2.5, 0, 2.5)
	var eau: float = _vol._niveau_de_l_eau()
	for nom: String in buts:  # le toit : loin de son tremplin, qui relancerait le héros
		var lu := await _piquer_sur(buts[nom])
		var fin: Vector3 = lu["fin"]
		var juste: bool = absf(fin.y - lu["surface"]) < 1.2 and _joueur.is_on_floor()
		if nom == "le lac":
			juste = lu["arret"].y < eau + 0.01 and lu["arret"].y > eau - 0.6 and fin.y > lu["surface"] - 0.3
		_verifier(lu["vitesse"] > 42.0 and juste and not lu["traverse"] and personnage.obtenir_pv() == personnage.obtenir_pv_max(),
			"%s : touché à %.0f m/s, posé à %.1f m (surface %.1f), rien traversé, aucun dégât" % [nom, lu["vitesse"], fin.y, lu["surface"]])
	personnage.invulnerable = true


# Le point le plus profond du lac.
func _lac() -> Vector3:
	var eau: MeshInstance3D = current_scene.get_node("Terrain/Eau")
	var trouve := Vector3.ZERO
	var fond := INF
	for sommet in eau.mesh.get_faces():
		var touche := _rayon(sommet + Vector3.UP * 0.1, sommet + Vector3.DOWN * 30.0)
		if not touche.is_empty() and touche["position"].y < fond:
			fond = touche["position"].y
			trouve = sommet
	return trouve


func _rayon(de: Vector3, a: Vector3) -> Dictionary:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(de, a, 1, [_joueur.get_rid()]))


# La première direction où rien ne dépasse cette hauteur, sur 120 m.
func _cap_degage(de: Vector3) -> float:
	for pas in 16:
		var cap := TAU * pas / 16.0
		if _rayon(de, de + Vector3(sin(cap), 0.0, cos(cap)) * 120.0).is_empty():
			return cap
	return 0.0


# En plein piqué depuis la première direction dégagée, droit sur [param but].
func _piquer_sur(but: Vector3) -> Dictionary:
	var dessous := _rayon(Vector3(but.x, but.y + 60.0, but.z), Vector3(but.x, -60.0, but.z))
	var surface: Vector3 = dessous["position"]
	var cible := Vector3(but.x, maxf(but.y, surface.y), but.z)  # l'eau est au-dessus du fond
	var depart := Vector3.INF
	var cap := 0.0
	for pas in 16:
		cap = TAU * pas / 16.0
		depart = cible + Vector3(-sin(cap) * 35.0, 25.0, -cos(cap) * 35.0) * 1.1
		if _rayon(depart, cible + (depart - cible).normalized() * 1.5).is_empty():
			break
	await _en_vol(depart, PLEIN_PIQUE, cap)
	_vol._allure = 35.0
	_vol._vitesse = 35.0
	_joueur.velocity = Vector3(sin(cap) * 35.0, -25.0, cos(cap) * 35.0)
	var lu := {"surface": surface.y, "vitesse": 0.0, "traverse": false}
	var avant := _joueur.global_position + Vector3.UP * 0.85
	for i in 300:
		var allure := _joueur.velocity.length()
		await physics_frame
		var ici := _joueur.global_position + Vector3.UP * 0.85
		lu["traverse"] = lu["traverse"] or not _rayon(avant, ici).is_empty()
		avant = ici
		if not _vol.actif():
			lu["vitesse"] = allure
			break
	if lu["vitesse"] < 42.0:
		print("  parti de ", depart, ", arrêté en ", _joueur.global_position, " contre ", range(_joueur.get_slide_collision_count()).map(
			func(k: int) -> Object: return _joueur.get_slide_collision(k).get_collider()))
	lu["arret"] = _joueur.global_position
	Input.action_release("avancer")
	for i in 120:
		await physics_frame
		var ici := _joueur.global_position + Vector3.UP * 0.85
		lu["traverse"] = lu["traverse"] or not _rayon(avant, ici).is_empty()
		avant = ici
	lu["fin"] = _joueur.global_position
	return lu


func _tester_vol_de_combat() -> void:
	print("\n-- Vol de combat, sans « vol_combat_vif » : inchangé --")
	_poser(Vector3(-60, 1, 100))
	await _images(30)
	_vol.decoller({}, true)
	_regarder(PLEIN_PIQUE)
	Input.action_press("avancer")
	while _vol.etat == _vol.Etat.MONTEE:
		await physics_frame
	await _images(60)
	_verifier(_vol.etat == _vol.Etat.COMBAT and absf(_joueur.velocity.y) < 0.01 and not _barre.visible,
		"regarder vers le bas en avançant ne fait pas descendre, pas de jauge")
	while _vol.etat == _vol.Etat.COMBAT:
		await physics_frame
	var plus_vite := 0.0
	while _vol.actif():
		await physics_frame
		plus_vite = maxf(plus_vite, -_joueur.velocity.y)
	Input.action_release("avancer")
	_verifier(plus_vite <= 7.01, "la descente reste à %.0f m/s" % plus_vite)
