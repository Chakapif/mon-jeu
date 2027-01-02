extends "res://scripts/test_meteores_mur.gd"
## =============================================================================
## test_meteores_visee.gd — La pluie de météores se place avec la caméra seule (#2007)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meteores_visee.gd
## Aux pieds, à l'horizon, entre les deux, pendant le sort, dans la foule, sur une pente,
## devant un mur et dos à lui. Le héros ne bouge jamais. La base vient de test_meteores_mur.gd.

const LOIN := 20.0      # mètres, à l'horizon
const PAS_MAX := 1.05   # mètres, entre deux images, à 60 images par seconde
const AUX_PIEDS := -60.0  # la caméra au plus haut, tournée vers le bas
const HORIZON := 0.0

var _ultimes: Node
var _depart := Vector3.ZERO


func _lancer() -> void:
	await _ouvrir()
	_ultimes = _pouvoirs.ultimes
	await _style("robe_magicien", "baton")
	await _des_pieds_a_l_horizon()
	await _pendant_le_sort()
	await _sans_verrou()
	await _meme_allure()
	await _dans_la_foule()
	await _sur_une_pente()
	await _pres_d_un_mur()
	await _au_pied_puis_derriere()
	await _dessin_contre_le_mur()
	await _dessin_sur_le_relief()
	await _dos_au_mur()
	await _plus_pres()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# Ici, chaque contrôle incline la caméra lui-même.
func _viser_a(_metres_voulus: float) -> void:
	pass


# Le cercle seul, sans les dégâts ni la jauge. [param change] : ce qui diffère de sa fiche.
func _ouvrir_le_cercle(degres: float, change := {}) -> void:
	_incliner(degres)
	_ultimes.commencer(Catalogue.obtenir_capacite("pluie_meteores").merged({"duree": 60.0}, true).merged(change, true))
	_depart = _joueur.global_position
	await _temps(0.5)


func _centre() -> Vector3:
	return _ultimes.centre_du_cercle(_joueur.global_position)


func _metres() -> float:
	return _sans_hauteur(_centre()).distance_to(_sans_hauteur(_joueur.global_position))


func _sans_hauteur(point: Vector3) -> Vector3:
	return Vector3(point.x, 0.0, point.z)


func _immobile() -> bool:
	return _sans_hauteur(_joueur.global_position).distance_to(_sans_hauteur(_depart)) < 0.05


# Monte la caméra d'un demi-degré par image, des pieds à l'horizon. Renvoie les distances.
func _relever() -> Array:
	var vues: Array = [_metres()]
	for i in 120:
		_incliner(AUX_PIEDS + i * 0.5)
		await process_frame
		vues.append(_metres())
	for i in 40:
		await process_frame
		vues.append(_metres())
	return vues


# Le plus grand pas entre deux images, et le plus grand recul.
func _pas(vues: Array) -> Vector2:
	var pas := Vector2.ZERO
	for i in range(1, vues.size()):
		pas.x = maxf(pas.x, vues[i] - vues[i - 1])
		pas.y = maxf(pas.y, vues[i - 1] - vues[i])
	return pas


func _verifier_la_montee(ou: String) -> void:
	await _ouvrir_le_cercle(AUX_PIEDS)
	_verifier(_metres() <= 0.3, "%s, regard vers les pieds : le cercle est sur lui (%.2f m)" % [ou, _metres()])
	var vues := await _relever()
	var pas := _pas(vues)
	_verifier(pas.x <= PAS_MAX and pas.y <= 0.01, "%s, la caméra monte : il s'éloigne sans saut ni recul (%.2f m au plus entre deux images, recul %.2f)" % [ou, pas.x, pas.y])
	_verifier(absf(vues[-1] - LOIN) < 0.05 and vues.max() <= LOIN + 0.01, "%s, à l'horizon : %.2f m, jamais plus (%.2f)" % [ou, vues[-1], vues.max()])
	_verifier(_immobile(), "%s, le héros n'a pas bougé" % ou)
	_ultimes.arreter()


func _des_pieds_a_l_horizon() -> void:
	print("\n-- Des pieds à l'horizon --")
	await _preparer()
	await _verifier_la_montee("en plaine")
	await _ouvrir_le_cercle(20.0)
	_verifier(absf(_metres() - LOIN) < 0.05, "la caméra encore plus haut : toujours %.2f m" % _metres())
	_ultimes.arreter()
	var paliers: Array = []
	for degres: float in [-50.0, -40.0, -30.0, -20.0, -10.0]:
		await _ouvrir_le_cercle(degres)
		paliers.append(snappedf(_metres(), 0.1))
		_ultimes.arreter()
	var ecarts: Array = range(1, paliers.size()).map(func(i: int) -> float: return paliers[i] - paliers[i - 1])
	_verifier(ecarts.min() > 1.5 and ecarts.max() < 6.0, "de 10 en 10 degrés, il avance régulièrement : %s m" % [paliers])


