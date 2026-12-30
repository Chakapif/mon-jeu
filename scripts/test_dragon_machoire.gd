extends "res://scripts/test_dragon_ile.gd"
## =============================================================================
## test_dragon_machoire.gd — Le dragon posé se tourne et mord, et on peut toujours s'en sortir
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_machoire.gd
## La règle vaut pour chaque attaque de dragon_ile.json, celles à venir comprises : de
## chaque point de la zone, le héros a REACTION_S pour comprendre, puis le temps de courir
## dehors sans quitter l'île. Un coup annoncé trop court fait échouer ce test.

const REACTION_S := 0.5
const BORD := 0.5        # m : on ne demande pas de courir au ras du vide
const PAS := 0.1         # m, sur le chemin de sortie
const STYLES := ["guerrier rare", "elfe rare", "mage rare"]

var _attaque: Node       # dragon_ile_attaques.gd
var _genre := "machoire" # l'attaque que ce fichier regarde
var _coups := []         # [attaque, points de vie perdus]


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	root.get_node("Sauvegarde").chemin = CHEMIN
	root.get_node("Sauvegarde").demarrer()
	await _ouvrir()
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.personnage.definir_niveau(NIVEAU)
	await _images(120)
	if await _le_dragon_est_pose():
		await _il_se_tourne()
		await _il_mord()
		await _la_zone_dessinee_est_celle_qui_touche()
		await _il_reste_toujours_une_sortie()
		await _on_sort_a_temps()
		await _le_coup_ne_tue_pas()
		await _par_dessus()
		await _il_quitte_l_ile()
		await _tue_pendant_l_annonce()
		await _tue_la_tete_au_sol()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _le_dragon_est_pose() -> bool:
	await _commande_dragon()
	await _poser(_sommet() + Vector3(14.0, 0.0, 0.0))
	await _attendre(func() -> bool: return _combat.cible.touchable, 400)
	if not "coups" in _combat.ile:
		_verifier(false, "le dragon posé a des attaques")
		return false
	_attaque = _combat.ile.coups
	_coups.clear()
	_combat.coup_porte.connect(func(genre: String, degats: int) -> void: _coups.append([genre, degats]))
	return true


func _annonce() -> bool:
	return _attaque.etat == _attaque.Etat.ANNONCE


func _fatigue() -> bool:
	return _attaque.etat == _attaque.Etat.FATIGUE


# Devant sa gueule, à [param metres] du milieu de son corps.
func _devant(metres: float) -> Vector3:
	return _sommet() + _combat.cible.avant() * metres


# Le héros se met devant sa gueule et attend l'attaque voulue, avant celle dont c'était le tour.
func _attirer(metres := 10.0) -> bool:
	await _attendre(func() -> bool: return _attaque.etat == _attaque.Etat.VEILLE, 900)
	await _poser(_devant(metres))
	return await _attendre(func() -> bool:
		if _attaque.etat == _attaque.Etat.VEILLE:
			_attaque.prochaine = _attaque.reglages["attaques"].keys().find(_genre)
			if not _attaque.dans(_attaque.tours(_genre), _corps.global_position):
				_corps.global_position = _devant(metres) + Vector3.UP * 0.1
		return _annonce(), 600)


func _museau() -> Vector3:
	return _combat._dragon.pointe("museau")


func _zones_au_sol() -> Array:
	return get_nodes_in_group("annonce_sol").filter(func(z: Node) -> bool: return _attaque.is_ancestor_of(z) and not z.is_queued_for_deletion())


# De combien il a tourné depuis [param avant], en degrés.
func _tourne(avant: float) -> float:
	return absf(rad_to_deg(angle_difference(avant, _combat.ile.cap())))


