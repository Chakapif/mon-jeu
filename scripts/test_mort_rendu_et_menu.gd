extends "res://scripts/test_mort_au_chateau.gd"
## =============================================================================
## test_mort_rendu_et_menu.gd — Le bois de l'étal revient, et une mort ne suit pas sur une autre carte
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_rendu_et_menu.gd
## Deux défauts trouvés à la relecture. L'étal rebâti pour la quête 10 : ses bûches reviennent après une mort,
## puisque l'étal brûle de nouveau. Mort sur la carte d'essai, retour au menu pendant la chute ou le noir :
## rien n'en reste quand on perd tout ensuite sur Jeanzantest, dans le même lancement. Code 1 si échec.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	await _l_etal_rebati()
	for moment: String in ["la chute", "le noir"]:
		await _le_menu_puis_jeanzantest(moment)
	_finir()


func _l_etal_rebati() -> void:
	print("\n-- L'étal rebâti, puis une mort --")
	await _amener("10", "etal")
	var marche := get_first_node_in_group("etals_pilles")
	_verifier(await _jusqu_a(func() -> bool: return marche.etals.values().any(func(e: Node) -> bool: return e.est_pille()), 20.0), "un étal brûle")
	var etal: Node = marche.etals.values().filter(func(e: Node) -> bool: return e.est_pille())[0]
	_joueur.inventaire.ajouter("buche", 20)
	var bois: int = _joueur.inventaire.compter("buche")
	AReparer.duree_forcee = 0.0
	var place: Node = etal.find_children("*", "Area3D", true, false).filter(func(n: Node) -> bool: return n.has_method("raison_du_refus"))[0]
	_poser(place.global_position + Vector3(0.0, 0.5, 2.0))
	get_first_node_in_group("horloge_du_monde").memoire["temps_s"] += 300.0  # arrêtée dans un essai : le feu ne finirait pas
	_verifier(await _jusqu_a(func() -> bool: return int(place.quoi["combien"].call()) > 0, 20.0), "le feu est éteint, il se rebâtit")
	place.clic_droit()
	await _secondes(0.5)
	var paye: int = bois - _joueur.inventaire.compter("buche")
	_verifier(paye > 0 and not etal.est_pille() and _etape() != "etal", "rebâti : %d bûches, puis « %s »" % [paye, _etape()])
	await _mourir()
	_verifier(_joueur.inventaire.compter("buche") == bois, "les bûches sont revenues : %d sur %d" % [_joueur.inventaire.compter("buche"), bois])
	await _mourir()
	_verifier(_joueur.inventaire.compter("buche") == bois, "une seule fois (%d)" % _joueur.inventaire.compter("buche"))


func _le_menu_puis_jeanzantest(moment: String) -> void:
	print("\n-- Mort, menu pendant %s, puis tout perdre sur Jeanzantest --" % moment)
	await _aller_sur("essai")
	_a_l_abri()
	await _amener("3", "tables")
	_heros().get_node("CombatJoueur").intouchable = false
	_joueur.personnage.definir_pv(0)
	await _secondes(0.3)
	if moment == "le noir":
		await _jusqu_a(func() -> bool: return get_first_node_in_group("ecran_mort") != null \
			and get_first_node_in_group("ecran_mort").get_node("Voile").color.a >= 0.9, 20.0)
	current_scene.get_node("MenuPause").changer_de_carte()
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 30.0)
	_verifier(_auto._a_relever.is_empty(), "au menu, rien ne reste de cette mort")
	await _aller_sur("jeanzantest")
	_verifier(_auto.tout_perdu() and not _auto.quete_refaite(), "Jeanzantest a sa règle")
	var manche: int = _auto.manche()
	_joueur.inventaire.gagner_pieces(777)
	_joueur.personnage.repit = false
	_auto.perdre_la_partie(_heros().global_position)
	_auto.recommencer()
	await _secondes(1.0)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.is_node_ready() and _heros() != null, AU_PLUS_S)
	_verifier(_auto.manche() == manche + 1, "la manche avance : %d puis %d" % [manche, _auto.manche()])
	_verifier(_joueur.inventaire.pieces < 777 and _auto.carte == "jeanzantest", "un héros neuf, sur Jeanzantest (%d pièces)" % _joueur.inventaire.pieces)


func _aller_sur(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 30.0)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] \
		and current_scene.is_node_ready() and _heros() != null, AU_PLUS_S)
	await _secondes(2.0)
	await _chemins_prets()