func _pendant_le_sort() -> void:
	print("\n-- Pendant le vrai sort, sans marcher --")
	await _preparer()
	_incliner(AUX_PIEDS)
	_pouvoirs.remplir_la_jauge()
	_depart = _joueur.global_position
	_verifier(_combat.lancer("pluie_meteores"), "elle part")
	await _temps(0.5)
	var vus: Array = []
	for degres: float in [AUX_PIEDS, HORIZON, AUX_PIEDS, HORIZON]:
		_incliner(degres)
		await _temps(0.8)
		vus.append(snappedf(_metres(), 0.1))
	_verifier(vus[0] < 0.3 and vus[1] > 19.5 and vus[2] < 0.3 and vus[3] > 19.5, "il va et vient avec la caméra %s" % [vus])
	# Un demi-tour d'un coup : il y va en glissant.
	var avant := _centre()
	var pas := 0.0
	_regarder(Vector3.FORWARD)
	for i in 60:
		await process_frame
		pas = maxf(pas, _centre().distance_to(avant))
		avant = _centre()
	_verifier(pas <= PAS_MAX and (avant - _joueur.global_position).normalized().dot(Vector3.FORWARD) > 0.99,
		"demi-tour d'un coup : il passe de l'autre côté en glissant (%.2f m au plus par image)" % pas)
	var dessin: Vector3 = _ultimes._ancre.global_position
	_verifier(_sans_hauteur(dessin).distance_to(_sans_hauteur(avant)) < 0.1, "le dessin est au même endroit que les météores")
	_verifier(_immobile(), "le héros n'a pas bougé")
	var lignes: Array = []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: lignes.append(ligne))
	_ultimes.arreter()
	_verifier(lignes.any(func(ligne: String) -> bool: return "pluie de météores : cercle de 0 à 20 m du héros" in ligne), "le journal dit où il l'a mis %s" % [lignes])


func _sans_verrou() -> void:
	print("\n-- Un ennemi choisi --")
	await _preparer()
	var choisi := await _poser(Vector3(8.0, 0.0, 2.0), 50000)
	_joueur.get_node("Ciblage").choisir(choisi)
	await _ouvrir_le_cercle(HORIZON)
	var vers := (_centre() - _joueur.global_position).normalized()
	_verifier(_joueur.get_node("Ciblage").cible_actuelle() == choisi and vers.dot(Vector3.BACK) > 0.99 and absf(_metres() - LOIN) < 0.05,
		"il reste là où regarde la caméra, pas sur l'ennemi choisi (%.1f m)" % _metres())
	_ultimes.arreter()


# Une demi-seconde en 15, 60 et 240 images : il arrive au même endroit.
func _meme_allure() -> void:
	print("\n-- À toutes les vitesses d'image --")
	if not _ultimes.has_method("glisser"):
		_verifier(false, "il ne glisse pas")
		return
	await _preparer()
	await _ouvrir_le_cercle(HORIZON)
	var arrivees: Array = [30.0, 60.0, 240.0].map(func(images: float) -> float:
		var ecart := Vector3.ZERO
		for i in roundi(images * 0.2):
			ecart = _ultimes.glisser(ecart, Vector3.BACK * 4.0, 1.0 / images)
		return ecart.length())
	_verifier(arrivees.max() - arrivees.min() < 0.15 and arrivees.min() > 3.0, "30, 60 ou 240 images par seconde : la même place %s" % [arrivees])
	_ultimes.arreter()


func _dans_la_foule() -> void:
	print("\n-- Pris dans la foule --")
	await _preparer()
	var foule: Array = []
	for i in 12:
		foule.append(await _poser(Vector3.BACK.rotated(Vector3.UP, i * TAU / 12.0) * 2.5, 900000))
	_incliner(AUX_PIEDS)
	_pouvoirs.remplir_la_jauge()
	_depart = _joueur.global_position
	var pv: int = _donnees.personnage.obtenir_pv()
	_verifier(_combat.lancer("pluie_meteores"), "elle part")
	await _temps(6.5)
	_verifier(foule.all(func(e: Node) -> bool: return _perdu(e) > 0), "les douze autour de lui sont touchés %s" % [foule.map(_perdu)])
	_verifier(_donnees.personnage.obtenir_pv() == pv and _immobile(), "sans le blesser, et sans qu'il bouge")


func _sur_une_pente() -> void:
	for pente: float in [30.0, -30.0]:
		print("\n-- Devant une pente qui %s --" % ("monte" if pente > 0.0 else "descend"))
		await _preparer()
		var bloc := _bloc(Vector3(40.0, 0.5, 60.0), false, Calques.DECOR, pente)
		if pente < 0.0:  # il est debout en haut
			bloc.position.y += 3.0
		current_scene.add_child(bloc)
		if pente < 0.0:
			_joueur.global_position.y += 7.0
		await _temps(1.0)
		await _verifier_la_montee("en pente")
		bloc.free()


