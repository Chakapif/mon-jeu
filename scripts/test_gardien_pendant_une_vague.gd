extends "res://scripts/test_couronne_pendant_une_vague.gd"
## =============================================================================
## test_gardien_pendant_une_vague.gd — Quête 7 : le gardien des orages s'éveille pendant une vague
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardien_pendant_une_vague.gd
## L'étape « gardien » arrête l'horloge du monde ; une vague venue à son heure ne finit donc pas, et le
## gardien ne doit pas l'attendre. Sur la vraie carte : la vague est au château quand l'étape commence, le
## héros entre dans le cercle, le combat commence tout de suite. L'étape finie, la vague finit. Les
## dragons, eux, l'empêchent toujours. Fabriqué : la 7 est amenée par /histoire. Code 1 si échec.


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	print("\n-- La vague est là, l'étape commence --")
	await _au_gardien()
	await _faire_venir()
	await _entrer_dans_le_cercle()
	_verifier(_lieu.engage and _lieu.etape == "combat", "le héros entre dans le cercle : le gardien s'éveille tout de suite (« %s »)" % _lieu.etape)
	_verifier(_horloge.etat("vagues") == Horloge.LA, "la vague, elle, continue")
	Horloge.imposee = 1
	var temps := float(_horloge.memoire["temps_s"])
	await _secondes(3.0)
	_verifier(float(_horloge.memoire["temps_s"]) == temps, "pendant le combat, l'horloge attend (%s)" % _horloge.pourquoi_arretee())
	_lieu.se_degager(Lieu.QUITTE)
	_placer(LOIN)
	for i in 5:
		if int(_d().quete_en_cours().get("numero", 0)) != 7:
			break
		_d().finir_etape(_etape())
	await _secondes(4.0)
	_verifier(float(_horloge.memoire["temps_s"]) > temps, "l'étape finie : l'horloge repart (%s)" % _horloge.pourquoi_arretee())
	Horloge.imposee = -1
	var passe := 0.0
	while passe < 1500.0 and _horloge.etat("vagues") != Horloge.ATTENTE:
		_horloge.avancer(0.5)
		passe += 0.5
		if int(passe * 2.0) % 20 == 0:
			await _secondes(0.1)
	_verifier(_horloge.etat("vagues") == Horloge.ATTENTE, "la vague finit, après %.0f s" % passe)

	print("\n-- Les dragons empêchent toujours --")
	await _au_gardien()
	_horloge.memoire["evenements"]["dragons"]["etat"] = Horloge.LA  # sans eux : seule l'attente est jugée
	await _entrer_dans_le_cercle()
	_verifier(not _lieu.engage and _lieu.etape == "orage", "les dragons là, il reste de pierre (%s)" % _lieu.pas_calme())
	_horloge.memoire["evenements"]["dragons"]["etat"] = Horloge.ATTENTE

	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


func _trouver_le_lieu() -> void:
	_lieu = Lieu.trouver(self, "orages")


func _au_gardien() -> void:
	Horloge.imposee = -1
	if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
		await _quitter()
	DirAccess.remove_absolute(CHEMIN)
	DirAccess.remove_absolute(CHEMIN + ".precedent")
	root.get_node("Joueur").reinitialiser()
	await _rouvrir()
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	_trouver_le_lieu()
	_d().preparer(7)
	for i in 10:
		if _etape() == "gardien":
			break
		_d().finir_etape(_etape())
	_verifier(_etape() == "gardien", "à l'étape du gardien (« %s »)" % _etape())
	await _secondes(2.0)
	_verifier(get_nodes_in_group("retient_le_monde").any(func(n: Node) -> bool: return n.en_cours()), "le monde attend")


func _entrer_dans_le_cercle() -> void:
	_placer(_lieu.global_position + Vector3(0.0, 0.5, float(_lieu.fiche["reveil_m"]) - 2.0))
	await _secondes(3.0)
