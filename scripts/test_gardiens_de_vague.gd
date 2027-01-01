extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_gardiens_de_vague.gd — Les gardiens des îles, au sol, contre le château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardiens_de_vague.gd
## La vraie vague 20, avec chacun des quatre gardiens à son tour.

const PLAINE := Vector3(40.0, 0.5, -10.0)
const PAIRES := [["gardien_ogre", "gardien_yeti"], ["gardien_geant", "gardien_elementaire"]]

var _herse: Node3D


func _lancer() -> void:
	_le_tableau()
	await _ouvrir_la_carte()
	_herse = _vagues.get_node("Herse")
	# Les squelettes de la carte se mêleraient des mesures.
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("marche") == null and "id_pnj" in ennemi and ennemi.id_pnj.begins_with("squelette"):
			ennemi.queue_free()
	_la_phrase()
	await _jusqu_au_chateau(PAIRES[0], ["nord", "sud"])
	await _jusqu_au_chateau(PAIRES[1], ["ouest", "nord"])
	await _contre_le_heros(PAIRES[0])
	await _contre_le_heros(PAIRES[1])
	await _le_yeti_et_le_mur()
	await _partie_quittee()
	await _vague_repoussee()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _gardiens() -> Array:
	return _vagues.ennemis_vivants().filter(func(e: Node) -> bool: return e.donnees["famille"] == "gardien")


# Lance la vague 20 avec ces gardiens-là, tous partis.
func _lancer_avec(sortes: Array, seuls := false) -> Array:
	Assaut.reglages()["gardiens"]["sortes"] = sortes.duplicate()
	_poser(LOIN)
	_vagues.commande(PackedStringArray(["20"]))
	for i in 300:
		await _secondes(0.1)
		if _vagues._paquets.size() > 0 and _vagues._paquets.all(func(p: Dictionary) -> bool: return p["parti"] and p["a_creer"].is_empty()):
			break
		_vagues._depuis += 1.0
	if seuls:
		for ennemi in _vagues.ennemis_vivants():
			if ennemi.donnees["famille"] != "gardien":
				_tuer(ennemi)
		await _secondes(0.1)
	return _gardiens()


# --- Le tableau -------------------------------------------------------------------

func _le_tableau() -> void:
	print("\n-- Le tableau --")
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])
	for ligne: Array in [[20, 2], [40, 3], [60, 3], [80, 3]]:
		var groupes := Assaut.composition(ligne[0], 42)
		var gardiens := []
		var garde := 0
		var departs := []
		for groupe: Dictionary in groupes:
			for id: String in groupe["ennemis"]:
				if id.begins_with("gardien_"):
					gardiens.append(id)
					departs.append(groupe["apres_s"])
				else:
					garde += int(groupe["ennemis"][id])
		var differents := {}
		for id in gardiens:
			differents[id] = true
		_verifier(gardiens.size() == ligne[1] and differents.size() == ligne[1] and garde == 12,
			"vague %d : %s, et %d squelettes" % [ligne[0], gardiens, garde])
		_verifier(departs == range(ligne[1]).map(func(i: int) -> float: return i * 40.0), "ils partent à 40 s d'écart %s" % [departs])
		_verifier(groupes == Assaut.composition(ligne[0], 42), "les mêmes pour la même partie")
	_verifier(Assaut.composition(30, 42).is_empty(), "vague 30 : toujours Cethiel")


func _la_phrase() -> void:
	_vagues._assaut.prochaine = 20
	_verifier("Deux gardiens" in _vagues.phrase_pour("a_donner"), "Luthien annonce deux gardiens")
	_vagues._assaut.prochaine = 1


# --- Sans le héros ----------------------------------------------------------------

