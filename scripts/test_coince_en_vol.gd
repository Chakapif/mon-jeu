extends "res://scripts/test_retour_au_sol.gd"
## Après un vol de combat, on ne reste pas coincé au bord d'une île (issue 123) : l'aide
## l'en écarte, ses touches l'y ramènent, et rien ne finissait la descente. Le retour
## automatique prend alors la main. Et il ne coupe rien d'autre : ni le vol de combat, ni
## le combat, ni une descente ordinaire.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coince_en_vol.gd
## Vraie carte d'essai, vraie manche 10, vrai tremplin du sommet : les outils sont ceux
## de test_retour_au_sol.gd. Code de sortie 1 si un test échoue.
##
## En deux fichiers, pour tenir dans la limite de temps : ici les vols, les réglages, la
## carte de jeu, et les descentes du lac, de la plaine et de la première île ;
## test_coince_en_vol_iles.gd joue celles des îles hautes.

const TOUCHES := ["avancer", "pas_droite", "reculer", "pas_gauche"]
## En vol de combat, une touche change toutes les 0,4 s : il tourne en rond sur 4 m.
const IMAGES_PAR_TOUCHE := 24
## En descente, il corrige toutes les 0,2 s pour rejoindre le centre de l'île.
const IMAGES_PAR_CORRECTION := 12
## Images entre deux mesures de ce qu'il avance dans le sens de sa touche.
const IMAGES_PAR_MESURE := 15
const SANS_FIN_S := 20.0  # retenu autant : cette descente ne finirait pas d'elle-même

var _journal: Node
var _vol: Node3D
var _iles: Node3D


func _verifier(vrai: bool, quoi: String) -> void:
	print(("[OK]    " if vrai else "[ECHEC] ") + quoi)
	if vrai:
		_reussis += 1
	else:
		_echecs += 1


func _tout() -> void:
	await _preparer()

	print("\n-- Premier vol : le dragon est vivant --")
	await _jusqu_au_combat("premier vol")
	await _tuer_et_decoller("premier vol")
	await _tester_vol_de_combat()
	await _tester_insistance("premier vol", true)
	var combat_repris := func() -> bool:
		return _ev.memoire.etat.get("phase") == "combat" and not _ev._en_cours and _ev._corps_du_boss().est_vivant()
	_verifier(await _attendre(combat_repris, 1500), "le combat continue : le boss est relevé")

	print("\n-- Dernier vol : le dragon meurt en l'air --")
	await _tuer_et_decoller("dernier vol")
	await _tuer_le_dragon()
	await _tester_insistance("dernier vol", false)
	await _attendre_la_victoire()

	print("\n-- Descentes ordinaires --")
	await _tester_descentes_ordinaires({"le lac": Vector3(100.0, 16.0, -105.0),
		"le ras du lac": Vector3(100.0, 4.0, -105.0), "la plaine": Vector3(30.0, 16.0, -30.0)}
		.merged(_au_dessus_des_iles([0])))

	print("\n-- Réglages --")
	_vol.definir_point_de_chute(null)
	var jamais := await _insister_au_dessus(3, {"retenu_max_s": 0.0}, 30.0)
	_verifier(jamais["duree"] >= 30.0 and jamais["ramene_a"] < 0.0 and _vol.actif(),
		"« retenu_max_s » à 0, comme avant : il insiste, et il est encore en l'air après %.0f s" % jamais["duree"])
	_vol.arreter()
	var sans := await _insister_au_dessus(3, {"retenu_max_s": 2.0})
	_verifier(sans["ramene_a"] > 1.9 and sans["ramene_a"] < 2.1 and sans["terre"],
		"« retenu_max_s » à 2, sans boss où revenir : ramené après %.1f s, sur la terre la plus proche" % sans["ramene_a"])

	_verifier_sans_foudre()

	print("\n-- Carte de jeu --")
	await _ouvrir_la_carte_de_jeu()
	var jeu := await _insister_au_dessus(3, {})
	_verifier(jeu["terre"] and jeu["ramene_a"] > 4.9 and jeu["message"] == "Impossible de se poser ici",
		"ramené après %.1f s, et le message s'affiche : « %s »" % [jeu["ramene_a"], jeu["message"]])
	_finir()


