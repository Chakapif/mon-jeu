extends "res://scripts/test_grand_siege.gd"
## =============================================================================
## test_repli_du_siege.gd — « Baissez la herse ! » : on comprend, les hommes rentrent, elle tombe seule
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_repli_du_siege.gd
## Le repli entier (grand_siege/repli.gd) : le crieur, le sous-titre, le temps qui reste, nos hommes tous
## rentrés quand elle tombe, aucun levier. Puis un héros resté dehors : seul, il meurt ; s'il tient jusqu'à
## l'aube, la herse remonte. Code 1 si échec.

const DEHORS := Vector3(2, 0.05, 24)
const DEDANS := Vector3(-6.0, 7.05, 60.0)


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	await _ouvrir(7)
	_sans_levier()
	await _le_repli()
	await _reste_dehors_jusqu_a_l_aube()
	await _reste_dehors_et_meurt()
	print("REPLI DU SIÈGE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _sans_levier() -> void:
	print("-- Plus de levier --")
	var zones: Array = _nuit.suite.herse.find_children("*", "Area3D", true, false).filter(func(z: Node) -> bool: return z.has_method("invite"))
	_verifier(zones.is_empty(), "rien à cliquer sur la herse (%d zone)" % zones.size())
	_verifier(not _nuit.reglages["herse"].has("treuil"), "le levier n'est plus dans les réglages")


# La nuit, dix secondes avant que le mur tombe ; le héros est en [param ou].
func _avant_le_mur(ou: Vector3) -> void:
	_nuit.recommencer()
	_fin.clear()
	_lignes.clear()
	_nuit.heure = _nuit.suite.chute_s() - 10.0
	_nuit._reculer("essai : le troisième acte est fini")
	_poser(ou)


func _soigner() -> void:
	root.get_node("Joueur").personnage.restaurer_tout()


func _le_repli() -> void:
	print("-- Le repli --")
	_avant_le_mur(DEDANS)
	var repli: Node3D = _nuit.suite.repli
	var herse: Node3D = _nuit.suite.herse
	_verifier(repli.sous_titre() == "" and repli.crieur.dit() == "", "avant, personne ne crie")
	while not repli.annonce and _nuit.heure < _nuit.suite.chute_s() + 5.0:
		await _images(1)
	_verifier(not _nuit.suite.mur_tombe, "le repli est crié avant que le mur tombe")
	var temps: float = repli.reste()
	_verifier(temps >= 15.0, "il reste %.0f s pour rentrer" % temps)
	await _images(2)
	_verifier("herse" in repli.crieur.dit(), "il le crie, écrit au-dessus de lui : « %s »" % repli.crieur.dit())
	_verifier(repli.crieur.global_position.z < 45.0 and repli.crieur.global_position.distance_to(herse.cible.global_position) < 9.0, "on le voit près de la porte, à %.1f m" % repli.crieur.global_position.distance_to(herse.cible.global_position))
	# Vu, il ne se répète pas en bas ; le compte, lui, y reste.
	var oeil := Camera3D.new()
	root.add_child(oeil)
	oeil.global_position = repli.crieur.global_position + Vector3(0, 2, -14)
	oeil.look_at(repli.crieur.global_position + Vector3.UP * 2)
	oeil.make_current()
	await process_frame
	await process_frame
	_verifier(repli.crieur.dit() != "" and not repli.crieur.dit() in repli.sous_titre() and "dans" in repli.sous_titre(), "quand on le voit, en bas il ne reste que le compte : « %s »" % repli.sous_titre())
	oeil.look_at(oeil.global_position + Vector3(0, 0, -10))
	await process_frame
	await process_frame
	_verifier(repli.crieur.dit() in repli.sous_titre(), "de dos, la phrase revient en bas")
	oeil.queue_free()
	await process_frame
	var courent: int = _nuit.defenseurs.filter(func(h: Node3D) -> bool: return h.etat == h.Etat.COURT).size()
	_verifier(courent == _nuit.defenseurs.size(), "nos hommes courent : %d sur %d" % [courent, _nuit.defenseurs.size()])
	var comptes := {}
	var ordre := false
	var rentres_a := -1.0
	while not herse.barre() and repli.reste() > 0.0:
		await _images(1)
		_soigner()
		if "dans" in repli.sous_titre():
			comptes[repli.sous_titre()] = true
		ordre = ordre or repli.crieur.dit() == "Baissez la herse !"
		if rentres_a < 0.0 and _nuit.defenseurs.all(func(h: Node3D) -> bool: return h.global_position.z > 46.5):
			rentres_a = repli.reste()
	_verifier(comptes.size() >= 10, "le temps qui reste se lit, seconde par seconde (%d textes)" % comptes.size())
	_verifier(ordre, "« Baissez la herse ! », juste avant qu'elle tombe")
	_verifier(herse.barre(), "elle tombe toute seule")
	_verifier(repli.crieur.global_position.z > 46.5, "le crieur est passé dessous, en z = %.1f" % repli.crieur.global_position.z)
	_verifier(rentres_a >= 0.0, "nos hommes sont tous rentrés, %.1f s avant (z : %s)" % [rentres_a, _nuit.defenseurs.map(func(h: Node3D) -> int: return roundi(h.global_position.z))])
	var ennemis: int = _nuit.vivants().filter(func(e: Node3D) -> bool: return e.global_position.z > 45.6).size()
	_verifier(ennemis == 0, "aucun ennemi n'est passé avant elle (%d)" % ennemis)
	await _images(60 * 6)
	_verifier(repli.sous_titre() == "", "puis l'écran se tait")
	var debut: float = _nuit.heure
	while not _nuit.suite.herse_perdue() and _nuit.heure < debut + 200.0:
		await _images(20)
		_soigner()
	_verifier(_nuit.suite.herse_perdue(), "personne ne la défend : elle cède, %.0f s après" % (_nuit.heure - debut + 6.0))


# Il tient dehors toute la nuit, la herse aussi : à l'aube elle remonte, et il rentre.
func _reste_dehors_jusqu_a_l_aube() -> void:
	print("-- Resté dehors, il tient jusqu'à l'aube --")
	_avant_le_mur(DEHORS)
	var herse: Node3D = _nuit.suite.herse
	while not herse.barre() and _nuit.heure < 460.0:
		await _images(1)
		_soigner()
	_verifier(herse.barre(), "elle tombe, même s'il est dehors")
	_verifier(_trace("le héros est resté dehors") == 1, "le journal le dit")
	herse._brute_dans = 1.0e9  # le pire cas : personne ne la soulève, elle ne cède pas
	herse.cible.pv_max = 100000000
	herse.cible.pv = 100000000
	_nuit.heure = _nuit.suite.aube_s() - 20.0
	for i in 60 * 90:
		await _images(1)
		_soigner()
		if is_instance_valid(_nuit.suite.seigneur) and _nuit.suite.seigneur.est_vivant():
			_pilote_abat(_nuit.suite.seigneur)
		if not _fin.is_empty():
			break
	_verifier(_fin == [true], "la nuit finit quand même : %s" % [_fin])
	await _images(60 * 4)
	_verifier(herse.laisse_passer() and herse._grille.position.y > herse._seuil.y + 4.0, "la herse est remontée : il peut rentrer")


func _pilote_abat(ennemi: CharacterBody3D) -> void:
	ennemi.subir_degats(100000000)


# Seul contre l'armée, devant la herse, sans se battre : rien ne le sauve. À l'écart, dans la cour basse, ils
# vont d'abord à la herse et le laissent, comme avant : elle finit par céder, et il peut rentrer.
func _reste_dehors_et_meurt() -> void:
	print("-- Resté dehors, seul --")
	_avant_le_mur(Vector3(-12, 0.05, 40))
	_soigner()
	var herse: Node3D = _nuit.suite.herse
	while not herse.barre() and _nuit.heure < 460.0:
		await _images(1)
	var debut: float = _nuit.heure
	while _fin.is_empty() and _nuit.heure < debut + 120.0:
		await _images(10)
	_verifier(_fin == [false], "il meurt dehors, %.0f s après la herse" % (_nuit.heure - debut))
