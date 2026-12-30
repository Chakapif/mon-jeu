extends "res://scripts/test_vagues_chateau.gd"
## =============================================================================
## test_herse.gd — La herse de la porte du château
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_herse.gd
## Une vraie vague, posée devant la porte par « /vague porte ».

const CoupDeBrute := preload("res://scripts/coup_de_brute.gd")
const TirDeVague := preload("res://scripts/tir_de_vague.gd")
const DEHORS := Vector3(20.0, 1.0, 60.0)   # trop loin pour que la foule le voie
const DANS_LA_COUR := Vector3(66.0, 0.5, -10.0)

var _herse: Node3D


func _lancer() -> void:
	await _ouvrir_la_carte()
	_herse = _vagues.get_node_or_null("Herse")
	_verifier(_herse != null, "la herse est à la porte du château")
	if _herse != null:
		await _le_heros_la_traverse()
		await _elle_tient_trente_secondes()
		await _tous_entrent()
		await _neuve_a_la_vague_suivante()
		await _a_deux_c_est_plus_long()
		await _la_foule_suit_le_heros()
		await _jamais_enfermes()
		await _partie_quittee()
		await _la_brute()
		await _les_tireurs()
		await _l_elephant()
		await _entre_deux_vagues()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# --- Outils -----------------------------------------------------------------------

func _la_foule(numero: int, combien := 0) -> void:
	_poser(DEHORS)
	_vagues.commande(PackedStringArray([str(numero)]))
	for i in 200:
		await _secondes(0.1)
		if _vagues._paquets.size() > 0 and _vagues._paquets.all(func(p: Dictionary) -> bool: return p["parti"] and p["a_creer"].is_empty()):
			break
		_vagues._depuis += 1.0  # les départs, plus vite
	if combien > 0:
		for ennemi in _vagues.ennemis_vivants().slice(combien):
			_tuer(ennemi)
		await _secondes(0.1)


func _devant_la_porte() -> void:
	_vagues.commande(PackedStringArray(["porte"]))


func _passes() -> int:
	return _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool:
		return not _herse.dehors(e.global_position)).size()


# Les secondes entre le premier coup et la fin, ou -1.
func _duree_jusqu_a_la_casse(limite: float) -> float:
	var premier := [-1.0]
	var temps := [0.0]
	var entame := func() -> void:
		if premier[0] < 0.0:
			premier[0] = temps[0]
	_herse.frappee.connect(entame)
	while _herse.baissee() and temps[0] < limite:
		await _secondes(0.1)
		temps[0] += 0.1
	_herse.frappee.disconnect(entame)
	return temps[0] - premier[0] if premier[0] >= 0.0 and not _herse.baissee() else -1.0


# --- Le héros ---------------------------------------------------------------------

func _le_heros_la_traverse() -> void:
	print("\n-- Le héros la traverse --")
	_verifier(not _herse.baissee(), "levée tant qu'aucune vague n'est lancée")
	await _la_foule(1)
	await _secondes(1.0)
	_verifier(_herse.baissee() and _herse.reste == 1.0, "baissée et neuve au début de la vague")
	for sens in [1.0, -1.0]:
		var depart := _corps.global_transform
		depart.origin = Vector3(60.0 - 5.0 * sens, 0.6, -10.0)
		_verifier(not _corps.test_move(depart, Vector3(10.0 * sens, 0.0, 0.0)), "il passe, %s" % ("en entrant" if sens > 0.0 else "en sortant"))
		var squelette: CharacterBody3D = _vagues.ennemis_vivants()[0]
		var essai := squelette.global_transform
		essai.origin = Vector3(56.5, 0.3, -10.0)
		if sens > 0.0:
			squelette.collision_mask |= 64
			_verifier(squelette.test_move(essai, Vector3(6.0, 0.0, 0.0)), "un squelette ne passe pas")


# --- La foule ---------------------------------------------------------------------