func _preparer() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	root.get_node("Debug")._modules["log"] = _journal
	await _ouvrir_la_carte()
	_vol = _joueur().get_node("VolPlane")
	_iles = _carte.get_node("Essais/IlesVolantes")


func _finir() -> void:
	print("\n%d réussis, %d échecs" % [_reussis, _echecs])
	var fichier: String = _journal._chemin_fichier
	root.get_node("Debug")._modules.clear()
	_journal.free()
	DirAccess.remove_absolute(fichier)
	DirAccess.remove_absolute(FICHIER)
	quit(1 if _echecs > 0 else 0)


func _tuer_le_dragon() -> void:
	_combat_dragon()._vols = 2  # comme après deux vols
	await _attendre(func(): return false, 240)
	_combat_dragon().cible.subir_degats(100000)
	_verifier(await _attendre(func(): return "dragon_volant" in _ev.memoire.etat.get("morts", [])), "le dragon meurt en vol")


func _attendre_la_victoire() -> void:
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 600), "la victoire est comptée")


func _verifier_sans_foudre() -> void:
	_verifier(_lignes("foudroyé").is_empty(), "la foudre des îles n'est tombée à aucun moment")


## Dix secondes au ras de l'île du sommet, à tourner en rond : le vol de combat les donne
## toutes, et elles ne comptent pas comme de l'attente.
func _tester_vol_de_combat() -> void:
	Input.action_press("descendre")
	await _attendre(func(): return _joueur().global_position.y < _iles.to_global(_iles.centre(6)).y + 2.5, 300)
	Input.action_release("descendre")
	var duree := float(_vol.reglages["duree_combat"])
	var images := roundi((duree - _vol.temps_restant()) * 60.0)
	while _vol.en_vol_de_combat() and images < 900:
		root.get_node("Joueur").personnage.invulnerable = true
		if images % IMAGES_PAR_TOUCHE == 0:
			_tenir(TOUCHES[images / IMAGES_PAR_TOUCHE % TOUCHES.size()])
		await physics_frame
		images += 1
	_lacher()
	_verifier(absf(images / 60.0 - duree) < 0.2 and _vol.etat == _vol.Etat.RETOUR and _vol._retenu < 0.1,
		"au ras de l'île en vol de combat : il garde ses %.0f s entières (%.1f s)" % [duree, images / 60.0])


## La descente commence au-dessus de l'île du sommet, et il insiste pour s'y poser : ce
## que faisait le robot de l'issue 123.
func _tester_insistance(quoi: String, dragon_vivant: bool) -> void:
	_verifier(await _attendre(func(): return _vol.etat == _vol.Etat.RETOUR, 900), quoi + " : la descente commence")
	var fait := await _insister(6)
	_verifier(fait["duree"] < 25.0 and fait["terre"], "%s : il insiste, et il est à terre en %.1f s, en %s" % [
		quoi, fait["duree"], _joueur().global_position.snappedf(0.1)])
	var limite := float(_vol.reglages.get("retenu_max_s", 0.0))
	_verifier(absf(fait["ramene_a"] - limite) < 0.1, "%s : retenu %.1f s, puis ramené" % [quoi, fait["ramene_a"]])
	_verifier(fait["message"] != _vol.reglages["retenu_message"], "%s : la carte d'essai n'en dit rien à l'écran" % quoi)
	_verifier(fait["attaques"], "%s : les attaques restent permises jusqu'au sol" % quoi)
	if dragon_vivant:
		_verifier(fait["dragon"], "%s : le dragon reste à combattre jusqu'au sol" % quoi)
	var lignes := _lignes("retour automatique au sol")
	_verifier(not lignes.is_empty() and "[vol] retenu " in lignes[-1], "%s : le fichier de partie le dit : %s" % [quoi, lignes.slice(-1)])