func _il_se_tourne() -> void:
	print("\n-- Il se tourne vers le héros --")
	var lent: float = _attaque.reglages["tourne_deg_s"]
	var derriere := _devant(-14.0)
	await _poser(derriere)
	var avant: float = _combat.ile.cap()
	var pire := 0.0
	var images := 0
	var pattes := {"Claw.L.001": 0.0, "Claw.R.001": 0.0, "Foot.L": 0.0, "Foot.R": 0.0}
	while images < 600 and _combat.cible.avant().dot((derriere - _sommet()).normalized()) < 0.997:
		_attaque._reste = 1.0  # il n'attaque pas : on ne regarde que son demi-tour
		var ici: float = _combat.ile.cap()
		await _images(1)
		images += 1
		pire = maxf(pire, _tourne(ici) * 60.0)
		for nom: String in pattes:
			pattes[nom] = snappedf(maxf(pattes[nom], _os(nom).y - _sommet().y), 0.01)
	_verifier(images < 600 and images / 60.0 > 180.0 / lent - 0.2, "le héros derrière lui, il lui fait face %.1f s après" % (images / 60.0))
	_verifier(pire <= lent * 1.02 and _tourne(avant) > 170.0, "sans à-coup : %.0f degrés par seconde au plus" % pire)
	var corps: Vector3 = _combat._dragon.corps().global_position
	_verifier(Vector2(corps.x - _sommet().x, corps.z - _sommet().z).length() < 0.05 and absf(corps.y - _sommet().y - _combat._dragon.hauteur_posee()) < 0.05,
		"sans bouger du milieu de l'île")
	_verifier(pattes.values().all(func(y: float) -> bool: return y > 0.8), "il lève ses quatre appuis l'un après l'autre, il ne glisse pas %s" % pattes)
	for i in 60:
		_attaque._reste = 1.0
		await _images(1)
	_verifier(_combat._lecteur().current_animation == "pose", "puis il se campe")
	_attaque.prochaine = 0
	await _attendre(_annonce, 200)
	_verifier(_attaque.genre == "souffle", "à 14 m, le héros est hors de portée de sa gueule : il ne mord pas dans le vide (%s)" % _attaque.genre)


func _il_mord() -> void:
	print("\n-- Il mord --")
	var fiche: Dictionary = _attaque.reglages["attaques"]["machoire"]
	_verifier(await _attirer(), "le héros devant sa gueule, il annonce")
	_verifier(not _zones_au_sol().is_empty(), "la zone est dessinée au sol")
	var cap: float = _combat.ile.cap()
	await _poser(_devant(-14.0))
	var haut := 0.0
	while _annonce():
		haut = maxf(haut, _museau().y - _sommet().y)
		await _images(1)
	_verifier(haut > 10.0 and _museau().y - _sommet().y < 1.5, "il lève la tête à %.1f m, puis la jette au sol (%.1f m)" % [haut, _museau().y - _sommet().y])
	_verifier(_attaque.dans(_attaque.tours("machoire"), _museau()), "au milieu de ce qui était rouge")
	_verifier(_fatigue() and _zones_au_sol().is_empty(), "le coup donné, la zone s'efface")
	var images := 0
	haut = 0.0
	var pv := _pv()
	while _fatigue() and images < 600:
		if images > 15:
			haut = maxf(haut, _museau().y - _sommet().y)
		if images == 60:
			_combat.cible.subir_degats(1000)
		await _images(1)
		images += 1
	_verifier(absf(images / 60.0 - float(fiche["fatigue_s"])) < 0.05 and images >= 120 and images <= 150, "il reste %.1f s la tête au sol" % (images / 60.0))
	_verifier(haut < 1.5 and _pv() == pv - 1000, "elle n'en bouge pas (%.1f m), et on le blesse" % haut)
	_verifier(_tourne(cap) < 0.01, "le héros parti derrière lui, il n'a pas tourné de tout ce temps")
	await _images(60)
	_verifier(_tourne(cap) > 15.0 and _museau().y - _sommet().y > 6.0, "puis il relève la tête et se tourne")
	var departs := []
	var durees := []
	var vu := false
	await _attirer()
	for i in 1200:
		_attaque.prochaine = 0
		if _annonce() and not vu:
			departs.append(i / 60.0)
		if vu and not _annonce():
			durees.append(snappedf(i / 60.0 - departs[-1], 0.01))
		vu = _annonce()
		await _images(1)
	var attentes := []
	for i in range(1, departs.size()):
		attentes.append(snappedf(departs[i] - departs[i - 1], 0.01))
	_verifier(durees.size() >= 2 and durees.slice(1).all(func(s: float) -> bool: return absf(s - float(fiche["annonce_s"])) < 0.03), "la zone reste %.1f s %s" % [fiche["annonce_s"], durees.slice(1)])
	var cycle := float(fiche["annonce_s"]) + float(fiche["fatigue_s"]) + float(_attaque.reglages["repos_s"])
	_verifier(attentes.size() >= 2 and attentes.all(func(s: float) -> bool: return absf(s - cycle) < 0.1), "d'une morsure à la suivante, toujours %.1f s %s" % [cycle, attentes])