func _elle_tient_trente_secondes() -> void:
	print("\n-- Trente secondes --")
	var vivants: int = _vagues.ennemis_vivants().size()
	var vie: float = _vagues._assaut.vie
	_devant_la_porte()
	var duree := await _duree_jusqu_a_la_casse(60.0)
	print("note : cassée %.1f s après le premier coup, par %d squelettes" % [duree, vivants])
	_verifier(absf(duree - 30.0) <= 1.0, "elle tient trente secondes contre la foule (%.1f s)" % duree)
	_verifier(_passes() <= 1 and _vagues._assaut.vie == vie, "personne n'est entré avant, le château n'a rien perdu")
	var pres: int = _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return _herse.distance(e.global_position) < 7.0).size()
	_verifier(pres >= vivants - 2, "la foule s'entasse devant : %d sur %d à moins de 7 m" % [pres, vivants])


func _tous_entrent() -> void:
	print("\n-- Cassée, tous entrent --")
	var vivants: int = _vagues.ennemis_vivants().size()
	var secondes := 0.0
	_vagues._assaut.vie = 1.0
	while _vagues.dedans() < vivants and secondes < 25.0:
		await _secondes(0.5)
		secondes += 0.5
		_vagues._assaut.vie = 1.0
	_verifier(_vagues.dedans() == vivants, "%d sur %d dans la cour en %.1f s" % [_vagues.dedans(), vivants, secondes])


func _neuve_a_la_vague_suivante() -> void:
	print("\n-- La vague suivante --")
	await _la_foule(1, 2)
	_verifier(_herse.baissee() and _herse.reste == 1.0, "de nouveau baissée et neuve")


func _a_deux_c_est_plus_long() -> void:
	print("\n-- À deux --")
	_devant_la_porte()
	await _secondes(8.0)
	var avant: float = _herse.reste
	await _secondes(20.0)
	print("note : à deux, %.1f %% en 20 s" % [(avant - _herse.reste) * 100.0])
	_verifier(absf((avant - _herse.reste) - 20.0 / 120.0) < 0.02, "deux squelettes mettraient quatre fois plus de temps")
	_verifier(_passes() == 0, "aucun n'est réapparu derrière elle")


func _la_foule_suit_le_heros() -> void:
	print("\n-- Le héros, dehors puis dedans --")
	await _la_foule(1)
	_devant_la_porte()
	await _secondes(6.0)
	var entamee: float = _herse.reste
	_verifier(entamee < 1.0, "ils la frappent")
	_poser(Vector3(48.0, 0.5, -10.0))
	await _secondes(3.0)
	var pendant: float = _herse.reste
	await _secondes(4.0)
	_verifier(is_equal_approx(_herse.reste, pendant), "le héros dehors, tout près : ils la laissent pour lui")
	var autour: int = _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(_corps.global_position) < 6.0).size()
	_verifier(autour >= 20, "%d squelettes autour de lui" % autour)
	_poser(DANS_LA_COUR)
	await _secondes(10.0)
	_verifier(_herse.reste < pendant - 0.05, "le héros dans la cour : ils reviennent la frapper")
	_verifier(_passes() == 0, "et ils ne la traversent pas pour le rejoindre")


func _jamais_enfermes() -> void:
	print("\n-- Derrière elle --")
	await _la_foule(1, 8)
	for i in 8:
		var squelette: Node3D = _vagues.ennemis_vivants()[i]
		squelette.global_position = Vector3(64.0 + i / 4 * 1.5, 0.3, -12.0 + i % 4 * 1.3)
		squelette.reset_physics_interpolation()
	_poser(Vector3(46.0, 0.5, -10.0))
	var secondes := 0.0
	while _passes() > 0 and secondes < 15.0:
		await _secondes(0.5)
		secondes += 0.5
	_verifier(_herse.baissee() and _passes() == 0, "déjà dans la cour, ils ressortent vers le héros (%.1f s)" % secondes)
	print("\n-- Une grosse foule, avec des briseurs --")
	await _la_foule(6)
	for ennemi in _vagues.ennemis_vivants():
		if ennemi.coup_leve is CoupDeBrute:  # elle la casse en un coup : voir _la_brute()
			_tuer(ennemi)
	await _secondes(0.1)
	var vivants: int = _vagues.ennemis_vivants().size()
	_devant_la_porte()
	var duree := await _duree_jusqu_a_la_casse(60.0)
	_verifier(absf(duree - 30.0) <= 1.0, "%d squelettes ne la cassent pas plus vite (%.1f s)" % [vivants, duree])
	secondes = 0.0
	while _vagues.dedans() < vivants and secondes < 30.0:
		await _secondes(0.5)
		secondes += 0.5
		_vagues._assaut.vie = 1.0
	_verifier(_vagues.dedans() >= vivants, "les %d sont entrés en %.1f s (%d dans la cour)" % [vivants, secondes, _vagues.dedans()])
	await _la_foule(1)
	_devant_la_porte()
	await _secondes(5.0)


