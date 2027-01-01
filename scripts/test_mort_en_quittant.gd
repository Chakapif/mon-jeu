extends "res://scripts/test_mort_au_chateau.gd"
## =============================================================================
## test_mort_en_quittant.gd — Quitter le combat final ou l'assaut du siège, et le jeu arrêté net
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mort_en_quittant.gd
## Le vrai combat final et le vrai assaut tournent : la marque « quitter_tue » est posée par eux. Deux
## façons de partir, pour chacun : fermer soi-même (comme le menu et la croix), et le programme coupé d'un
## coup. Rien n'est jamais perdu, et la quête se finit. Fermé soi-même : la quête est à refaire, d'avant le
## combat. Coupé : elle reste où elle en était, le héros est au château et le combat est à reprendre.
## Code 1 si échec.


func _lancer() -> void:
	await _ouvrir_le_jeu()
	for coupe: bool in [false, true]:
		await _le_combat_final(coupe)
		await _le_siege(coupe)
	_finir()


# Ferme le jeu, et le rouvre. [param coupe] : le fichier est celui d'avant, rien n'a pu être écrit en partant.
func _partir(coupe: bool) -> void:
	await _chemins_prets()
	_verifier(await _jusqu_a(func() -> bool: return _lire().get("partie", {}).get("quitter_tue", false), 20.0), "la partie écrite porte la marque")
	var garde := FileAccess.get_file_as_string(FICHIER)
	if not coupe:
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		_verifier(_lire()["partie"].get("quitte_expres") == true, "fermé par le joueur")
	else:
		_auto.actif = false  # plus rien ne s'écrit
	change_scene_to_file(Cartes.ACCUEIL)
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, 30.0)
	_auto.fermer_carte()
	if coupe:
		FileAccess.open(FICHIER, FileAccess.WRITE).store_string(garde)
		_verifier(not _lire()["partie"].has("quitte_expres"), "arrêté net")
	_lignes.clear()
	await _ouvrir_la_carte()


func _le_combat_final(coupe: bool) -> void:
	print("\n-- Combat final, %s --" % ("le programme coupé" if coupe else "quitté par le joueur"))
	var id := "16_les_cinq_prisonniers"
	await _amener("16", "portail")
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	var combat := get_first_node_in_group("boss_final")
	combat.entrer()
	_verifier(await _jusqu_a(func() -> bool: return combat.en_cours() and _etape() != "portail", 30.0), "le combat commence, l'étape du portail est faite (%s)" % _etape())
	var avant := _photo()
	await _partir(coupe)
	_au_chateau(not coupe)  # une panne ne soigne pas : il a la vie qu'il avait
	_comparer(avant, "combat final")
	_verifier(not get_first_node_in_group("boss_final").en_cours(), "hors du combat")
	_apres(coupe, id, faits)
	await _finir_la_quete(id)


func _le_siege(coupe: bool) -> void:
	print("\n-- Assaut du siège, %s --" % ("le programme coupé" if coupe else "quitté par le joueur"))
	var id := "11_la_nuit_du_grand_siege"
	await _amener("11", "nuit")
	var faits: Dictionary = _joueur.histoire.depart["faits"].duplicate(true)
	await _jusqu_au_siege()
	_verifier(await _jusqu_a(func() -> bool: return _auto.quitter_tue, 200.0), "l'assaut commence")
	var avant := _photo()
	await _partir(coupe)
	_au_chateau(not coupe)  # une panne ne soigne pas : il a la vie qu'il avait
	_comparer(avant, "siège")
	if coupe:
		_apres(coupe, id, faits)
	else:  # au siège, mourir ne refait que la nuit (grand_siege/relever_au_siege.gd)
		_verifier(_quete() == id and _etape() == "nuit" and int(_joueur.histoire.depart.get("fois", 0)) == 0, "seule la nuit est à refaire (%s/%s)" % [_quete(), _etape()])
	_verifier(await _jusqu_a(func() -> bool: return _auto.carte == "grand_siege" and _heros() != null, 90.0), "la nuit n'est pas finie : il y repart de lui-même")
	await _secondes(3.0)
	_a_l_abri()
	await _chemins_prets()
	await _graver_le_nom()
	if _auto.en_visite():
		_verifier(await _jusqu_a(func() -> bool: return _auto.carte == "essai" and _heros() != null, 260.0), "puis rentré sur la grande carte")
		await _secondes(2.0)
		await _chemins_prets()


func _apres(coupe: bool, id: String, faits: Dictionary) -> void:
	if coupe:
		_verifier(_quete() == id and int(_joueur.histoire.depart.get("fois", 0)) == 0, "une panne ne fait rien refaire : toujours %s/%s" % [_quete(), _etape()])
		return
	_refaite(id, faits)
	_premiere_etape(id)


# La dernière étape, pour de vrai : c'est elle qui ramène sur la grande carte.
func _graver_le_nom() -> void:
	_jusqu_a_l_etape("roland")
	var script: Node = current_scene.get_node_or_null("11_la_nuit_du_grand_siege_roland")
	_verifier(script != null and await _jusqu_a(func() -> bool: return script.but_de_l_histoire() != null, 30.0), "la pierre attend le nom")
	if script != null and script.but_de_l_histoire() != null:
		_poser(script.but_de_l_histoire() + Vector3(0.0, 0.3, 1.0))
	_verifier(await _jusqu_a(func() -> bool: return _quete() != "11_la_nuit_du_grand_siege", 30.0), "le nom gravé, la quête 11 est finie (%s)" % _quete())