func _la_zone_dessinee_est_celle_qui_touche() -> void:
	print("\n-- La zone dessinée est celle qui touche --")
	await _attirer()
	var aire := 0.0
	var dehors := 0
	for zone: MeshInstance3D in _zones_au_sol().filter(func(z: Node) -> bool: return z.name.begins_with("ZoneBoss")):
		var sommets := zone.mesh.get_faces()
		for i in range(0, sommets.size(), 3):
			aire += (sommets[i + 1] - sommets[i]).cross(sommets[i + 2] - sommets[i]).length() / 2.0
			if not _attaque.menace((sommets[i] + sommets[i + 1] + sommets[i + 2]) / 3.0):
				dehors += 1
	var vraie := 0.0
	for x in range(-88, 88):
		for z in range(-88, 88):
			if _attaque.menace(_sommet() + Vector3(x, 0, z) * 0.25):
				vraie += 0.0625
	_verifier(dehors == 0 and absf(aire - vraie) < vraie * 0.05, "%.1f m² de rouge, %.1f m² qui blessent" % [aire, vraie])


func _a_plat(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


# Le plus court chemin tout droit de [param point] à un endroit sûr sans quitter l'île :
# Vector3(mètres, direction). INF : il n'y en a pas.
func _sortie(tours: Array, point: Vector2, milieu: Vector2, rayon: float) -> Vector3:
	var mieux := Vector3(INF, 0.0, 0.0)
	for i in 72:
		var sens := Vector2.from_angle(TAU * i / 72.0)
		var loin := 0.0
		while loin < mieux.x:
			loin += PAS
			var ici := point + sens * loin
			if ici.distance_to(milieu) > rayon:
				break
			if not tours.any(func(tour: PackedVector2Array) -> bool: return Geometry2D.is_point_in_polygon(ici, tour)):
				mieux = Vector3(minf(loin, mieux.x), sens.x, sens.y)
				break
	return mieux


# Le point d'où sortir est le plus long : [mètres, où, direction].
func _pire_sortie(tours: Array, milieu: Vector2, rayon: float) -> Array:
	var pire := [0.0, milieu, Vector2.ZERO]
	for tour: PackedVector2Array in tours:
		var cadre := Rect2(tour[0], Vector2.ZERO)
		for coin in tour:
			cadre = cadre.expand(coin)
		var pas := maxf(cadre.size.length() / 40.0, 0.15)
		for x in ceili(cadre.size.x / pas) + 1:
			for y in ceili(cadre.size.y / pas) + 1:
				var point := cadre.position + Vector2(x, y) * pas
				if point.distance_to(milieu) > rayon or not Geometry2D.is_point_in_polygon(point, tour):
					continue
				var sortie := _sortie(tours, point, milieu, rayon)
				if sortie.x > pire[0]:
					pire = [sortie.x, point, Vector2(sortie.y, sortie.z)]
	return pire


func _il_reste_toujours_une_sortie() -> void:
	print("\n-- De chaque point de la zone, on peut sortir à temps --")
	var milieu := _a_plat(_sommet())
	var rayon: float = _iles.positions[-1].w - BORD
	# Le calcul lui-même : une île toute rouge, et une bande qui ne s'ouvre que sur le vide.
	var tout := PackedVector2Array([Vector2(-30, -30), Vector2(30, -30), Vector2(30, 30), Vector2(-30, 30)])
	var bande := PackedVector2Array([Vector2(-30, 10), Vector2(30, 10), Vector2(30, 30), Vector2(-30, 30)])
	_verifier(is_inf(_pire_sortie([tout], Vector2.ZERO, 21.5)[0]), "le calcul voit une île sans aucune sortie")
	_verifier(absf(_sortie([bande], Vector2(0, 21), Vector2.ZERO, 21.5).x - 11.0) < 0.3, "et ne compte pas le vide comme une sortie")
	var vitesses := {}
	for style: String in STYLES:
		current_scene.get_node("CommandesStyles").style(PackedStringArray(style.split(" ")))
		await _images(10)
		vitesses[style] = _corps.vitesse
	var lent: float = vitesses.values().min()
	for genre: String in _attaque.reglages["attaques"]:
		var annonce := float(_attaque.reglages["attaques"][genre]["annonce_s"])
		var pire := [0.0]
		for i in 8:
			_combat.ile.tourner(TAU / 8.0)
			# Les boules de feu visent le héros : sous le ventre du dragon, au large, au ras du vide.
			_corps.global_position = _sommet() + Vector3([2.0, 9.0, 16.0, 21.4][i % 4], 0.1, 0.0).rotated(Vector3.UP, i * 0.8)
			var ici := _pire_sortie(_attaque.tours(genre), milieu, rayon)
			if ici[0] > pire[0]:
				pire = ici
		var voulue: float = REACTION_S + pire[0] / lent
		_verifier(pire[0] > 0.0 and annonce >= voulue, "%s : %.1f m pour sortir au pire, il faut %.2f s à %.0f m/s, l'annonce dure %.2f s" % [
			genre, pire[0], voulue, lent, annonce])


# Un vrai héros, avec les vraies touches : il ne bouge qu'après REACTION_S, puis il court.
func _on_sort_a_temps() -> void:
	print("\n-- Le héros court --")
	var milieu := _a_plat(_sommet())
	var rates := []
	var essais := 0
	for ou: Vector2 in [Vector2(0.0, 9.0), Vector2(0.0, 10.3), Vector2(0.0, 11.8), Vector2(1.6, 10.2), Vector2(-2.0, 11.0)]:
		await _attirer()
		var avant: Vector3 = _combat.cible.avant()
		var point: Vector3 = _sommet() + avant * ou.y + avant.cross(Vector3.UP) * ou.x
		await _poser(point)
		if not _attaque.menace(_corps.global_position):
			rates.append("%s n'est pas dans la zone" % ou)
			continue
		var pv: int = _joueur.personnage.obtenir_pv()
		await _images(roundi(REACTION_S * 60.0) - 4, true)
		var sortie := _sortie(_attaque.zones, _a_plat(_corps.global_position), milieu, _iles.positions[-1].w - BORD)
		_corps.cap = atan2(sortie.y, sortie.z)
		Input.action_press("avancer")
		while _annonce():
			await _images(1, true)
		Input.action_release("avancer")
		essais += 1
		if _joueur.personnage.obtenir_pv() < pv or not _fatigue():
			rates.append("%s touché" % ou)
		await _images(2)
	_verifier(essais == 5 and rates.is_empty(), "parti %.1f s après la zone, il en sort de %d endroits sans être touché %s" % [REACTION_S, essais, rates])


# Ce que perd le héros resté dedans, en part de sa vie.
func _part_perdue() -> float:
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
	await _attirer()
	var pv: int = _joueur.personnage.obtenir_pv()
	while _annonce():
		await _images(1, true)
	await _images(3)
	return float(pv - _joueur.personnage.obtenir_pv()) / _joueur.personnage.obtenir_pv_max()


func _le_coup_ne_tue_pas() -> void:
	print("\n-- Le coup fait mal, il ne tue pas --")
	for genre: String in _attaque.reglages["attaques"]:
		var part := float(_attaque.reglages["attaques"][genre]["part_de_vie"])
		_verifier(part >= 0.3 and part <= 0.45, "%s : %d %% de la vie" % [genre, roundi(part * 100.0)])
	var voulue := float(_attaque.reglages["attaques"][_genre]["part_de_vie"])
	for style: String in STYLES:
		current_scene.get_node("CommandesStyles").style(PackedStringArray(style.split(" ")))
		await _images(30)
		_coups.clear()
		var perdue := await _part_perdue()
		_verifier(absf(perdue - voulue) < 0.01 and _corps.get_node("CombatJoueur").est_vivant(), "%s : %.1f %%, quelle que soit son armure" % [style, perdue * 100.0])
		_verifier(_coups.size() == 1 and _corps.get_node("CombatJoueur").derniere_attaque == "mâchoire du dragon vert", "un seul coup, et on sait lequel : « %s »" % _corps.get_node("CombatJoueur").derniere_attaque)
	_ev.memoire.manche = 70
	var forte := await _part_perdue()
	_verifier(_combat.force >= 2.0 and absf(forte - 0.45) < 0.01, "à la vague 70, ses coups sont %.1f fois plus forts : %.1f %%, jamais plus de 45" % [_combat.force, forte * 100.0])
	_ev.memoire.manche = 10
	_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())


