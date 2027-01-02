extends "res://scripts/test_metiers.gd"
## =============================================================================
## test_depecage_animaux.gd — Un mort ne se dépèce pas ; le losange veut dire « butin »
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_depecage_animaux.gd
## Un mort laisse ses os dans son butin : on les ramasse en le fouillant, et son corps vidé
## ne propose plus rien. Seule une bête se dépèce, sous un autre signe que le losange.

const CommandeKill := preload("res://scripts/commande_kill.gd")
const CHEMIN_ESSAI := "user://test_depecage_animaux.json"


func _lancer() -> void:
	await process_frame
	_donnees = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _recues.append(ligne))
	var auto: Node = root.get_node("Sauvegarde")
	for fichier in [CHEMIN_ESSAI, CHEMIN_ESSAI + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	auto.chemin = CHEMIN_ESSAI
	auto.demarrer()
	await _ouvrir_scene()
	_trouver()
	for ennemi in get_nodes_in_group("ennemis"):  # loin des essais
		ennemi.remove_from_group("ennemis")
	_tester_la_liste()
	await _tester_un_mort()
	await _tester_les_parts()
	await _tester_ceux_qui_n_ont_pas_d_os()
	await _tester_une_bete()
	auto.actif = false
	auto._automatique = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Ce que le corps porte encore : [["piece", 25], ["os_long", 4]].
func _butins(corps: Node3D) -> Array:
	var tous: Array = ([] if corps.butin.is_empty() else [corps.butin]) + (corps.autres_butins if corps.get("autres_butins") is Array else [])
	return tous.map(func(b: Dictionary) -> Array: return [b["id"], int(b["quantite"])])


func _os_de(corps: Node3D) -> Array:
	return _butins(corps).filter(func(b: Array) -> bool: return b[0] in MATIERES)


# Tué pour de bon, même s'il a un plancher ou une chaîne (comme test_depecer.gd).
func _tuer(ennemi: Node3D, sort: String, etourdi := false) -> void:
	for reglage: String in ["coup_subi", "plancher", "touchable", "facteur", "par_coup"]:
		if reglage in ennemi:
			ennemi.set(reglage, {"coup_subi": Callable(), "plancher": 0, "touchable": true,
				"facteur": 1.0, "par_coup": false}[reglage])
	_achever(ennemi, sort, etourdi)
	if ennemi.est_vivant():
		CommandeKill.achever(ennemi)


func _pres_du_heros(id: String) -> Node3D:
	var ennemi := _ennemi(id)
	ennemi.global_position = _joueur.global_position + _devant_le_heros() * (1.6 + float(ennemi.get("rayon_corps") if ennemi.get("rayon_corps") != null else 0.0))
	return ennemi


func _invite_du_couteau(corps: Node3D) -> Label3D:
	var invite := corps.get_node_or_null("SigneDepecage/Invite") as Label3D
	return invite if invite != null and invite.is_visible_in_tree() else null


func _tester_la_liste() -> void:
	print("\n-- Qui est une bête --")
	var regle = Metiers.reglages("equarrisseur").get("animaux")
	_verifier(regle is Dictionary, "metiers.json dit qui est une bête (« animaux »)")
	if not regle is Dictionary or not _equarrisseur.has_method("est_un_animal"):
		_verifier(false, "l'équarrisseur sait reconnaître une bête")
		return
	var betes: Array = []
	var morts: Array = []
	for p in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/pnjs.json")):
		if p is Dictionary and str(p.get("famille", "")) != "":
			(betes if _equarrisseur.fiche_d_animal(p) else morts).append(str(p["id"]))
	print("  bêtes : %s" % [betes])
	print("  les autres : %s" % [morts])
	for id: String in ["elephant_guerre", "dragon_boss", "dragonnet", "garm"]:
		_verifier(id in betes, "%s est une bête" % id)
	for id: String in ["squelette_guerrier", "squelette_golem", "noye_gabier", "necromancien", "seigneur_draugr",
			"roi_du_tumulus", "garde_du_tumulus", "veille_de_l_eglise", "gobelin_voleur", "gardien_geant", "infernal"]:
		_verifier(id in morts, "%s n'est pas une bête" % id)
	# Le bouton « Y aller » de la liste « À tester » mène près d'une bête posée sur la carte.
	var lignes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/a_tester.json"))["listes"]["essai"]["lignes"]
	var la: Array = lignes.filter(func(l: Dictionary) -> bool: return l["id"] == "depecer")[0].get("lieu", [])
	var postes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/essai/elephants_guerre.json"))["postes"]
	_verifier(la.size() == 3 and postes.any(func(p: Dictionary) -> bool: return Vector2(p["x"] - la[0], p["z"] - la[2]).length() < 30.0),
		"« Y aller » mène près de l'éléphant (%s)" % [la])


func _tester_un_mort() -> void:
	print("\n-- Un mort : ses os sont dans son butin --")
	await _place()
	_sac.vider()
	var mort := _pres_du_heros("squelette_guerrier")
	await _images(2)
	_recues.clear()
	_tuer(mort, "auto_attaque")
	await _secondes(0.5)
	_verifier(_os_de(mort) == [["os_long", 4]], "tué à l'arme, il laisse quatre os longs dans son butin : %s" % [_butins(mort)])
	_verifier("4 os_long" in _trace("[metier] os laissés"), "au journal : %s" % _trace("[metier] os laissés"))
	_verifier(mort.has_node("SigneButin") and not mort.has_node("SigneDepecage"), "il reste du butin : le losange, et lui seul")
	_verifier(not _equarrisseur.a_depecer(mort), "un mort ne se dépèce pas")
	var tas: MultiMeshInstance3D = _equarrisseur._tas
	_verifier(not mort.modele_racine.visible and tas.visible and tas.multimesh.visible_instance_count >= 1,
		"parti en éclats, il reste un tas d'os tant qu'ils sont à prendre (%d)" % tas.multimesh.visible_instance_count)
	var butin: Node = _scene.get_node("ButinJoueur")
	_verifier(butin.fouiller(mort), "il se fouille")
	await _secondes(0.5)
	_verifier(_sac.compter("os_long") == 4, "fouillé : quatre os longs dans le sac (%d)" % _sac.compter("os_long"))
	_verifier("os_long" in _trace("[butin] ramassé : os_"), "au journal : %s" % _trace("[butin] ramassé : os_"))
	_verifier(mort.butin.is_empty() and not mort.has_node("SigneButin"), "plus de butin : plus de losange")
	_verifier(not mort.has_node("SigneDepecage") and _equarrisseur.propose() == null, "et rien d'autre : ni signe, ni invite")
	_verifier(not tas.visible or tas.multimesh.visible_instance_count == 0, "les os pris, le tas s'en va (%d)" % tas.multimesh.visible_instance_count)
	_viser(mort)
	var ou := root.get_camera_3d().unproject_position(mort.global_position + Vector3.UP * 0.5)
	_verifier(butin.premier_sous(ou) != butin.Vise.DEPOUILLE, "un clic droit sur lui n'est pas pour le couteau (%d)" % butin.premier_sous(ou))
	_clic_sur(mort)
	await _images(3)
	_verifier(not _equarrisseur.au_travail() and not _equarrisseur.depecer(mort), "le clic ne dépèce rien")
	_verifier("bête" in str(_equarrisseur.pourquoi_pas(mort)), "le journal saurait dire pourquoi : %s" % _equarrisseur.pourquoi_pas(mort))
	_verifier(_trace("[metier] dépecé ") == "", "aucune ligne « dépecé »")
	_verifier(_sac.compter("os_long") == 4, "rien de plus dans le sac")
	mort.free()


func _tester_les_parts() -> void:
	print("\n-- La dernière frappe décide de l'os laissé --")
	for cas: Array in [["boule_de_feu", false, "os_calcine", 2], ["foudre", false, "os_foudroye", 2],
			["coup_rapide", true, "crane_intact", 2], ["coup_rapide", false, "os_long", 4]]:
		await _place()
		var mort := _pres_du_heros("squelette_hache")
		await _images(2)
		_tuer(mort, cas[0], cas[1])
		await _secondes(0.4)
		_verifier(_os_de(mort) == [[cas[2], cas[3]]], "%s%s : %s" % [cas[0], " sur un étourdi" if cas[1] else "", _os_de(mort)])
		mort.free()
	await _place()
	var tombe := _pres_du_heros("squelette_guerrier")
	await _images(2)
	tombe.subir_degats(10000000)
	await _secondes(0.4)
	_verifier(_os_de(tombe) == [["os_long", 4]], "tombé sans le héros : quatre os longs (%s)" % [_os_de(tombe)])
	tombe.free()
	await _place()
	var gardien := _pres_du_heros("gardien_geant")
	await _images(2)
	_tuer(gardien, "coup_rapide")
	await _secondes(0.4)
	_verifier(_os_de(gardien) == [["moelle_noire", 1]], "un gardien qui n'est pas une bête laisse sa moelle noire : %s" % [_os_de(gardien)])
	_verifier(not _equarrisseur.a_depecer(gardien) and not gardien.has_node("SigneDepecage"), "et ne se dépèce pas")
	gardien.free()
	# Sans butin à lui : les os seuls, et le losange.
	await _place()
	var nu := _pres_du_heros("squelette_guerrier")
	await _images(2)
	nu.retenir_mort = true
	_tuer(nu, "coup_rapide")
	await _secondes(0.4)
	_verifier(_os_de(nu).is_empty() and not nu.has_node("SigneButin"), "une mort en sursis ne laisse rien encore (%s)" % [_butins(nu)])
	nu.achever()
	await _secondes(0.4)
	_verifier(_os_de(nu) == [["os_long", 4]] and nu.has_node("SigneButin"), "achevée, ses os sont là : %s" % [_butins(nu)])
	nu.free()


func _tester_ceux_qui_n_ont_pas_d_os() -> void:
	print("\n-- Ni os, ni couteau --")
	for id: String in ["mannequin", "infernal"]:
		await _place()
		var corps := _pres_du_heros(id)
		await _images(2)
		_tuer(corps, "coup_rapide")
		await _secondes(0.4)
		_verifier(_os_de(corps).is_empty(), "%s ne laisse pas d'os (%s)" % [id, _butins(corps)])
		if not corps.butin.is_empty():
			_scene.get_node("ButinJoueur").fouiller(corps)
		corps.butin = {}
		corps.autres_butins = []
		await _secondes(0.4)
		_verifier(not corps.has_node("SigneButin") and not corps.has_node("SigneDepecage") and not _equarrisseur.a_depecer(corps),
			"%s, vidé : aucun signe" % id)
		corps.free()


func _tester_une_bete() -> void:
	print("\n-- Une bête se dépèce, sous un autre signe --")
	for id: String in ["elephant_guerre", "gardien_yeti"]:
		await _place()
		_sac.vider()
		root.get_node("Sauvegarde").compte[Metiers.COMPTE] = {"equarrisseur": 0}
		var bete := _pres_du_heros(id)
		await _images(2)
		_recues.clear()
		_tuer(bete, "coup_rapide")
		await _secondes(0.5)
		_verifier(not bete.est_vivant() and _os_de(bete).is_empty(), "%s : aucun os dans son butin (%s)" % [id, _butins(bete)])
		_verifier(_trace("[metier] os laissés") == "", "rien au journal des os laissés")
		if not bete.butin.is_empty():
			_verifier(bete.has_node("SigneButin") and not bete.has_node("SigneDepecage"), "du butin d'abord : le losange seul")
			_verifier(not _equarrisseur.a_depecer(bete), "elle se fouille d'abord")
			while not bete.butin.is_empty() and _scene.get_node("ButinJoueur").fouiller(bete):
				pass
		bete.butin = {}
		await _secondes(0.5)
		_viser(bete)
		await _images(2)
		_verifier(not bete.has_node("SigneButin"), "vidée : plus de losange")
		var signe := bete.get_node_or_null("SigneDepecage") as Label3D
		_verifier(signe != null and signe.is_visible_in_tree(), "vidée : le signe du couteau")
		var invite := _invite_du_couteau(bete)
		_verifier(invite != null and "dépecer" in invite.text, "tout près, l'invite le dit : « %s »" % (invite.text if invite != null else ""))
		_verifier(_equarrisseur.a_depecer(bete) and _equarrisseur.propose() == bete, "elle se dépèce")
		_joueur.global_position -= _devant_le_heros() * 12.0
		await _secondes(0.5)
		signe = bete.get_node_or_null("SigneDepecage") as Label3D
		_verifier(signe != null and _invite_du_couteau(bete) == null, "de loin : le signe, sans l'invite")
		_joueur.global_position += _devant_le_heros() * 12.0
		await _secondes(0.5)
		var avant := _sac.compter("os_long")
		_verifier(_equarrisseur.depecer(bete), "le couteau travaille")
		await _attendre(_equarrisseur)
		if _equarrisseur._choix != null:
			_verifier(_question()[0] == ["os_long", 4], "la question de toujours : %s" % [_question()])
			await _repondre("os_long")
		_verifier(_sac.compter("os_long") == avant + 4, "quatre os longs de plus (%d)" % (_sac.compter("os_long") - avant))
		_verifier("gardé 4 os_long" in _trace("[metier] dépecé "), "au journal : %s" % _trace("[metier] dépecé "))
		await _secondes(0.4)
		_verifier(not bete.has_node("SigneDepecage") and not bete.has_node("SigneButin"), "dépecée : plus aucun signe")
		if is_instance_valid(bete):
			bete.free()
