extends SceneTree
## Tests headless : la mort qui coûte les niveaux et l'équipement, sans recharger
## la carte (deux interrupteurs éteints partout, à allumer dans F1).
##   godot --headless --fixed-fps 60 --path . --script res://scripts/test_niveaux_a_la_mort.gd

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 10:
		await physics_frame


# Six pièces dont quatre portées, et trois dans le sac avec les deux autres.
func _equiper_tout(joueur: Node) -> void:
	for id_objet in ["epee", "ecu", "casque", "cuirasse", "hache", "hache", "epee"]:
		joueur.inventaire.ajouter(id_objet, 1)
	joueur.equiper("arme", "epee")
	joueur.equiper("bouclier", "ecu")
	joueur.equiper("casque", "casque")
	joueur.equiper("torse", "cuirasse")


func _mourir() -> void:
	root.get_node("Joueur").personnage.definir_pv(0)
	await _fin_de_la_mort()


# Avec la scène de la mort, le retour prend quelques secondes.
func _fin_de_la_mort() -> void:
	var retour: Node = get_first_node_in_group("retour_au_spawn")
	for i in 5:
		await process_frame
	for i in 1200:
		if not retour.en_cours():
			break
		await physics_frame
	for i in 5:
		await process_frame


func _lancer() -> void:
	var joueur: Node = root.get_node("Joueur")
	for carte in ["jeu", "essai"]:
		print("\n-- Carte %s --" % carte)
		joueur.reinitialiser()
		await _ouvrir(carte)
		if carte == "essai":
			Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
			Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
			Catalogue.forcer_systeme("niveaux_perdus_a_la_mort", true)
			Catalogue.forcer_systeme("equipement_perdu_a_la_mort", true)
		var p = joueur.personnage
		var neuf := [p.obtenir_niveau(), p.obtenir_pv_max(), p.obtenir_mana_max()]
		var combat: Node = current_scene.get_node("Player/CombatJoueur")
		var degats: int = combat.bonus_degats
		p.gagner_niveaux(4)
		p.ajouter_experience(3)
		joueur.inventaire.gagner_pieces(250)
		joueur.inventaire.ajouter("potion_vie", 2)
		_equiper_tout(joueur)
		var avec_arme: int = combat.bonus_degats
		var garde := [joueur.inventaire.pieces, joueur.inventaire.vers_dictionnaire(),
			p.equipement.vers_dictionnaire(), joueur.quetes.vers_dictionnaire()]
		var haut := [p.obtenir_niveau(), p.obtenir_pv_max()]
		# La carte de jeu ne donne plus de vie par niveau (niveaux.json).
		_verifier(haut[0] == 5 and (haut[1] > neuf[1]) == (carte == "essai") and avec_arme > degats,
			"monté au niveau 5 avec une arme")
		var remises: Array = []
		var noter := func(niveau: int) -> void:
			var retour: Node = get_first_node_in_group("retour_au_spawn")
			remises.append([niveau, retour._voile.color.a if retour._voile != null else -1.0])
		p.niveau_change.connect(noter)
		p.definir_pv(0)
		for i in 5:
			await process_frame
		if carte == "essai":
			_verifier(Catalogue.systeme_actif("mort_animee") and p.obtenir_niveau() == 5,
				"avant le noir : rien n'a changé")
		await _fin_de_la_mort()
		p.niveau_change.disconnect(noter)
		if carte == "essai":
			_verifier(remises.size() == 1 and remises[0][0] == 1 and remises[0][1] >= 0.99,
				"une seule remise au niveau 1, écran noir %s" % [remises])
		var apres := [joueur.inventaire.pieces, joueur.inventaire.vers_dictionnaire(),
			p.equipement.vers_dictionnaire(), joueur.quetes.vers_dictionnaire()]
		if carte == "jeu":
			_verifier(apres == garde, "carte de jeu : sac, or, équipement et quêtes gardés")
		else:
			var restes: Dictionary = garde[1].duplicate()
			for id_objet: String in restes.keys():
				var fiche := Catalogue.obtenir_objet(id_objet)
				if str(fiche.get("emplacement", "")) != "" and fiche["type"] != "outil":
					restes.erase(id_objet)
			_verifier(apres[0] == garde[0] and apres[3] == garde[3] and apres[1] == restes,
				"or, potions et quêtes gardés, sac vidé de l'équipement %s" % [apres[1]])
			_verifier(apres[2] == joueur.get_script().new().personnage.equipement.vers_dictionnaire(),
				"équipement de départ d'une nouvelle partie %s" % [apres[2]])
		_verifier(not paused and current_scene.get_node("Player").find_child("EcranFin", true, false) == null,
			"pas d'écran de fin")
		_verifier(p.est_vivant() and p.obtenir_pv() == p.obtenir_pv_max(), "revenu en pleine forme")
		if carte == "jeu":
			_verifier(p.obtenir_niveau() == 5 and p.obtenir_pv_max() == haut[1], "carte de jeu : niveau gardé")
			continue
		_verifier([p.obtenir_niveau(), p.obtenir_pv_max(), p.obtenir_mana_max()] == neuf
			and p.obtenir_experience() == 0, "niveau 1, expérience 0, vie et mana de départ %s" % [neuf])
		_verifier(combat.bonus_degats == degats and combat.reduction_armure() == 0.0,
			"statistiques sans équipement (dégâts %d, armure 0)" % combat.bonus_degats)
		var barre: Label = current_scene.find_child("EtiquetteNiveau", true, false)
		_verifier(barre.text == "Niveau 1", "barre d'expérience à jour (%s)" % barre.text)

		# Un gain arrivé dans l'image de la mort est perdu avec le reste.
		p.definir_pv(0)
		p.gagner_niveaux(1)
		await _fin_de_la_mort()
		_verifier(p.obtenir_niveau() == 1 and p.est_vivant(), "gain pendant la mort : niveau 1")
		p.gagner_niveaux(1)
		_verifier(p.obtenir_niveau() == 2, "gain après le retour : il compte, depuis 1")

		# Deux morts de suite, puis le jeu fermé pendant la seconde.
		_equiper_tout(joueur)
		await _mourir()
		await _mourir()
		_verifier(p.obtenir_niveau() == 1 and p.equipement.vers_dictionnaire().is_empty()
			and joueur.inventaire.compter("potion_vie") >= 2, "deux morts de suite : rien de plus perdu")
		p.gagner_niveaux(1)
		_equiper_tout(joueur)
		p.definir_pv(0)
		var retour: Node = get_first_node_in_group("retour_au_spawn")
		for i in 10:
			await physics_frame
		retour.terminer_maintenant()  # ce que fait la fermeture avant d'écrire
		_verifier(p.obtenir_niveau() == 1 and p.equipement.vers_dictionnaire().is_empty()
			and not joueur.inventaire.possede("epee"), "fermé avant le noir : rien n'est récupéré")
		p.gagner_niveaux(1)

		# Relu comme après avoir quitté sans mourir.
		var ecrit: Dictionary = joueur.vers_dictionnaire()
		joueur.reinitialiser()
		joueur.charger_dictionnaire(ecrit)
		_verifier(joueur.personnage.obtenir_niveau() == 2, "sans mourir, le niveau reste")

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