## Mène la descente en cours jusqu'au sol, en cherchant sans cesse à se poser sur cette
## île : toujours la touche qui mène vers son centre. Ce qu'on a vu : durée, secondes
## retenu avant le retour (-1 : jamais ramené), message, attaques et dragon disponibles à
## chaque image, posé à terre et pas sur une île.
func _insister(ile: int, limite_s := 95.0) -> Dictionary:
	var fait := {"duree": 0.0, "ramene_a": -1.0, "message": "", "attaques": true, "dragon": true, "terre": false}
	var images := 0
	while _vol.actif() and images < limite_s * 60.0:
		root.get_node("Joueur").personnage.invulnerable = true
		if images % IMAGES_PAR_CORRECTION == 0:
			_tenir(_touche_vers(_iles.to_global(_iles.centre(ile))))
		await physics_frame
		images += 1
		if not _vol.actif():
			break
		fait["attaques"] = fait["attaques"] and _vol.attaques_permises()
		var dragon = _combat_dragon().cible if _combat_dragon() != null else null
		fait["dragon"] = fait["dragon"] and is_instance_valid(dragon) and dragon.touchable
		if fait["ramene_a"] < 0.0 and _vol.get("_ramene") == true:
			fait["ramene_a"] = _vol._retenu
			await process_frame
			fait["message"] = _message()
	_lacher()
	fait["duree"] = images / 60.0
	if _vol.actif():
		return fait
	await _attendre(func(): return _joueur().is_on_floor(), 120)
	fait["terre"] = _joueur().is_on_floor() and _vol._surface_sous(_joueur().global_position)["terre"]
	return fait


func _message() -> String:
	var etiquette: Label = _joueur().get_node("Ciblage")._cadre.etiquette_message
	return etiquette.text if etiquette.visible else ""


# Il n'y a pas d'îles sur cette carte : le test y pose celles de la carte d'essai.
func _ouvrir_la_carte_de_jeu() -> void:
	await _fermer(_carte)
	_carte = load("res://scenes/main.tscn").instantiate()
	root.add_child(_carte)
	current_scene = _carte
	await _attendre(func(): return false, 30)
	_vol = _joueur().get_node("VolPlane")
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_carte.add_child(_iles)
	await _attendre(func(): return _iles.presentes, 600)


func _insister_au_dessus(ile: int, propres: Dictionary, limite_s := 95.0) -> Dictionary:
	await _partir_de(_iles.to_global(_iles.centre(ile)) + Vector3.UP * 12.0, propres)
	return await _insister(ile, limite_s)


## Des descentes depuis chacun de ces départs, sans toucher puis en tenant chaque
## direction. Sans limite, pour voir qui serait ramené, et pourquoi. Jamais à tort :
## jamais sans toucher, ni qui avançait dans le sens de sa touche et se serait posé seul.
func _tester_descentes_ordinaires(departs: Dictionary) -> void:
	var limite := float(_vol.reglages["retenu_max_s"])
	var total := 0
	for nom in departs:
		var ramenees: Array[String] = []
		var mal: Array[String] = []
		for touche in ["", "retour"] + TOUCHES:
			_vol.definir_point_de_chute(Vector3(30.0, 0.5, -20.0) if touche == "retour" else null)
			await _partir_de(departs[nom], {"retenu_max_s": 0.0})
			var fait := await _descendre(touche if touche in TOUCHES else "", limite)
			if fait["retenu"] >= limite:
				total += 1
				ramenees.append("%s (bloqué %.1f s, puis %s en %s)" % [touche, fait["bloque"],
					"posé" if fait["pose"] else "toujours en l'air", fait["ou"]])
				if not touche in TOUCHES or fait["pose"] and fait["bloque"] < limite / 2.0:
					mal.append(touche)
			elif not fait["terre"]:
				mal.append(touche)
		_verifier(mal.is_empty(), "depuis %s : six descentes, ramenées après %.0f s : %s%s" % [nom, limite,
			", ".join(ramenees) if not ramenees.is_empty() else "aucune", "" if mal.is_empty() else ", À TORT : %s" % [mal]])
	print("MESURE descentes ramenées : %d sur %d" % [total, departs.size() * 6])


