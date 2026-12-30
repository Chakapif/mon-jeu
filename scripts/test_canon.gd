extends "res://scripts/test_donjon_ouvert.gd"
## Le canon au sommet de la tour de guet (carte de jeu et carte d'essai) : entrer, viser,
## tirer, ressortir. La courbe montrée est celle qu'on suit, et rien n'est traversé.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_canon.gd
## Code de sortie 1 si un test échoue. Les outils sont ceux du test du donjon.

## Les quatre tours au bord de la carte : le canon doit aider à les rejoindre.
const TOURS := {"Nord": Vector2(0, -172), "Est": Vector2(172, 0), "Sud": Vector2(0, 172), "Ouest": Vector2(-172, 0)}
## Les angles qui y mènent par-dessus le château, mesurés sur la carte d'essai. Sans ces tours,
## _viser() choisit un tir rasant, que le bord d'un toit peut arrêter.
const PAR_DESSUS := {"Nord": 60.0, "Est": 48.0, "Sud": 65.0, "Ouest": 62.0}

var _canon: Node3D
var _vol: Node3D


func _lancer() -> void:
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu", "Tour_Guet")
	_vol = _joueur.get_node("VolPlane")
	_canon = current_scene.get_node_or_null("Canon")
	_verifier(_canon != null, "le canon est au sommet de la tour")
	if _canon == null:
		quit(1)
		return
	var ici := _canon.global_transform
	_calmer()
	await _tester_entrer_sortir()
	await _tester_tirs(PAR_DESSUS)
	await _mesurer_un_tir_rasant()
	await _tester_bord()

	print("\n-- Carte d'essai --")
	await _ouvrir("essai", "Tour_Guet")
	_vol = _joueur.get_node("VolPlane")
	_canon = current_scene.get_node_or_null("Essais/Canon")
	_verifier(_canon != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"],
		"le canon est au sommet de la tour, sur la carte d'essai")
	if _canon == null:
		quit(1)
		return
	_verifier(_canon.global_transform.is_equal_approx(ici), "à la même place que sur la carte de jeu (%s)" % ici.origin)
	_calmer()
	await _tester_entrer_sortir()
	await _tester_portee()
	await _tester_tirs()
	await _tester_iles()
	await _tester_bord()
	_finir()


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _touche(code: Key) -> void:
	for appui: bool in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = code
		evenement.keycode = code
		evenement.pressed = appui
		root.push_input(evenement)
	await _images(3)


func _clic() -> void:
	for appui: bool in [true, false]:
		var evenement := InputEventMouseButton.new()
		evenement.button_index = MOUSE_BUTTON_LEFT
		evenement.pressed = appui
		root.push_input(evenement)
	await _images(2)


# Debout à côté du canon, puis F.
func _entrer() -> void:
	if _vol.actif():
		_vol.arreter()
	_canon._joueur = _joueur
	_joueur.global_position = _canon._place_libre()
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await _images(5)
	await _touche(KEY_F)


# Vise un point de la carte : le cap, puis l'angle qui passe au-dessus et se pose
# le plus près. Rend [distance du passage, distance de l'arrivée].
func _viser(but: Vector2) -> Array[float]:
	var ici := _canon.global_position
	_canon.lacet = atan2(but.x - ici.x, but.y - ici.z)
	var mieux: Array[float] = [INF, INF]
	var angle := 0.0
	var a: float = _canon.reglages["angle_min"]
	while a <= float(_canon.reglages["angle_max"]):
		_canon.angle = a
		_canon._orienter()
		_canon._prevoir()
		var passage := INF
		var ecart := 0.0
		for p: Vector3 in _canon.courbe:
			ecart = Vector2(p.x, p.z).distance_to(but)
			passage = minf(passage, ecart)
		if passage * 10.0 + ecart < mieux[0] * 10.0 + mieux[1]:
			mieux = [passage, ecart]
			angle = a
		a += 2.5
	_canon.angle = angle
	_canon._orienter()
	await _images(2)
	return mieux