func _pres_d_un_mur() -> void:
	for metres: float in [3.0, 6.0]:
		print("\n-- Un mur à %.0f m --" % metres)
		await _venir(MUR + Vector3.LEFT * metres, MUR)
		await _verifier_la_montee("devant le mur")


# Le vrai sort à 6 m d'un mur : le joueur choisit ceux de devant, puis ceux de derrière.
func _au_pied_puis_derriere() -> void:
	for cas in [["devant le mur", -45.0], ["derrière le mur", HORIZON]]:
		print("\n-- Il vise %s --" % cas[0])
		await _venir(MUR + Vector3.LEFT * 6.0, MUR)
		var vises: Array = []
		for ecart: float in [-2.0, 0.0, 2.0]:
			vises.append(await _squelette(MUR + Vector3(-2.0 if cas[1] < 0.0 else 12.0, 0.0, ecart)))
		_incliner(cas[1])
		_pouvoirs.remplir_la_jauge()
		_verifier(_combat.lancer("pluie_meteores"), "elle part")
		await _temps(6.5)
		_verifier(vises.all(func(e: Node) -> bool: return _perdu(e) > 0), "les trois %s sont touchés %s" % [cas[0], vises.map(_perdu)])


# À cheval sur la muraille, haute de 5 m : dessiné des deux côtés, au ras du sol.
func _dessin_contre_le_mur() -> void:
	print("\n-- Le dessin à cheval sur un mur --")
	await _venir(MUR + Vector3.LEFT * 6.0, MUR)
	await _ouvrir_le_cercle(-35.0)
	var points: Array[Vector3] = []
	for maillage: MeshInstance3D in _ultimes._zone:
		for sommet in maillage.mesh.get_faces():
			points.append(maillage.global_transform * sommet)
	_verifier(_hauteur(points) < 0.6, "il ne grimpe pas au mur (%.2f m de haut)" % _hauteur(points))
	var devant: float = -points.map(func(p: Vector3) -> float: return p.x - MUR.x).min()
	_verifier(devant > 3.0 and _au_dela(points, MUR, Vector3.LEFT) > 3.0, "il y en a des deux côtés (%.1f m devant, %.1f m derrière)" % [devant, _au_dela(points, MUR, Vector3.LEFT)])
	_ultimes.arreter()


# Sur les pentes de la carte, il épouse le terrain comme avant.
func _dessin_sur_le_relief() -> void:
	print("\n-- Le dessin sur le relief --")
	if not _ultimes.has_method("_au_pied"):
		_verifier(false, "il ne passe pas sous les murs")
		return
	var espace := _joueur.get_world_3d().direct_space_state
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 5
	var hauts := 0
	var fautes := []
	for essai in 20000:
		var ici := Vector3(hasard.randf_range(-145.0, 145.0), 40.0, hasard.randf_range(-145.0, 145.0))
		var la := ici + Vector3.FORWARD.rotated(Vector3.UP, hasard.randf() * TAU) * hasard.randf_range(0.0, 20.0)
		var pieds := espace.intersect_ray(PhysicsRayQueryParameters3D.create(ici, ici + Vector3.DOWN * 60.0, 1))
		var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(la, la + Vector3.DOWN * 60.0, 1))
		if pieds.is_empty() or sol.is_empty() or pieds.collider.name != "Sol" or sol.collider.name != "Sol":
			continue
		var monte: float = sol.position.y - pieds.position.y
		if monte < 3.0 or monte > 7.5:
			continue
		hauts += 1
		var trouve: Vector3 = _ultimes._au_pied(Vector3(la.x, pieds.position.y, la.z))
		if absf(trouve.y - sol.position.y) > 0.3:
			fautes.append([la.snapped(Vector3.ONE * 0.1), snappedf(trouve.y - sol.position.y, 0.1)])
	_verifier(hauts > 5 and fautes.is_empty(), "%d pentes de 3 à 7 m au-dessus de ses pieds : toujours posé dessus %s" % [hauts, fautes.slice(0, 8)])


# Dos au mur, la caméra se baisse et monte toute seule : le cercle ne suit que le joueur.
func _dos_au_mur() -> void:
	print("\n-- Dos à un mur --")
	await _venir(MUR + Vector3.LEFT * 0.8, MUR + Vector3.LEFT * 10.0)
	await _temps(1.0)
	await _verifier_la_montee("dos au mur")


func _plus_pres() -> void:
	print("\n-- Le réglage « distance » --")
	await _preparer()
	await _ouvrir_le_cercle(HORIZON, {"distance": 15.0})
	_verifier(absf(_metres() - 15.0) < 0.05, "« distance » à 15 : il s'arrête à %.2f m" % _metres())
	_ultimes.arreter()
