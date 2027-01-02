extends "res://scripts/test_metiers.gd"
## =============================================================================
## test_depecer.gd — L'invite « dépecer » et le clic droit disent la même chose
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_depecer.gd
## Chaque genre d'ennemi, tué à l'arme, au sort et par /kill : l'invite s'affiche si,
## et seulement si, un clic droit bref à sa place fait dépecer. Seule une bête le propose :
## ni un mort, ni la pierre, ni un corps disparu ; un clic sans effet écrit pourquoi au journal.

const CommandeKill := preload("res://scripts/commande_kill.gd")
const FACONS := {"arme": "auto_attaque", "sort": "boule_de_feu", "/kill": "/kill"}
const CHEMIN_DEPECER := "user://test_depecer.json"


func _lancer() -> void:
	await process_frame
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _recues.append(ligne))
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN_DEPECER, CHEMIN_DEPECER + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN_DEPECER
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	for ennemi in get_nodes_in_group("ennemis"):  # loin des essais
		ennemi.remove_from_group("ennemis")
	await _place()
	print("\n-- Chaque genre, trois façons de mourir --")
	for id: String in _les_ennemis():
		for facon: String in FACONS:
			await _essayer(id, facon)
	await _tester_un_corps_parti()
	await _tester_le_journal()
	auto.actif = false
	auto._automatique = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Tous les ennemis des fiches, boss et gardiens de lieu compris ; pas le mannequin.
func _les_ennemis() -> Array:
	var fiches = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/pnjs.json"))
	var liste: Array = fiches if fiches is Array else fiches.get("pnjs", [])
	# Le fantôme du héros et ton ombre naissent d'un héros (fantome_combat.gd), Garm de sa chaîne
	# (test_essai_garm.gd) : pas seuls ici. Le clic de leur corps passe par le même dialogue.gd.
	return liste.filter(_a_essayer).map(func(p: Dictionary) -> String: return str(p["id"]))


func _a_essayer(p) -> bool:
	return p is Dictionary and str(p.get("famille", "")) not in ["", "mannequin", "fantome"] and p["id"] != "garm"


# Une bête (« animaux » de metiers.json), et pas de pierre.
func _peau_attendue(id: String) -> bool:
	var pierre: Dictionary = Metiers.reglages("equarrisseur")["sans_peau"]
	var betes: Dictionary = Metiers.reglages("equarrisseur")["animaux"]
	var famille := str(Catalogue.obtenir_pnj(id).get("famille", ""))
	return id not in pierre["id"] and famille not in pierre["familles"] and (id in betes["id"] or famille in betes["familles"])


func _tuer(ennemi: Node3D, facon: String) -> void:
	root.get_node("Debug").annoncer_coup(FACONS[facon])
	if facon == "/kill":
		CommandeKill.achever(ennemi)
		return
	for reglage: String in ["coup_subi", "plancher", "touchable", "facteur", "par_coup"]:
		if reglage in ennemi:  # ce que /kill lève aussi : la roche, la chaîne, le plancher
			ennemi.set(reglage, {"coup_subi": Callable(), "plancher": 0, "touchable": true,
				"facteur": 1.0, "par_coup": false}[reglage])
	CoupDonne.porter(ennemi, 10000000)
	if ennemi.est_vivant():
		CommandeKill.achever(ennemi)


func _invite(corps: Node3D) -> Label3D:
	var invite := corps.get_node_or_null("SigneDepecage/Invite") as Label3D
	return invite if invite != null and invite.is_visible_in_tree() and "dépecer" in invite.text else null


# Un vrai clic droit bref, comme la souris : appuyé puis lâché au même point.
func _clic_droit(point: Vector2) -> void:
	var dialogue: Node = _scene.get_node("Dialogue")
	for appuye: bool in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = point
		dialogue._unhandled_input(clic)


func _point_de(corps: Node3D) -> Vector2:
	var camera := root.get_camera_3d()
	var invite := _invite(corps)
	var ou: Vector3 = invite.global_position if invite != null else corps.global_position + Vector3.UP
	return camera.unproject_position(ou)


# Fouillé, comme en jeu : le signe « fouiller » s'en va avec son butin, os d'un mort compris.
func _vider(corps: Node3D) -> void:
	if not corps.butin.is_empty():
		_scene.get_node("ButinJoueur").fouiller(corps)
	corps.butin = {}
	if corps.get("autres_butins") is Array:
		corps.autres_butins = []
	if corps.has_node("SigneButin"):
		corps.get_node("SigneButin").free()


