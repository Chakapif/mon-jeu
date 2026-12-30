extends "res://scripts/test_longue_vue.gd"
## =============================================================================
## test_longue_vue_blocages.gd — Longue-vue en main, on marche et on fouille
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_longue_vue_blocages.gd
## Rejoue ce qui bloquait un joueur, longue-vue en main : sauter sur une île le faisait
## voler sans pouvoir s'y reposer, et le clic droit ne fouillait plus les corps. Reprend
## les aides de test_longue_vue.gd.

## Sur la quatrième île, à l'intérieur de ses bords.
const SUR_L_ILE := Vector3(100.7, 31.0, -143.5)

var _notees: Array[String] = []


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[longue_vue]"):
			_notees.append(ligne))
	print("=== Longue-vue : marcher et fouiller ===")
	for carte: String in ["jeu", "jeanzantest"]:
		await _tester_autre_carte(carte)
		_donnees.reinitialiser()
	await _ouvrir("essai")
	_utiliser()
	_donnees.personnage.invulnerable = true  # pas « intouchable » : il interdit l'envol
	await _tester_sur_l_ile()
	await _tester_fouille()
	await _tester_ouverture()
	DirAccess.remove_absolute(CARNET)
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Ni longue-vue, ni vol : Espace tenu y reste un saut, le clic droit bref y fouille.
func _tester_autre_carte(carte: String) -> void:
	await _ouvrir(carte)
	_verifier(not Catalogue.systeme_actif("longue_vue") and _vue == null and _vol == null
		and _exemplaires() == 0, "%s : ni longue-vue, ni vol, ni visée" % carte)
	await _physique(60)
	var bas := _joueur.global_position.y
	Input.action_press("sauter")
	await _physique(10)
	var haut := _joueur.global_position.y
	await _physique(110)
	Input.action_release("sauter")
	_verifier(haut > bas + 0.5 and _joueur.is_on_floor() and absf(_joueur.global_position.y - bas) < 0.3,
		"%s : Espace tenu deux secondes, un saut, et il retombe (%.2f, %.2f, %.2f)" % [carte, bas, haut, _joueur.global_position.y])
	var corps := await _un_corps(Vector3(0.0, 0.0, 1.5))
	await _regarder_en_jeu(corps)
	await _clic_bref(_a_l_ecran(corps.global_position + Vector3.UP * 0.4))
	_verifier(corps.butin.is_empty(), "%s : le clic droit bref sur un corps le fouille" % carte)


# --- « Je ne peux plus marcher sur le sol, je vole tout le temps » --------------

# Sur la carte d'essai, les îles ne sortent qu'à la mort de Cethiel. Ouvertes : sur une île
# fermée, un vol finit foudroyé.
func _sortir_les_iles() -> void:
	var iles := get_first_node_in_group("iles_volantes")
	iles.faire_surgir()
	while not iles.presentes:
		await physics_frame
	var evenement := _carte.find_child("EvenementManche", true, false)
	evenement.set_process(false)
	evenement._presenter("iles", true)
	iles.get_node("Gardiens").veiller(false)
	await _physique(5)


func _tester_sur_l_ile() -> void:
	await _sortir_les_iles()
	await _placer_le_joueur(SUR_L_ILE + Vector3.UP * 0.3)
	await _physique(40)
	var sol := _joueur.global_position.y
	_verifier(_joueur.is_on_floor() and absf(sol - SUR_L_ILE.y) < 1.0, "témoin : debout sur l'île (%s)" % _joueur.global_position)
	_touche(KEY_SPACE)
	Input.action_press("sauter")
	await _physique(6)
	Input.action_release("sauter")
	await _physique(90)
	_verifier(not _vol.actif() and _joueur.is_on_floor(), "sur l'île, Espace bref : un saut, et il retombe dessus")
	await _marcher("après le saut")
	await _placer_le_joueur(SUR_L_ILE + Vector3.UP * 0.3)
	_notees.clear()
	await _s_envoler()
	Input.action_press("sauter")
	await _physique(20)
	Input.action_release("sauter")
	_verifier(_vol.etat == _vol.Etat.VOL and _joueur.global_position.y > sol + 5.0, "Espace tenu : il s'envole au-dessus de l'île")
	for touche: String in ["descendre", "marcher"]:
		Input.action_press(touche)
		await _physique(90)
		Input.action_release(touche)
		await _physique(10)
		_verifier(not _vol.actif() and _joueur.is_on_floor() and absf(_joueur.global_position.y - sol) < 0.6 and _arme() == OBJET,
			"« %s » : il se pose sur l'île, sans la traverser (%.2f pour %.2f)" % [touche, _joueur.global_position.y, sol])
		await _marcher("posé avec « %s »" % touche)
		await _placer_le_joueur(SUR_L_ILE + Vector3.UP * 0.3)
		if touche == "descendre":
			await _s_envoler()
			await _placer_le_joueur(SUR_L_ILE + Vector3.UP * 12.0)
	_verifier(_notees.size() == 4 and _notees[0].contains("envol en ") and _notees[1].contains("posé en ")
		and _notees[3].contains("posé en "), "le journal le raconte : %s" % [_notees])
	# Au plus vite, un pas saute par-dessus l'épaisseur de l'île.
	await _s_envoler()
	await _placer_le_joueur(SUR_L_ILE + Vector3.UP * 60.0)
	_vol.vitesse = float(_reglages_vol()["vitesse_vol_max"])
	Input.action_press("descendre")
	await _physique(30)
	Input.action_release("descendre")
	_vol.vitesse = 20.0
	_verifier(not _vol.actif() and absf(_joueur.global_position.y - sol) < 0.6, "à 400 m/s aussi (%.2f)" % _joueur.global_position.y)


