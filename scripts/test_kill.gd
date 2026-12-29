extends "res://scripts/test_carte_vierge.gd"
## La commande /kill sur la vraie carte d'essai : la cible, tous les ennemis
## autour, une vague qui avance, puis le boss et le dragon volant de la vague 10.
## Lancer : godot --headless --fixed-fps 60 --path . -s res://scripts/test_kill.gd

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Mannequin := preload("res://scripts/mannequin.gd")


func _kill(cible: Node3D = null) -> String:
	get_first_node_in_group("ciblage").choisir(cible)
	var reponse := Commandes.executer("/kill")
	print("  /kill : ", reponse)
	return reponse


func _tout() -> void:
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	root.get_node("Joueur").vague = 0
	await _ouvrir_la_carte()
	await _la_vague()
	await _les_mannequins()
	await _l_infernal_qui_sort()
	await _le_boss_et_le_dragon()
	_sur_la_carte_de_jeu()
	print("%d réussis, %d échecs" % [_reussis, _echecs])
	quit(1 if _echecs > 0 else 0)


func _la_vague() -> void:
	var moi: Personnage = root.get_node("Joueur").personnage
	moi.invulnerable = true
	var vagues: Node = get_first_node_in_group("vagues")
	var ami: Node3D = get_first_node_in_group("pnj_amicaux")
	ami.global_position = _joueur().global_position + Vector3(2.0, 0.0, 0.0)
	var lointains := get_nodes_in_group("ennemis").filter(func(e):
		return e.est_vivant() and e.global_position.distance_to(_joueur().global_position) > 60.0)
	_verifier(not lointains.is_empty(), "des ennemis loin du joueur")
	Commandes.executer("/vague 1")
	_verifier(await _attendre(func(): return vagues.ennemis_vivants().size() == 3), "vague 1 : 3 squelettes")

	var vises: Array = vagues.ennemis_vivants()
	var experience := [moi.obtenir_niveau(), moi.obtenir_experience()]
	_verifier(_kill(vises[0]) == "1 ennemi tué", "avec une cible : la réponse")
	_verifier(not vises[0].est_vivant() and vises[1].est_vivant() and vises[2].est_vivant(), "avec une cible : elle seule meurt")
	_verifier(vises[0].etat == vises[0].Etat.MORT and vises[0].lecteur.current_animation != "", "elle joue sa mort")
	_verifier([moi.obtenir_niveau(), moi.obtenir_experience()] != experience, "sa mort rapporte de l'expérience")
	_verifier(vagues.restants() == 2, "le compteur de la vague a baissé")

	var pv := moi.obtenir_pv()
	_verifier(_kill().ends_with("ennemis tués") and vises.all(func(e): return not e.est_vivant()), "sans cible : tous ceux d'autour")
	_verifier(vagues.restants() == 0, "la vague est vide")
	_verifier(Commandes.executer("/kill") == "Aucun ennemi autour", "personne : la réponse le dit")
	_verifier(lointains.all(func(e): return e.est_vivant()), "les ennemis loin du joueur sont épargnés")
	_verifier(is_instance_valid(ami) and ami.is_inside_tree() and ami.visible and moi.obtenir_pv() == pv, "ni le PNJ amical, ni le joueur")
	_verifier(_ev._corps_du_boss().est_vivant(), "le boss qui n'est pas entré en scène est épargné")
	_verifier(await _attendre(func(): return vagues.numero == 2 and vagues.ennemis_vivants().size() > 0, 600), "la vague 2 arrive")
	Commandes.executer("/vague stop")
	_verifier("/kill : " in Commandes.executer("/aide combats") and Commandes.commencant_par("ki") == ["kill"], "dans /aide et la complétion")


func _les_mannequins() -> void:
	var mannequins := get_nodes_in_group("ennemis").filter(func(e): return e is Mannequin)
	_verifier(not mannequins.is_empty(), "des mannequins sur la carte")
	if mannequins.is_empty():
		return
	_joueur().global_position = mannequins[0].global_position + Vector3(2.0, 0.5, 0.0)
	await _images(5)
	_kill()
	_verifier(Commandes.executer("/kill") == "Aucun ennemi autour", "les mannequins ne comptent pas")
	_verifier(_kill(mannequins[0]).begins_with("Ne peut pas mourir maintenant"), "mannequin pris pour cible : dit qu'il ne meurt pas")
	_au_loin()
	await _images(5)


