extends "res://scripts/test_tireurs_de_vague.gd"
## =============================================================================
## test_esquive_des_tirs.gd — Éviter les tirs au milieu de quinze squelettes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_esquive_des_tirs.gd
## Le héros réagit un quart de seconde après la ligne jaune. En marchant, les corps le
## gênent : l'objectif du jeu est d'être touché par moins de la moitié des tirs. Avec le
## saut de sa classe, par presque aucun.

const TIRS_EN_MARCHANT := 200
const OBJECTIF_EN_MARCHANT := 50.0  # % de touches, au plus : ce que le jeu doit offrir
# La foule ne bouge jamais deux fois pareil : 46 % en moyenne sur 845 tirs, mais de 41 à 53 %
# par passage de 200. Rouge à 50, il le serait par malchance. À 60, c'est un vrai recul.
const ROUGE_EN_MARCHANT := 60.0
const SAUTS := 40  # par classe, dix de chaque côté de la ligne
const PART_EVITEE := 0.9
const COTES := ["dans le sens du tir", "d'un côté", "vers le tireur", "de l'autre"]
const VOL_IMAGES := 90  # le temps qu'un tir parti arrive

var _touche := ""


func _tester() -> void:
	await _en_marchant()
	for cas in [["guerrier", "charge"], ["elfe", "bond"], ["mage", "teleportation"]]:
		await _en_sautant(cas[0], cas[1])


# --- Outils -----------------------------------------------------------------------

func _sens(ligne: Node3D) -> Vector3:
	var direction: Vector3 = ligne.get_meta("tir").direction()
	return (direction * Vector3(1, 0, 1)).normalized()


## De combien le héros est à côté de la ligne, en mètres. INF : elle part de l'autre côté.
func _a_cote(ligne: Node3D) -> float:
	var depart: Vector3 = ligne.get_meta("tir").depart()
	var ecart := (_corps.global_position - depart) * Vector3(1, 0, 1)
	return _sens(ligne).cross(Vector3.UP).dot(ecart) if ecart.dot(_sens(ligne)) > 0.0 else INF


func _qui_le_visent() -> Array:
	return _lignes().filter(func(l: Node3D) -> bool: return absf(_a_cote(l)) < 0.6)


## Un tir s'arrête sur la peau du héros : à moins de 50 cm de son axe, entre pieds et tête.
func _sur_le_heros(point: Vector3) -> bool:
	var ecart := point - _corps.global_position
	return Vector2(ecart.x, ecart.z).length() < 0.5 and ecart.y > -0.3 and ecart.y < 2.2


## Appelle [param fait] pour chaque tir nouveau, une seule fois.
func _suivre_les_tirs(suivis: Dictionary, fait: Callable) -> void:
	for tir in get_nodes_in_group("projectiles_ennemis"):
		if not suivis.has(tir.get_instance_id()):
			suivis[tir.get_instance_id()] = true
			fait.call(tir)


func _appuyer(touche: String) -> void:
	if touche == _touche:
		return
	if _touche != "":
		Input.action_release(_touche)
	_touche = touche
	if touche != "":
		Input.action_press(touche)


# Le pas de côté qui sort de la première ligne vue, "" si aucune ne passe sur lui.
func _cote_libre() -> String:
	for ligne: Node3D in _lignes():
		if not ligne.has_meta("vue"):
			ligne.set_meta("vue", Engine.get_physics_frames())
		if Engine.get_physics_frames() - int(ligne.get_meta("vue")) < REACTION_S * 60.0:
			continue
		var a_cote := _a_cote(ligne)
		if absf(a_cote) < 0.6:
			var depart: Vector3 = ligne.get_meta("tir").depart()
			_regarder(depart)
			return "pas_droite" if a_cote < 0.0 else "pas_gauche"
	return ""


# --- Les tests ----------------------------------------------------------------------

func _en_marchant() -> void:
	print("\n-- En marchant, au milieu de quinze squelettes --")
	var immobile := await _compter(false, 60)
	var marche := await _compter(true, TIRS_EN_MARCHANT)
	var part := func(c: Dictionary) -> float: return 100.0 * c["touches"] / maxf(c["tirs"], 1.0)
	print("       mesure en marchant : %.0f %% de touches, objectif sous %.0f %%%s" % [part.call(marche), OBJECTIF_EN_MARCHANT,
		"" if part.call(marche) < OBJECTIF_EN_MARCHANT else ", PAS ATTEINT cette fois"])
	_verifier(immobile["tirs"] >= 60 and marche["tirs"] >= TIRS_EN_MARCHANT and part.call(marche) <= ROUGE_EN_MARCHANT,
		"immobile %d touches sur %d tirs (%d %%), en s'écartant des lignes %d sur %d (%d %%)" % [
		immobile["touches"], immobile["tirs"], roundi(part.call(immobile)), marche["touches"], marche["tirs"], roundi(part.call(marche))])