# Suit le vol jusqu'au sol ; rend l'arrivée, le plus haut, la durée, et vrai si
# une image a traversé quelque chose.
func _voler() -> Dictionary:
	var lu := {"haut": -INF, "images": 0, "traverse": false, "voile": false, "ecart": 0.0}
	var espace := _joueur.get_world_3d().direct_space_state
	var avant := _joueur.global_position + Vector3.UP * 0.85
	for i in 3600:
		await physics_frame
		var ici := _joueur.global_position + Vector3.UP * 0.85
		if not espace.intersect_ray(PhysicsRayQueryParameters3D.create(avant, ici, 1, [_joueur.get_rid()])).is_empty():
			lu["traverse"] = true
		avant = ici
		lu["haut"] = maxf(lu["haut"], ici.y)
		lu["voile"] = lu["voile"] or _vol.etat == _vol.Etat.PLANE
		lu["images"] = i
		if not _vol.actif() and _joueur.is_on_floor():
			break
	lu["fin"] = _joueur.global_position
	return lu


func _tester_entrer_sortir() -> void:
	print("\n-- Entrer, ressortir --")
	_poser(_canon.global_position + Vector3(0, -18.4, 14))
	await _images(5)
	await _touche(KEY_F)
	_verifier(not _canon.occupe, "de loin, F ne fait rien")
	await _entrer()
	_verifier(_canon.occupe and not _joueur.knight.visible, "F à côté : le héros est dans le canon")
	var visee: Node3D = _canon._apercu if _canon._apercu != null else _canon.get_node("Courbe")
	_verifier(visee.visible and _canon.courbe.size() > 10, "la courbe se voit (%d points)" % _canon.courbe.size())
	if _canon._apercu != null:  # visible ne suffit pas : décalée, elle se dessinerait ailleurs
		_verifier(visee.global_transform.is_equal_approx(Transform3D.IDENTITY)
			and visee.arrivee().is_equal_approx(_canon.courbe[-1]), "la visée est dessinée sur la courbe")
	var lacet: float = _canon.lacet
	var angle: float = _canon.angle
	var geste := InputEventMouseMotion.new()
	geste.relative = Vector2(120, -60)
	root.push_input(geste)
	await _images(3)
	_verifier(not is_equal_approx(lacet, _canon.lacet) and _canon.angle > angle, "la souris tourne et lève le canon")
	var pv: int = root.get_node("Joueur").personnage.obtenir_pv()
	for sortie: Key in [KEY_F, KEY_ESCAPE]:
		if not _canon.occupe:
			await _entrer()
		await _touche(sortie)
		await _images(20)
		_verifier(not _canon.occupe and _joueur.knight.visible and _joueur.is_physics_processing()
			and not _vol.actif() and _joueur.is_on_floor() and absf(_joueur.global_position.y - _canon.global_position.y) < 0.2,
			"%s : il ressort debout au sommet, sans tirer" % OS.get_keycode_string(sortie))
	_verifier(not current_scene.get_node("MenuPause").est_ouvert() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		and root.get_node("Joueur").personnage.obtenir_pv() == pv, "Échap n'a pas ouvert le menu, la souris est rendue")


func _tester_portee() -> void:
	print("\n-- Portée --")
	await _entrer()
	for nom: String in TOURS:
		var but: Vector2 = TOURS[nom]
		var ici := Vector2(_canon.global_position.x, _canon.global_position.z)
		var lu := await _viser(but)
		_verifier(lu[0] < 10.0, "tour %s, à %.0f m : le tir passe à %.0f m d'elle et se pose à %.0f m (angle %.0f°, %.1f s sans rien toucher)" % [
			nom, ici.distance_to(but), lu[0], lu[1], _canon.angle, (_canon.courbe.size() - 1) / 10.0])
	var portees := []
	for a: float in [5.0, 20.0, 35.0, 50.0, 65.0]:
		_canon.lacet = atan2(-170.0, -10.0)  # vers l'ouest, la plus longue ligne droite
		_canon.angle = a
		_canon._orienter()
		_canon._prevoir()
		var fin: Vector3 = _canon.courbe[-1]
		portees.append("%.0f° : %.0f m" % [a, Vector2(fin.x, fin.z).distance_to(Vector2(_canon.global_position.x, _canon.global_position.z))])
	print("  vers l'ouest, selon l'angle : ", ", ".join(portees))
	_canon.sortir()