# Intouchable tant qu'il sort du cratère : la réponse le dit, et le même /kill marche ensuite.
func _l_infernal_qui_sort() -> void:
	var infernal: Node3D = load("res://scenes/infernal.tscn").instantiate()
	infernal.position = _joueur().global_position + Vector3(6.0, 0.0, 0.0)
	current_scene.add_child(infernal)
	infernal.sortir()
	await _images(5)
	_verifier(_kill(infernal) == "Ne peut pas mourir maintenant : Infernal (il sort encore de terre, à refaire dans %d s)" % ceili(infernal._sort)
			and infernal.est_vivant(), "infernal qui sort de terre : la réponse dit pourquoi et quand recommencer")
	_verifier(await _attendre(func(): return infernal.est_sorti()), "il est sorti")
	_verifier(_kill(infernal) == "1 ennemi tué", "sorti, il meurt")
	infernal.queue_free()
	await _images(2)


func _phase() -> String:
	return _ev.memoire.etat.get("phase", "combat")


func _le_boss_et_le_dragon() -> void:
	# Pendant la scène du sorcier : rien ne doit la couper.
	Commandes.executer("/vague 10")
	await _attendre(func(): return _ev.est_la_manche())
	_immortel = true
	await _images(10)
	_verifier(await _poser_au_lac(_ev), "une place au bord du lac")
	_verifier(await _attendre(func(): return _ev.scene_en_cours()), "la scène commence")
	_verifier(_kill(_ev._corps_du_boss()).begins_with("Ne peut pas mourir") and _ev._corps_du_boss().est_vivant(),
		"pendant la scène : le boss est épargné")
	_ev.allure = 0.05
	_ev._mise.allure = 0.05
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2 and not _ev.scene_en_cours(), 6000),
		"la scène va au bout")
	await _images(200)

	for tour in 2:
		var boss: Node3D = _ev._corps_du_boss()
		_verifier(_kill(boss) == "1 ennemi tué", "tour %d : le boss tombe" % tour)
		_verifier(await _attendre(func(): return _phase() == "montee"), "tour %d : le chemin des îles s'ouvre" % tour)
		if tour == 1:
			break
		_ev._sur_atterrissage()
		_verifier(await _attendre(func(): return _ev._corps_du_boss().est_vivant(), 3000), "le sorcier relève le boss")
		_verifier(_kill(_ev._corps_du_boss()).begins_with("Ne peut pas mourir") and _ev._corps_du_boss().est_vivant(),
			"en train de se relever : épargné")
		_verifier(await _attendre(func(): return _phase() == "combat" and not _ev.scene_en_cours(), 3000), "le combat reprend")
		await _images(200)

	var dragon: Node3D = _combat_dragon().cible
	var vie: Personnage = dragon.personnage
	var dit := _kill(dragon)  # d'abord : les arguments, plus bas, lisent la vie d'après
	_verifier(dit.begins_with("Ne peut pas mourir maintenant : %s (palier : sa vie s'arrête à %d sur %d, à refaire quand il"
		% [_combat_dragon().reglages["nom"], vie.obtenir_pv(), vie.obtenir_pv_max()]), "dragon volant : la réponse dit le palier et quand recommencer")
	_verifier(dragon.est_vivant() and vie.obtenir_pv() == dragon.plancher and vie.obtenir_pv() < vie.obtenir_pv_max(),
		"il descend à son palier, pas plus (%d sur %d)" % [vie.obtenir_pv(), vie.obtenir_pv_max()])
	# Son dernier vol : plus de palier.
	dragon.touchable = true
	dragon.plancher = 0
	_verifier(_kill(dragon) == "1 ennemi tué", "au dernier vol, il meurt")
	await _images(30)
	_ev._sur_atterrissage()
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 1500), "la vague 10 est gagnée")
	Commandes.executer("/vague stop")


## Avec ses réglages (terminal ouvert par --terminal) : la commande est éteinte.
func _sur_la_carte_de_jeu() -> void:
	var ennemi: Node3D = get_nodes_in_group("ennemis").filter(func(e):
		return e.est_vivant() and not e is Mannequin and not Coulisses.y_est(e))[0]
	Catalogue.choisir_reglages("")
	_verifier(_kill(ennemi) == "/kill est éteint sur cette carte" and ennemi.est_vivant(), "carte de jeu : rien ne meurt")
	Catalogue.choisir_reglages("essai")