func _par_dessus() -> void:
	print("\n-- Un double saut passe par-dessus --")
	await _attirer()
	await _attendre(func() -> bool: return _attaque.reste() < 0.1, 200)
	var pv: int = _joueur.personnage.obtenir_pv()
	_corps.global_position.y = _sommet().y + 4.0
	await _images(8, true)
	_verifier(_fatigue() and _joueur.personnage.obtenir_pv() == pv, "à 4 m de haut au moment du coup, il n'a rien")
	await _images(60)


func _il_quitte_l_ile() -> void:
	print("\n-- Le héros quitte l'île pendant l'annonce --")
	await _attirer()
	var pv: int = _joueur.personnage.obtenir_pv()
	await _poser(_iles.to_global(_iles.trajets[0][0]) + Vector3(-6.0, 3.0, 0.0))
	await _images(2, true)
	_verifier(not _annonce() and _zones_au_sol().is_empty(), "la zone s'efface tout de suite")
	await _images(120, true)
	_verifier(_joueur.personnage.obtenir_pv() == pv and _combat._lecteur().current_animation == "pose", "il n'a rien, et le dragon l'attend, campé")
	_corps.global_position = _devant(10.0) + Vector3.UP * 0.1
	_corps.velocity = Vector3.ZERO
	var images := 0
	while not _annonce() and images < 600:
		await _images(1)
		images += 1
	_verifier(absf(images / 60.0 - float(_attaque.reglages["premiere_s"])) < 0.1, "de retour, il a %.1f s avant l'attaque suivante" % (images / 60.0))