# Un départ 16 m au-dessus de chacune de ces îles (rangs), une fois qu'elles sont montées.
func _au_dessus_des_iles(rangs: Array) -> Dictionary:
	var departs := {}
	for i: int in rangs:
		departs["l'île %d" % (i + 1)] = _iles.to_global(_iles.centre(i)) + Vector3.UP * 16.0
	return departs


## Cette touche tenue jusqu'au sol, ou jusqu'à être retenu sans fin. « bloque » :
## pendant les [param limite] premières secondes retenu, celles où il n'avançait pas dans
## le sens de la touche (moins de la moitié de l'allure).
func _descendre(touche: String, limite: float) -> Dictionary:
	if touche != "":
		_tenir(touche)
	var fait := {"retenu": 0.0, "bloque": 0.0, "pose": false, "terre": false, "ou": Vector3.ZERO}
	var allure := float(_vol.reglages["vitesse_descente"])
	var ici: Vector3 = _joueur().global_position
	var avant := 0.0
	var images := 0
	while _vol.actif() and _vol._retenu < SANS_FIN_S and images < 5000:
		root.get_node("Joueur").personnage.invulnerable = true
		await physics_frame
		images += 1
		if images % IMAGES_PAR_MESURE == 0:
			var la: Vector3 = _joueur().global_position
			var avance: float = (la - ici).dot(_joueur().direction_demandee()) * 60.0 / IMAGES_PAR_MESURE
			if avance < allure / 2.0 and avant < limite:
				fait["bloque"] += _vol._retenu - avant
			ici = la
			avant = _vol._retenu
	_lacher()
	fait["retenu"] = _vol._retenu
	fait["ou"] = _joueur().global_position.snappedf(1.0)
	fait["pose"] = not _vol.actif()
	if _vol.actif():
		_vol.arreter()
		return fait
	await _attendre(func(): return _joueur().is_on_floor(), 120)
	fait["terre"] = _vol._surface_sous(_joueur().global_position)["terre"]
	return fait


# Une descente de combat commence ici, tout de suite.
func _partir_de(ou: Vector3, propres: Dictionary) -> void:
	_joueur().global_position = ou
	_joueur().velocity = Vector3.ZERO
	_vol.decoller({"vitesse_montee": 0.0, "hauteur_saut": 0.1, "duree_combat": 0.1}.merged(propres), true)
	await _attendre(func(): return _vol.etat == _vol.Etat.RETOUR, 120)


func _tenir(touche: String) -> void:
	_lacher()
	Input.action_press(touche)


# La touche qui le rapproche le plus de ce point.
func _touche_vers(but: Vector3) -> String:
	var vers := (but - _joueur().global_position) * Vector3(1.0, 0.0, 1.0)
	var devant: Vector3 = _joueur().devant()
	var droite := devant.cross(Vector3.UP)
	var sens := [devant, droite, -devant, -droite]  # dans l'ordre de TOUCHES
	var meilleure := 0
	for i in sens.size():
		if sens[i].dot(vers) > sens[meilleure].dot(vers):
			meilleure = i
	return TOUCHES[meilleure]


func _lacher() -> void:
	for touche in TOUCHES:
		Input.action_release(touche)


func _lignes(texte: String) -> Array:
	return Array(FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)).filter(
		func(ligne: String) -> bool: return texte in ligne)