func _essayer(id: String, facon: String) -> void:
	_sac.vider()  # de la place pour son butin, puis pour les os
	var ennemi := _ennemi(id)
	ennemi.global_position = _joueur.global_position + _devant_le_heros() * (1.6 + float(ennemi.get("rayon_corps") if ennemi.get("rayon_corps") != null else 0.0))
	await _images(2)
	_tuer(ennemi, facon)
	_vider(ennemi)
	await _secondes(0.5)
	_viser(ennemi)
	await _images(1)
	var invite := _invite(ennemi) != null
	var point := _point_de(ennemi)
	var sous: Node3D = _scene.get_node("Dialogue").personnage_sous(point)
	var butin: Node = _scene.get_node("ButinJoueur")
	var etat := "pourquoi « %s », proposé %s, au travail %s, vise %d, sous %s, héros %d pv à %.1f m, signe « %s »" % [
		_equarrisseur.pourquoi_pas(ennemi), _equarrisseur.propose() == ennemi, _equarrisseur.au_travail(),
		butin.premier_sous(point), sous.name if sous != null else "rien", _donnees.personnage.obtenir_pv(),
		ennemi.distance_bord(_joueur.global_position),
		ennemi.get_node("SigneDepecage/Invite").text if ennemi.has_node("SigneDepecage/Invite") else "-"]
	var signe := ennemi.has_node("SigneDepecage")  # le couteau au travail l'ôte
	_recues.clear()
	_clic_droit(point)
	var marche: bool = _equarrisseur.au_travail() or _equarrisseur._choix != null
	var attendu := _peau_attendue(id)
	var ok: bool = not ennemi.est_vivant() and invite == marche and invite == attendu and sous != ennemi \
		and not ennemi.has_node("SigneButin") and signe == attendu
	_verifier(ok, "%s, %s : invite %s, clic %s%s" % [id, facon, "oui" if invite else "non", "dépèce" if marche else "rien",
			"" if ok else " (%s ; journal : %s)" % [etat, " | ".join(_recues)]])
	_equarrisseur.interrompre("essai")
	_equarrisseur.fermer_le_choix("essai")
	ennemi.free()
	await _images(2)


func _tester_un_corps_parti() -> void:
	print("\n-- Un corps qui a disparu --")
	_sac.vider()
	var bete := _ennemi("gardien_yeti")
	await _images(2)
	_tuer(bete, "arme")
	_vider(bete)
	await _secondes(0.5)
	_verifier(_invite(bete) != null, "témoin : le yéti mort propose de le dépecer")
	bete.modele_racine.visible = false
	await _secondes(0.5)
	_viser(bete)
	_clic_droit(_point_de(bete))
	_verifier(not bete.has_node("SigneDepecage") and not _equarrisseur.au_travail(), "son corps ne se voit plus : ni invite, ni dépeçage")
	bete.free()
	var os := _ennemi("squelette_guerrier")
	await _images(2)
	_tuer(os, "arme")
	await _secondes(0.5)
	var avant := _sac.compter("os_long")
	_scene.get_node("ButinJoueur").fouiller(os)
	await _secondes(0.5)
	_viser(os)
	await _images(1)
	_verifier(not os.modele_racine.visible and _sac.compter("os_long") == avant + 4 and os.butin.is_empty(),
		"un squelette parti en éclats : ses os se ramassent en le fouillant (%d)" % (_sac.compter("os_long") - avant))
	_verifier(_invite(os) == null and not os.has_node("SigneButin") and not os.has_node("SigneDepecage"), "vidé : ni losange, ni invite")
	_clic_droit(_point_de(os))
	_verifier(not _equarrisseur.au_travail(), "et le clic ne le dépèce pas")
	os.free()
	await _images(2)


func _tester_le_journal() -> void:
	print("\n-- Un clic sans effet --")
	_sac.vider()
	var bete := _ennemi("gardien_yeti")
	await _images(2)
	_tuer(bete, "sort")
	_vider(bete)
	await _secondes(0.5)
	_viser(bete)
	await _images(1)
	var point := _point_de(bete)
	_verifier(_invite(bete) != null, "témoin : le yéti mort propose de le dépecer")
	bete.global_position += _devant_le_heros() * 12.0  # l'invite est encore là pour cette image
	_recues.clear()
	_clic_droit(point)
	var ligne := _trace("[metier] clic droit sans dépeçage")
	_verifier(not _equarrisseur.au_travail() and "gardien_yeti" in ligne and "trop loin" in ligne,
		"le journal dit pourquoi : %s" % ligne)
	bete.free()
	await _images(2)