func _partie_quittee() -> void:
	print("\n-- Partie quittée --")
	await _secondes(0.5)
	var ecrite: Dictionary = JSON.parse_string(JSON.stringify(_vagues._assaut.vers_dictionnaire()))["foule"]
	_verifier(absf(float(ecrite.get("herse", -1.0)) - _herse.reste) < 0.02, "son état est gardé avec la foule")
	var reste: float = _herse.reste
	_herse.remettre(ecrite)
	_verifier(_herse.baissee() and absf(_herse.reste - reste) < 0.02, "elle revient aussi abîmée")
	_herse.remettre({"herse": 0.0})
	_verifier(not _herse.baissee(), "cassée, elle reste cassée")


# --- La Brute ---------------------------------------------------------------------

func _la_brute() -> void:
	print("\n-- La Brute --")
	await _la_foule(3)
	for ennemi in _vagues.ennemis_vivants():
		if not ennemi.coup_leve is CoupDeBrute:
			_tuer(ennemi)
	await _secondes(0.2)
	var brute: CharacterBody3D = _vagues.ennemis_vivants()[0]
	_devant_la_porte()
	var coups := [0]
	brute.coup_donne.connect(func() -> void: coups[0] += 1)
	var secondes := 0.0
	while _herse.baissee() and secondes < 20.0:
		await _secondes(0.1)
		secondes += 0.1
	_verifier(not _herse.baissee() and coups[0] == 1, "un seul coup de la Brute (%d coup, %.1f s)" % [coups[0], secondes])
	secondes = 0.0
	while _vagues.dedans() == 0 and secondes < 20.0:
		await _secondes(0.5)
		secondes += 0.5
	_verifier(_vagues.dedans() == 1, "puis elle entre (%.1f s)" % secondes)


# --- Les tireurs et l'éléphant ----------------------------------------------------

# Combien de lignes de tir, au plus, pendant [param s] secondes.
func _lignes_pendant(s: float) -> int:
	var au_plus := 0
	for i in ceili(s * 10.0):
		await _secondes(0.1)
		au_plus = maxi(au_plus, get_nodes_in_group(TirDeVague.GROUPE).size())
	return au_plus


func _les_tireurs() -> void:
	print("\n-- Les tireurs --")
	await _la_foule(2)
	for ennemi in _vagues.ennemis_vivants():
		if not ennemi.coup_leve is TirDeVague:
			_tuer(ennemi)
	await _secondes(0.2)
	var tireurs: int = _vagues.ennemis_vivants().size()
	var vie: float = _vagues._assaut.vie
	_devant_la_porte()
	var coups := [0]
	var compter := func() -> void: coups[0] += 1
	_herse.frappee.connect(compter)
	var lignes := await _lignes_pendant(12.0)
	_herse.frappee.disconnect(compter)
	_verifier(tireurs > 0 and lignes == 0, "%d tireurs devant, le héros loin : ils ne tirent sur rien (%d ligne)" % [tireurs, lignes])
	_verifier(coups[0] > 0 and _herse.baissee() and _herse.reste > 0.5, "ils la frappent comme les autres, sans la casser d'un coup (%d coups, reste %.2f)" % [coups[0], _herse.reste])
	_poser(DANS_LA_COUR)
	lignes = await _lignes_pendant(8.0)
	_verifier(lignes > 0 and _herse.baissee(), "le héros derrière : ils tirent sur lui, pas sur elle (%d à la fois, reste %.2f)" % [lignes, _herse.reste])
	_verifier(_passes() == 0 and _vagues._assaut.vie == vie, "aucun n'est entré, le château n'a rien perdu")