## Un tir au ras des toits : la courbe est un trait, le héros est plus large. Seulement mesuré.
func _mesurer_un_tir_rasant() -> void:
	await _entrer()
	await _viser(TOURS["Est"])
	var angle: float = _canon.angle
	var prevue: Vector3 = _canon.courbe[-1]
	_canon.permis = true
	await _clic()
	var lu := await _voler()
	print("MESURE tir rasant vers l'est, angle %.0f° : anneau en %s, posé en %s" % [angle, prevue.snappedf(0.1), lu["fin"].snappedf(0.1)])


func _tester_tirs(angles := {}) -> void:
	print("\n-- Tirer --")
	root.get_node("Joueur").personnage.invulnerable = false
	for nom: String in ["Sud", "Nord", "Est", "Ouest"]:
		await _entrer()
		await _viser(TOURS[nom])
		if angles.has(nom):
			_canon.angle = angles[nom]
			_canon._orienter()
			await _images(3)
		var prevue: Vector3 = _canon.courbe[-1]
		var pv: int = root.get_node("Joueur").personnage.obtenir_pv()
		_canon.permis = true
		await _clic()
		_verifier(_vol.actif() and not _canon.occupe, "%s : le clic le fait partir" % nom)
		var lu := await _voler()
		var ecart: float = ((lu["fin"] - prevue) * Vector3(1, 0, 1)).length()
		_verifier(lu["voile"] and ecart < 12.0 and not lu["traverse"],
			"%s : en cloche jusqu'à %.0f m de haut, voile ouverte, posé en %.1f s à %.1f m de l'anneau, rien traversé" % [
			nom, lu["haut"], lu["images"] / 60.0, ecart])
		_verifier(root.get_node("Joueur").personnage.obtenir_pv() == pv, "%s : aucun dégât" % nom)
	# Contre un mur tout proche : le donjon.
	await _entrer()
	_canon.lacet = atan2(105.0 - _canon.global_position.x, -_canon.global_position.z)
	_canon.angle = float(_canon.reglages["angle_min"])
	_canon._orienter()
	await _images(3)
	await _clic()
	var lu := await _voler()
	_verifier(not lu["traverse"], "vers le donjon : ni mur ni toit traversés (posé en %s)" % lu["fin"].snappedf(0.1))