# De vraies touches, par vingt secondes, jusqu'à [param voulus] tirs.
func _compter(bouge: bool, voulus: int) -> Dictionary:
	var compte := {"tirs": 0, "touches": 0}
	for essai in 20:
		if compte["tirs"] >= voulus:
			break
		var foule := await _poser(QUINZE, 14.0)
		await _tenir(300)
		for tireur in _tireurs(foule):
			tireur.coup_donne.connect(func() -> void: compte["tirs"] += 1)
		var suivis := {}
		for i in 1200:
			_suivre_les_tirs(suivis, func(tir: Node) -> void:
				tir.arrive.connect(func(point: Vector3) -> void: compte["touches"] += int(_sur_le_heros(point))))
			if bouge:
				_appuyer(_cote_libre())
			else:
				_corps.global_position = _place
				_corps.velocity = Vector3.ZERO
			await _une_image()
		_appuyer("")
	return compte


# Entouré, il voit une ligne sur lui et saute, tour à tour des quatre côtés. On suit
# seulement les tirs annoncés à ce moment-là. Le saut est rechargé à chaque fois.
func _en_sautant(style: String, sort: String) -> void:
	print("\n-- %s, %s : sauter quand une ligne passe sur lui --" % [style, sort])
	await _habiller(style)
	var foule := []
	var sauts := 0
	var refuses := 0
	var annonces := [0, 0, 0, 0]
	var partis := [0]
	var touches := [0, 0, 0, 0]
	for essai in SAUTS * 4:
		if sauts >= SAUTS:
			break
		if foule.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant()).size() < 15 \
				or _corps.global_position.distance_to(PLAINE) > 25.0:
			foule = await _poser(QUINZE, 14.0)
			await _tenir(300)
		for ennemi in foule:
			ennemi.personnage.definir_pv(ennemi.pv_max)
		_heros.restaurer_tout()
		_combat._recharges.clear()
		_combat._occupe = 0.0
		if not await _etre_vise(foule):
			foule = []
			continue
		await _attendre(roundi(REACTION_S * 60.0))
		var lignes := _qui_le_visent()
		if lignes.is_empty():
			continue
		var cote := sauts % 4
		var attendus := {}  # tireur -> sa visée, jusqu'à ce que CE tir parte ou soit annulé
		for ligne: Node3D in lignes:
			var visee: Node = ligne.get_meta("tir")
			attendus[visee.get_parent().get_rid()] = visee
		_regarder(_corps.global_position + _sens(lignes[0]).rotated(Vector3.UP, cote * PI / 2.0) * 5.0)
		if not _combat.lancer(sort):
			refuses += 1
			continue
		sauts += 1
		annonces[cote] += lignes.size()
		var suivis := {}
		for tir in get_nodes_in_group("projectiles_ennemis"):
			suivis[tir.get_instance_id()] = true  # déjà en vol : annoncé avant
		var reste := VOL_IMAGES
		while reste > 0:
			_suivre_les_tirs(suivis, func(tir: Node) -> void:
				if attendus.has(tir.tireur):
					partis[0] += 1
					tir.arrive.connect(func(point: Vector3) -> void: touches[cote] += int(_sur_le_heros(point))))
			for tireur in attendus.keys():
				if not is_instance_valid(attendus[tireur]) or not attendus[tireur].leve():
					attendus.erase(tireur)
			if attendus.is_empty():
				reste -= 1
			await _une_image()
	var annonces_en_tout: int = annonces.reduce(func(somme: int, n: int) -> int: return somme + n, 0)
	var touches_en_tout: int = touches.reduce(func(somme: int, n: int) -> int: return somme + n, 0)
	for cote in 4:
		print("       %s : %d touches sur %d tirs annoncés" % [COTES[cote], touches[cote], annonces[cote]])
	_verifier(sauts == SAUTS and refuses == 0 and partis[0] <= annonces_en_tout and touches_en_tout <= annonces_en_tout * (1.0 - PART_EVITEE),
		"%d sauts, %d refusés, %d tirs annoncés, %d partis quand même, %d touches : %d %% évités" % [sauts, refuses, annonces_en_tout,
		partis[0], touches_en_tout, roundi(100.0 - 100.0 * touches_en_tout / maxf(annonces_en_tout, 1.0))])
	await _habiller("")


# Posé au sol, huit squelettes au moins à 3 m, et une ligne neuve sur lui.
func _etre_vise(foule: Array) -> bool:
	for i in 1200:
		var deja := _lignes().map(func(l: Node3D) -> int: return l.get_instance_id())
		await _une_image()
		var autour := foule.filter(func(e) -> bool: return is_instance_valid(e) and e.est_vivant() and _distance(e) <= 3.0).size()
		if autour >= 8 and _corps.is_on_floor() \
				and _qui_le_visent().any(func(l: Node3D) -> bool: return not l.get_instance_id() in deja):
			return true
	return false


func _attendre(images: int) -> void:
	for i in images:
		await _une_image()