func _marcher(quand: String) -> void:
	var ici := _joueur.global_position
	Input.action_press("avancer")
	await _physique(15)
	var au_sol := _joueur.is_on_floor()
	Input.action_release("avancer")
	await _physique(2)
	_verifier(_joueur.global_position.distance_to(ici) > 1.0 and au_sol, "%s : il marche sur l'île" % quand)


# --- « Je ne peux plus fouiller » ----------------------------------------------

func _tester_fouille() -> void:
	await _placer_le_joueur(ICI)
	var devant := await _un_corps(Vector3(0.0, 0.0, 1.5))
	await _regarder_en_jeu(devant)
	_notees.clear()
	await _clic_bref(root.get_visible_rect().get_center())
	_verifier(devant.butin.is_empty() and not _vue.est_ouverte() and not paused, "clic droit bref, un corps devant soi : fouillé")
	_verifier(_notees.size() == 1 and _notees[0].contains("clic droit bref"), "une ligne au journal, sans visée : %s" % [_notees])
	# Derrière soi : aucun curseur ne peut l'atteindre.
	var derriere := await _un_corps(Vector3(0.0, 0.0, 3.0))
	await _regarder_en_jeu(derriere)
	_joueur.camera_rig.rotation.y += PI
	_joueur.camera_rig.aligner_le_heros()
	await _physique(5)
	await _clic_bref(root.get_visible_rect().get_center())
	_verifier(derriere.butin.is_empty(), "un corps à portée derrière soi : fouillé aussi")
	var loin := await _un_corps(Vector3(0.0, 0.0, 12.0))
	await _regarder_en_jeu(loin)
	await _clic_bref(root.get_visible_rect().get_center())
	_verifier(not loin.butin.is_empty(), "un corps trop loin : rien n'est pris")
	var garde := await _un_corps(Vector3(0.0, 0.0, 1.5))
	await _regarder_en_jeu(garde)
	await _tenir_le_droit()
	_verifier(_vue.est_ouverte() and paused, "clic droit tenu : on vise")
	await _lacher()
	_verifier(not garde.butin.is_empty() and not paused, "viser ne fouille pas")
	var f := InputEventKey.new()
	f.keycode = KEY_F
	f.physical_keycode = KEY_F
	f.pressed = true
	root.push_input(f)
	await _images()
	_verifier(garde.butin.is_empty(), "F fouille aussi")
	for corps: Node3D in [devant, derriere, loin, garde]:
		corps.queue_free()


# Un squelette de la carte, mort, avec une épée sur lui, à [param ecart] du héros.
func _un_corps(ecart: Vector3) -> Node3D:
	var corps: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	corps.id_pnj = "squelette_guerrier"
	_carte.add_child(corps)
	corps.global_position = _joueur.global_position + ecart
	await _physique(3)
	corps.subir_degats(100000)
	await _physique(3)
	corps.global_position = _joueur.global_position + ecart
	corps.autres_butins = []
	corps.butin = {"id": "epee", "rarete": "rare", "quantite": 1}
	return corps


# L'appui dure trois images, bien moins que « attente_visee ».
func _clic_bref(ou: Vector2) -> void:
	_droit(true, ou)
	await _images(3)
	_droit(false, ou)
	await _images(4)


# --- Ce que coûte une ouverture ------------------------------------------------

func _tester_ouverture() -> void:
	await _placer_le_joueur(ICI)
	for essai in 4:
		_droit(true)
		var debut := Time.get_ticks_usec()
		_vue.ouvrir()
		print("        ouverture %d : %.1f ms, %d dessins" % [essai + 1, (Time.get_ticks_usec() - debut) / 1000.0, _vue._decor.size()])
		await _lacher()