# L'escalier fermé par la foudre : on ne le contourne pas par les airs.
func _tester_iles() -> void:
	print("\n-- Îles fermées --")
	var iles: Node3D = current_scene.get_node("Essais/IlesVolantes")
	iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	var evenement := current_scene.get_node("Essais/EvenementManche")
	evenement._presenter("iles", true)
	await _images(5)
	var centre: Vector3 = iles.centre(iles.positions.size() - 1)
	var dessus := centre + Vector3.UP * 1.0
	_verifier(iles.porte(dessus) and not _vol.interdit(dessus), "escalier ouvert : les îles sont permises")
	evenement._fermer_le_chemin()
	await _images(3)
	_verifier(_vol.interdit(dessus), "foudre fermée : elles sont interdites")
	await _entrer()
	var vise := false
	for ile in iles.positions.size():
		var la: Vector3 = iles.centre(ile)
		_canon.lacet = atan2(la.x - _canon.global_position.x, la.z - _canon.global_position.z)
		_canon.angle = float(_canon.reglages["angle_min"])
		while not vise and _canon.angle < float(_canon.reglages["angle_max"]):
			_canon.angle += 1.0
			_canon._orienter()
			_canon._prevoir()
			vise = iles.porte(_canon.courbe[-1])
		if vise:
			break
	_verifier(vise, "un tir peut arriver sur une île (%s, angle %.0f°)" % [_canon.courbe[-1].snappedf(0.1), _canon.angle])
	await _images(2)
	await _clic()
	_verifier(_canon.occupe and not _vol.actif(), "foudre fermée : ce tir est refusé")
	_canon.sortir()
	# Les tirs permis qui passent au plus près des îles : sans toucher à rien, il vit.
	_ouvrir_le_journal()
	root.get_node("Joueur").personnage.invulnerable = true  # la foudre se compte, sans recharger la carte
	var tirs: Array[Vector2] = []
	var vers := Vector2.INF  # le tir qui se pose le plus au milieu d'une île
	var ecart := INF
	await _entrer()
	for ile in iles.positions.size():
		var la: Vector3 = iles.centre(ile)
		_canon.lacet = atan2(la.x - _canon.global_position.x, la.z - _canon.global_position.z)
		var permis_avant := true
		for angle in range(int(_canon.reglages["angle_min"]), int(_canon.reglages["angle_max"]) + 1):
			_canon.angle = angle
			_canon._orienter()
			_canon._prevoir()
			if angle > int(_canon.reglages["angle_min"]) and _canon.permis != permis_avant:
				tirs.append(Vector2(_canon.lacet, angle if _canon.permis else angle - 1))
			permis_avant = _canon.permis
			var fin: Vector3 = _canon.courbe[-1]
			if absf(fin.y - la.y) < 0.5 and Vector2(fin.x - la.x, fin.z - la.z).length() < ecart:
				ecart = Vector2(fin.x - la.x, fin.z - la.z).length()
				vers = Vector2(_canon.lacet, angle)
	_canon.sortir()
	var foudroyes := []
	for tir in tirs:
		await _entrer()
		_canon.lacet = tir.x
		_canon.angle = tir.y
		_canon._orienter()
		await _images(3)
		if not _canon.permis:
			_canon.sortir()
			continue
		await _clic()
		var deja := _foudres()
		await _voler()
		if _foudres() > deja:
			foudroyes.append(tir)
	_verifier(tirs.size() >= 2 and foudroyes.is_empty(), "%d tirs permis, au ras de ceux qui sont refusés : la foudre ne tombe sur aucun (cap et angle : %s)" % [tirs.size(), foudroyes])
	_verifier(ecart < 6.0, "un tir se poserait à %.1f m du milieu d'une île (cap et angle : %s)" % [ecart, vers])
	# Tiré vers une île malgré le refus : la même foudre que depuis un tremplin.
	await _entrer()
	_canon.lacet = vers.x
	_canon.angle = vers.y
	_canon._orienter()
	await _images(3)
	var avant := _foudres()
	_canon.permis = true
	_canon.tirer()
	await _voler()
	await _images(5)
	_verifier(_foudres() == avant + 1 and iles.pose_dessus(_joueur.global_position), "s'il s'y pose depuis le canon, la foudre tombe (posé en %s)" % _joueur.global_position.snappedf(0.1))


func _foudres() -> int:
	return _lignes("vol").filter(func(ligne: String) -> bool: return ligne.contains("foudroyé")).size()


func _tester_bord() -> void:
	print("\n-- Bord de la carte --")
	for cap: float in [0.0, 90.0, 180.0, 270.0, 60.0, 120.0]:
		await _entrer()
		_canon.lacet = deg_to_rad(cap)
		_canon.angle = float(_canon.reglages["angle_max"]) if fmod(cap, 90.0) == 0.0 else 35.0
		_canon._orienter()
		await _images(3)
		_canon.permis = true
		await _clic()
		var lu := await _voler()
		var fin: Vector3 = lu["fin"]
		_verifier(absf(fin.x) < 245.0 and absf(fin.z) < 245.0 and lu["haut"] < 100.0 and not lu["traverse"],
			"cap %.0f° : il reste dans la carte (posé en %s, %.0f m au plus haut)" % [cap, fin.snappedf(0.1), lu["haut"]])
		# Posé sur le relief du bord, il doit pouvoir en repartir à pied.
		var gagne := 0.0
		Input.action_press("avancer")
		for i in 300:
			var vers := (_canon.global_position - _joueur.global_position) * Vector3(1, 0, 1)
			_joueur.cap = atan2(vers.x, vers.z)
			await physics_frame
			gagne = ((_joueur.global_position - fin) * Vector3(1, 0, 1)).length()
		Input.action_release("avancer")
		_verifier(gagne > 15.0, "cap %.0f° : il en repart à pied (%.0f m en 5 s, jusqu'en %s)" % [
			cap, gagne, _joueur.global_position.snappedf(0.1)])
