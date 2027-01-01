extends "res://scripts/test_duels_et_histoire.gd"
## =============================================================================
## test_duel_gagne_reste.gd — Benkei, Talos et Garlon vaincus par la porte : la victoire reste
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_duel_gagne_reste.gd
## Leur duel est un essai : en partant, il rend la partie d'avant (essai_mj.gd).
## 1. le jeu fermé entre la victoire et le retour, puis rouvert : elle est là, l'étape finit ;
## 2. le même duel mené par une commande : rien n'est gardé ;
## 3. la porte prise avant son étape (elles s'ouvrent toutes ensemble) : elle compte quand l'étape
##    vient. Le vrai fichier de partie, dans un fichier à lui. Code 1 si échec.

const DUELS := [["sabres", "pont_des_sabres", "benkei"], ["labyrinthe", "labyrinthe", "talos"], ["clairiere", "clairiere", "garlon"]]


func _garm() -> void:
	for duel: Array in DUELS:
		await _ferme_avant_le_retour(duel, true)
		await _ferme_avant_le_retour(duel, false)
	await _gagne_en_avance()


func _derriere_une_porte(_etape: String, _monde: String, _qui: String, _gagner: Callable) -> void:
	pass


func _gagner(qui: String) -> void:
	match qui:
		"benkei": await _gagner_benkei()
		"talos": await _gagner_talos()
		"garlon": await _gagner_garlon()
	await _secondes(1.0)


func _ferme_avant_le_retour(duel: Array, par_la_porte: bool) -> void:
	print("\n-- %s, %s, jeu fermé avant le retour --" % [duel[2], "par la porte" if par_la_porte else "par une commande"])
	await _a_l_etape("12", duel[0])
	var avant := _cle()
	var pieces: int = root.get_node("Joueur").inventaire.pieces
	if par_la_porte:
		await _par_la_porte(duel[1])
	else:
		await _par_la_commande("/monde " + duel[1], duel[1])
	await _gagner(duel[2])
	await _fermer_et_rouvrir()
	_verifier(not _passage().ailleurs(), "rouverte sur la carte d'essai")
	_verifier(root.get_node("Joueur").inventaire.pieces == pieces, "le reste de la partie est celui d'avant le duel")
	if par_la_porte:
		_verifier(_su(duel[1]), "la victoire est dans la partie")
		_verifier(_cle() != avant, "l'étape finit, rien à refaire (%s)" % _cle())
	else:
		_verifier(not _su(duel[1]) and _cle() == avant, "un essai ne laisse rien (%s)" % _cle())


# À l'étape « visiteur », les portes des trois duels sont déjà ouvertes.
func _gagne_en_avance() -> void:
	for duel: Array in DUELS:
		print("\n-- %s vaincu avant son étape --" % duel[2])
		await _a_l_etape("12", "visiteur")
		var avant := _cle()
		await _par_la_porte(duel[1])
		await _gagner(duel[2])
		await _rentrer()
		_verifier(_cle() == avant, "l'étape en cours n'est pas sautée (%s)" % _cle())
		_verifier(_su(duel[1]), "la victoire est retenue")
		for i in 10:
			if _cle().get_slice("/", 1) in [duel[0], "nuit"] or _cle().get_slice("/", 0) != "12_le_visiteur":
				break
			_d().finir_etape(_cle().get_slice("/", 1))
		await _secondes(1.0)
		_verifier(_cle().get_slice("/", 1) != duel[0], "son étape vient, elle est faite (%s)" % _cle())


# Comme « Quitter » : conclure, la carte s'en va, puis la partie est relue.
func _fermer_et_rouvrir() -> void:
	var sauvegarde := root.get_node("Sauvegarde")
	sauvegarde.conclure()
	change_scene_to_file("res://scenes/accueil.tscn")
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == "res://scenes/accueil.tscn", 20.0)
	sauvegarde.fermer_carte()
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	change_scene_to_file("res://scenes/essai.tscn")
	await _jusqu_a(func() -> bool: return current_scene != null and current_scene.scene_file_path == "res://scenes/essai.tscn", 60.0)
	await _secondes(3.0)
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	root.get_node("Joueur").personnage.immortel = true
