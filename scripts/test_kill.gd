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


# Intouchable tant qu'il sort du cratère, d'habitude : /kill le tue quand même.
func _l_infernal_qui_sort() -> void:
	var infernal: Node3D = load("res://scenes/infernal.tscn").instantiate()
	infernal.position = _joueur().global_position + Vector3(6.0, 0.0, 0.0)
	current_scene.add_child(infernal)
	infernal.sortir()
	await _images(5)
	_verifier(not infernal.est_sorti() and _kill(infernal) == "1 ennemi tué" and not infernal.est_vivant(),
		"infernal qui sort de terre : il meurt du premier coup")
	await _images(30)
	infernal.queue_free()
	await _images(2)


func _phase() -> String:
	return _ev.memoire.etat.get("phase", "combat")


func _gagnee(quand: String) -> void:
	_verifier(await _attendre(func(): return _ev.memoire.etat.get("cycle_fini", false), 1500), "%s : le combat est gagné" % quand)
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 3, 3000), "%s : la vague 10 est gagnée" % quand)
	_verifier(_joueur().get_node("CombatJoueur").est_vivant() and not _ev.scene_en_cours(), "%s : on continue à jouer" % quand)
	Commandes.executer("/vague stop")
	await _images(60)


func _au_combat(quand: String) -> void:
	Commandes.executer("/vague 10")
	await _attendre(func(): return _ev.est_la_manche())
	_immortel = true
	await _images(10)
	_verifier(await _poser_au_lac(_ev), "%s : une place au bord du lac" % quand)
	_verifier(await _attendre(func(): return _ev.scene_en_cours()), "%s : la scène commence" % quand)


func _scene_au_bout() -> void:
	_ev.allure = 0.05
	_ev._mise.allure = 0.05
	_verifier(await _attendre(func(): return int(_ev.memoire.etat.get("etape", 0)) == 2 and not _ev.scene_en_cours(), 6000),
		"la scène va au bout")
	await _images(200)


# Un /kill chacun, dans les deux sens, et pendant la scène du sorcier : jamais de combat bloqué.
func _le_boss_et_le_dragon() -> void:
	var vorndrak := func() -> Node3D: return _combat_dragon().cible
	await _au_combat("Cethiel d'abord")
	await _scene_au_bout()
	var cethiel: Node3D = _ev._corps_du_boss()
	_verifier(_kill(cethiel) == "1 ennemi tué" and not cethiel.est_vivant(), "Cethiel : morte du premier coup")
	await _attendre(func(): return _phase() == "montee", 300)
	_ev._sur_atterrissage()
	await _images(120)
	_verifier(not cethiel.est_vivant(), "Cethiel ne se relève pas, même au retour d'un vol")
	var dragon: Node3D = vorndrak.call()
	_verifier(_kill(dragon) == "1 ennemi tué" and (not is_instance_valid(dragon) or not dragon.est_vivant()),
		"Vorndrak : mort du premier coup, sans monter ni voler")
	await _gagnee("Cethiel puis Vorndrak")

	await _au_combat("Vorndrak d'abord")
	await _scene_au_bout()
	dragon = vorndrak.call()
	_verifier(_kill(dragon) == "1 ennemi tué" and (not is_instance_valid(dragon) or not dragon.est_vivant()),
		"Vorndrak, malgré son palier : mort du premier coup")
	await _images(120)
	cethiel = _ev._corps_du_boss()
	_verifier(cethiel.est_vivant() and _kill(cethiel) == "1 ennemi tué" and not cethiel.est_vivant(), "puis Cethiel, du premier coup")
	await _gagnee("Vorndrak puis Cethiel")

	_ev.allure = 1.0
	_ev._mise.allure = 1.0
	await _au_combat("pendant la scène")
	cethiel = _ev._corps_du_boss()
	_verifier(_kill(cethiel) == "1 ennemi tué", "pendant la scène du sorcier : la réponse")
	_verifier(await _attendre(func(): return not cethiel.est_vivant(), 1500) and not _ev.scene_en_cours() and _ev.allure == 1.0,
		"la scène se hâte jusqu'au bout, puis elle meurt")
	_verifier(_kill(vorndrak.call()) == "1 ennemi tué", "puis Vorndrak")
	await _gagnee("pendant la scène")


## Avec ses réglages (terminal ouvert par --terminal) : la commande est éteinte.
func _sur_la_carte_de_jeu() -> void:
	var ennemi: Node3D = get_nodes_in_group("ennemis").filter(func(e):
		return e.est_vivant() and not e is Mannequin and not Coulisses.y_est(e))[0]
	Catalogue.choisir_reglages("")
	_verifier(_kill(ennemi) == "/kill est éteint sur cette carte" and ennemi.est_vivant(), "carte de jeu : rien ne meurt")
	Catalogue.choisir_reglages("essai")