func _jusqu_au_chateau(paire: Array, routes: Array) -> void:
	print("\n-- Sans le héros : %s, routes %s --" % [paire, routes])
	for graine in range(1, 500):
		var tirage := Assaut.composition(20, graine)
		if tirage[1]["route"] == routes[0] and tirage[2]["route"] == routes[1]:
			_vagues._assaut._graine = graine
			break
	# Avant : la garde abattue fait monter le héros de niveau.
	var attendue: int = _joueur.personnage.degats_au_niveau(20790)
	var eux := await _lancer_avec(paire, true)
	_verifier(eux.size() == 2, "deux gardiens au sol")
	if eux.size() != 2:
		return
	_verifier(eux.all(func(g: Node) -> bool: return g.pv_max == attendue and g.personnage.obtenir_pv() == attendue),
		"leur vie : %d, attendu %d" % [eux[0].pv_max, attendue])
	var casses := [0]
	var compter := func() -> void: casses[0] += 1
	_herse.cassee.connect(compter)
	var avant := {}
	var plus_bas := INF
	var sauts := 0
	var secondes := 0.0
	var arrives := {}
	var perte := -1.0
	while arrives.size() < 2 and secondes < 150.0:
		_vagues._assaut.vie = 1.0
		await _secondes(1.0 / 60.0)
		secondes += 1.0 / 60.0
		for gardien: CharacterBody3D in eux:
			var ici := gardien.global_position
			var sol: float = _vagues._au_sol(ici).y
			if sol - ici.y < 5.0:  # plus haut, c'est le toit du donjon, qui dépasse de ses murs
				plus_bas = minf(plus_bas, ici.y - sol)
			if avant.has(gardien) and ici.distance_to(avant[gardien]) > 1.0:
				sauts += 1
			avant[gardien] = ici
			if gardien.marche.arrive():
				arrives[gardien] = true
	_herse.cassee.disconnect(compter)
	_verifier(arrives.size() == 2, "les deux arrivent au bout de la cour (%.0f s)" % secondes)
	_verifier(casses[0] == 1, "la herse est cassée d'un coup")
	_verifier(sauts == 0 and plus_bas > -0.6, "aucun ne tombe ni n'est replacé (%d fois, au plus bas %.2f m sous le sol)" % [sauts, -minf(plus_bas, 0.0)])
	_verifier(_vagues.dedans() == 24, "au château, chacun pèse comme douze squelettes")
	perte = _vagues._assaut.vie
	await _secondes(1.0)
	_verifier(_vagues._assaut.vie < perte, "ils abîment le château")


# --- Contre le héros --------------------------------------------------------------

func _contre_le_heros(paire: Array) -> void:
	print("\n-- Contre le héros : %s --" % [paire])
	var eux := await _lancer_avec(paire, true)
	_poser(PLAINE)
	for i in 2:
		eux[i].global_position = _vagues._navigation.au_plus_pres(PLAINE + Vector3(-7.0, 0.0, 5.0 * (i * 2 - 1)))
		eux[i].reset_physics_interpolation()
	var ensemble := 0
	var barres := {}       # combien de barres de gardien à l'écran
	var sans_sortie := 0
	var fin := {}          # gardien -> instant de son dernier impact
	var levait := {}
	var plus_court := INF  # entre la fin d'un coup et le début du suivant
	var dernier := -INF
	var annonces := {}
	var annonce_min := INF
	var debut := {}
	var temps := 0.0
	var image := 1.0 / 60.0
	while temps < 40.0:
		await _secondes(image)
		temps += image
		barres[eux.filter(func(g: Node) -> bool: return g._barre.visible).size()] = true
		var leves := eux.filter(func(g: Node) -> bool: return not g.zones.is_empty())
		ensemble += int(leves.size() > 1)
		for gardien in eux:
			var leve: bool = gardien in leves
			if leve and not levait.get(gardien, false):
				annonces[gardien] = int(annonces.get(gardien, 0)) + 1
				debut[gardien] = temps
				plus_court = minf(plus_court, temps - dernier)
				sans_sortie += int(not gardien.reste_un_abri(gardien.zones))
			elif not leve and levait.get(gardien, false):
				dernier = temps
				annonce_min = minf(annonce_min, temps - debut[gardien])
			levait[gardien] = leve
	print("note : coups %s, annonce la plus courte %.2f s, répit le plus court %.2f s" % [annonces.values(), annonce_min, plus_court])
	_verifier(annonces.size() == 2, "les deux attaquent le héros")
	_verifier(barres.keys() == [1], "une seule barre de gardien à l'écran, toujours %s" % [barres.keys()])
	_verifier(ensemble == 0, "jamais deux coups levés à la fois")
	_verifier(plus_court >= 0.98, "au moins une seconde entre un coup et l'annonce du suivant")
	_verifier(annonce_min >= 1.7 and sans_sortie == 0, "chaque coup est annoncé longtemps, avec une sortie")
	await _dans_la_zone_puis_dehors(eux)