func _l_elephant() -> void:
	print("\n-- L'éléphant --")
	await _la_foule(5)
	var elephant: CharacterBody3D
	for i in 60:  # au-delà de « maximum_vivants », des squelettes naissent encore
		for ennemi in _vagues.ennemis_vivants():
			if ennemi.marche.chasseur:
				elephant = ennemi
			else:
				_tuer(ennemi)
		await _secondes(0.1)
	_verifier(_vagues.ennemis_vivants() == [elephant], "il ne reste que lui")
	for i in 3000:
		await _secondes(0.02)
		if elephant._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	elephant.global_position = _vagues._au_sol(Vector3(10.0, 0.0, 20.0)) + Vector3.UP * 0.05
	elephant.marche.reprendre_au_plus_pres()
	var vie: float = _vagues._assaut.vie
	_poser(DANS_LA_COUR)
	await _secondes(30.0)
	var attend: float = _herse.distance(elephant.global_position)
	_verifier(_herse.dehors(elephant.global_position) and attend > 7.0 and attend < 25.0, "le héros dans la cour : il attend à %.0f m d'elle" % attend)
	for tour in 2:
		_poser(Vector3(48.0, 0.5, -10.0 + 12.0 * tour))
		var pres := INF
		for i in 100:
			await _secondes(0.1)
			pres = minf(pres, elephant.global_position.distance_to(_corps.global_position))
		_verifier(elephant.marche.en_poursuite() and pres < 7.0, "le héros ressort : il arrive sur lui (%.1f m)" % pres)
		_poser(DANS_LA_COUR)
		await _secondes(20.0)
		attend = _herse.distance(elephant.global_position)
		_verifier(_herse.dehors(elephant.global_position) and attend > 7.0 and attend < 25.0, "le héros rentre : il repart attendre, à %.0f m" % attend)
	_verifier(_herse.baissee() and _herse.reste == 1.0 and _vagues._assaut.vie == vie, "ni la herse ni le château n'ont rien perdu (herse %.3f, château %.3f puis %.3f)" % [_herse.reste, vie, _vagues._assaut.vie])
	await _ses_archers(elephant)


# Ils sautent à terre quand il meurt. Le premier tombe droit vers elle, encore en l'air.
func _ses_archers(elephant: CharacterBody3D) -> void:
	print("\n-- Ses deux archers, descendus --")
	var archers: Array = elephant._a_bord()
	_poser(DEHORS)
	elephant.global_position = _vagues._au_sol(Vector3(48.0, 0.0, -10.0)) + Vector3.UP * 0.05
	await _secondes(1.0)
	_verifier(archers.size() == 2 and archers.all(func(a: Node3D) -> bool: return not a.has_node("DevantLaHerse")),
		"dans la nacelle, ils ne s'occupent pas d'elle")
	var vie: float = _vagues._assaut.vie
	var coups := [0]
	_herse.frappee.connect(func() -> void: coups[0] += 1)
	for i in 10:  # un gros coup ne suffit pas toujours (assauts.json, « os_ensorceles »)
		_tuer(elephant)
		await _secondes(0.02)
	_verifier(not elephant.est_vivant() and _vagues.restants() == 2, "lui mort, la vague les compte")
	archers[0].global_position = Vector3(57.0, 1.5, -10.0)
	archers[0]._elan = Vector3(archers[0].SAUT.x, archers[0].SAUT.y, 0.0)
	archers[0]._en_l_air = true
	var entres := 0
	for i in 400:  # ils courent d'abord vers le héros, le temps de leur rancune
		await _secondes(0.1)
		entres = maxi(entres, _passes())
	_verifier(entres == 0 and _herse.baissee(), "elle les arrête, même en plein saut (%d passé, reste %.2f)" % [entres, _herse.reste])
	_verifier(coups[0] > 0 and _herse.reste < 1.0, "ils la frappent (%d coups)" % coups[0])
	_verifier(_vagues._assaut.vie == vie, "le château n'a rien perdu")


func _entre_deux_vagues() -> void:
	print("\n-- Entre deux vagues --")
	await _la_foule(1)
	_verifier(_herse.baissee(), "baissée pendant la vague")
	await _vider_la_vague()
	await _secondes(0.5)
	_verifier(not _vagues.en_cours() and not _herse.baissee(), "levée une fois la vague repoussée")
	await _la_foule(1)
	_herse.casser()
	await _la_foule(11)
	_verifier(_vagues.numero == 11 and _herse.baissee() and _herse.reste == 1.0, "cassée, elle est neuve à la vague 11")