func _tue_pendant_l_annonce() -> void:
	print("\n-- Tué pendant l'annonce --")
	await _attirer()
	var pv: int = _joueur.personnage.obtenir_pv()
	_combat.cible.subir_degats(_combat.cible.personnage.obtenir_pv_max())
	await _images(2, true)
	_verifier(_zones_au_sol().is_empty() and _combat._lecteur().current_animation == "meurt", "la zone s'efface, il s'effondre")
	await _images(120, true)
	_verifier(_joueur.personnage.obtenir_pv() == pv, "et son dernier coup ne part pas")


# Le moment où on le frappe le plus : sa tête ne remonte pas toute droite pour retomber.
func _tue_la_tete_au_sol() -> void:
	print("\n-- Tué la tête au sol --")
	await _le_dragon_est_pose()
	await _attirer()
	await _attendre(_fatigue, 200)
	await _images(30)
	_combat.cible.subir_degats(_combat.cible.personnage.obtenir_pv_max())
	var corps: Node3D = _combat.cible
	var haut := 0.0
	while _combat.tombe():
		haut = maxf(haut, _museau().y - _sommet().y)
		await _images(1)
	var bas := _os("Head.001", corps.apparence).y - _sommet().y
	_verifier(haut < 6.0 and bas < 2.5, "sa tête ne remonte pas à plus de %.1f m, puis retombe (%.1f m)" % [haut, bas])