func _dans_la_zone_puis_dehors(eux: Array) -> void:
	for reste in [true, false]:
		var qui: Node = null
		for i in 1200:
			await _secondes(1.0 / 60.0)
			for gardien in eux:
				if not gardien.zones.is_empty():
					qui = gardien
			if qui != null:
				break
		if qui == null:
			_verifier(false, "un coup annoncé")
			return
		if not reste:
			_poser(_corps.global_position + Vector3(0.0, 0.0, 12.0))
		var perdu := [0]
		var note := func(pv: int, _maximum: int) -> void: perdu[0] = maxi(perdu[0], _joueur.personnage.obtenir_pv_max() - pv)
		_joueur.personnage.pv_change.connect(note)
		while is_instance_valid(qui) and not qui.zones.is_empty():
			await physics_frame
		await physics_frame
		_joueur.personnage.pv_change.disconnect(note)
		_verifier(perdu[0] > 0 if reste else perdu[0] == 0, "resté dans la zone : touché (%d)" % perdu[0] if reste else "sorti à temps : rien")
		await _secondes(0.1)


func _le_yeti_et_le_mur() -> void:
	print("\n-- Le yéti et le mur --")
	var eux := await _lancer_avec(PAIRES[0], true)
	for gardien in eux:
		if gardien.id_pnj != "gardien_yeti":
			_tuer(gardien)
	var yeti: CharacterBody3D = _gardiens()[0]
	_herse.casser()
	yeti.global_position = _vagues._navigation.au_plus_pres(Vector3(56.0, 0.0, -24.0))
	yeti.reset_physics_interpolation()
	_poser(Vector3(64.5, 0.5, -24.0))
	var a_travers := false
	for i in 180:
		await _secondes(1.0 / 60.0)
		var ici := yeti.global_position
		a_travers = a_travers or (ici.x > 60.0 and absf(ici.z + 10.0) > 3.0 and i < 60)
	_verifier(not a_travers, "il ne bondit pas par-dessus le mur")
	for i in 900:
		await _secondes(1.0 / 60.0)
		if yeti.global_position.x > 62.0:
			break
	_verifier(yeti.global_position.x > 62.0, "il fait le tour par la porte")


# --- Quitter, gagner --------------------------------------------------------------

func _partie_quittee() -> void:
	print("\n-- Partie quittée --")
	var eux := await _lancer_avec(PAIRES[0])
	var blesse: CharacterBody3D = eux[0]
	blesse.personnage.definir_pv(roundi(blesse.pv_max * 0.4))
	var id: String = blesse.id_pnj
	await _secondes(1.0)
	var la := blesse.global_position
	var combien: int = _vagues.restants()
	_vagues._assaut.foule = JSON.parse_string(JSON.stringify(_vagues._assaut.foule))
	_vagues._retirer_les_ennemis()
	_vagues._reprendre()
	await _secondes(0.6)
	var revenus := _gardiens()
	var lui := revenus.filter(func(g: Node) -> bool: return g.id_pnj == id)
	_verifier(revenus.size() == 2 and _vagues.restants() == combien, "les deux gardiens et leur garde reviennent (%d sur %d)" % [_vagues.restants(), combien])
	_verifier(lui.size() == 1 and absf(float(lui[0].personnage.obtenir_pv()) / lui[0].pv_max - 0.4) < 0.01
		and lui[0].global_position.distance_to(la) < 4.0, "le blessé aussi, à 40 % de sa vie, au même endroit")


func _vague_repoussee() -> void:
	print("\n-- Vague repoussée --")
	var eux := await _lancer_avec(PAIRES[1])
	for ennemi in _vagues.ennemis_vivants():
		if not ennemi in eux:
			_tuer(ennemi)
	_tuer(eux[0])
	await _secondes(1.0)
	_verifier(_vagues.en_cours(), "un gardien debout : la vague continue")
	_tuer(eux[1])
	await _secondes(1.0)
	_verifier(not _vagues.en_cours() and _vagues._assaut.prochaine == 21, "tous morts : la vague est gagnée, la 21 attend")
	_verifier(root.find_children("BarreGardien*", "CanvasLayer", true, false).all(func(b: CanvasLayer) -> bool: return not b.visible), "leurs barres de vie sont parties")
