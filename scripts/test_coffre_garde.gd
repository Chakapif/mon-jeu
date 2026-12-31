extends "res://scripts/test_lit_et_coffre.gd"
## =============================================================================
## test_coffre_garde.gd — Le coffre de la maison disparaît, ses objets jamais
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_coffre_garde.gd
## Détruit, repris, maison démolie, mur effondré, mort, jeu quitté aussitôt : le contenu
## reste le même, au château comme dans le coffre reconstruit. Compte de test seulement.

const CONTENU := {"pierre": 7, "buche": 3, "potion_vie": 2}

var _rempli := ""


func _lancer() -> void:
	await process_frame
	_auto = root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	_auto.chemin = CHEMIN
	_auto.demarrer()
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("lit_et_coffre", true)
	Catalogue.forcer_systeme("maison_attaquee", true)
	await _ouvrir_scene("res://scenes/essai.tscn")
	_prendre_la_carte()
	if not await _verifier_le_terrain():
		quit(1)
		return
	_porte = Plan.bord(_coin + Vector2i(0, 1), Vector2i.DOWN)
	_batir()
	await _reconstruire()
	_remplir()
	await _tester_detruit_fenetre_ouverte()
	await _tester_reconstruit()
	await _tester_quitte_aussitot()
	await _tester_un_mur_tombe()
	await _tester_repris()
	await _tester_la_mort()
	await _tester_maison_demolie()
	_auto.actif = false
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# Chaque case, dans l'ordre : ni un objet, ni une place ne doit changer.
func _contenu() -> String:
	return str(_auto.coffre.cases().map(func(c: Dictionary) -> String: return "%s x%d" % [c.get("cle", "-"), int(c.get("quantite", 0))]))


func _remplir() -> void:
	_auto.coffre.vider()
	for cle: String in CONTENU:
		_auto.coffre.ajouter(cle, CONTENU[cle])
	_rempli = _contenu()
	_auto.demander_sauvegarde()
	_verifier(CONTENU.keys().all(func(cle: String) -> bool: return _auto.coffre.compter(cle) == CONTENU[cle]), "le coffre est rempli : %s" % _rempli)


func _ou() -> Vector3i:
	return Plan.meuble(_coin)


func _reconstruire() -> void:
	_se_placer()
	await _images(3)
	_sac.ajouter("buche", 4)
	_sac.ajouter("pierre", 2)
	_verifier(_chantier.poser("coffre", _ou()), "un coffre construit")
	await _images(3)


func _recharger() -> void:
	_scene.free()
	_auto.demarrer()
	await _ouvrir_scene("res://scenes/essai.tscn")
	_prendre_la_carte()
	await _images(10)


# Devant [param coffre], ouvert : la fenêtre montre-t-elle tout ?
func _lire(coffre: Node3D) -> bool:
	_joueur.global_position = coffre.global_position + coffre.global_basis.z * 1.6 + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	await _images(3)
	var ouvre: bool = coffre.a_portee()
	coffre.fenetre.ouvrir()
	await _images(2)
	var bon: bool = ouvre and coffre.fenetre.est_ouverte() and coffre.fenetre._coffre == _auto.coffre and _contenu() == _rempli
	coffre.fenetre.fermer()
	return bon


# Partout où le contenu doit être resté : en mémoire, au château, dans le fichier.
func _verifier_garde(quand: String) -> void:
	await _images(3)
	_verifier(_contenu() == _rempli, "%s : rien ne manque (%s)" % [quand, _contenu()])
	var chateau: Node3D = _scene.get_node("Essais/CoffrePersonnel")
	_verifier(await _lire(chateau), "%s : le coffre du château s'ouvre et montre tout" % quand)
	var ecrit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	var cases: Array = ecrit["compte"].get("coffre", [])
	_verifier(CONTENU.keys().all(func(cle: String) -> bool:
		return cases.any(func(c: Dictionary) -> bool: return c.get("cle") == cle and int(c["quantite"]) == CONTENU[cle])), "%s : la sauvegarde a tout" % quand)


func _detruire() -> void:
	_attaque._garde.cible.recevoir(100000, null)


func _tester_detruit_fenetre_ouverte() -> void:
	print("\n-- Détruit pendant qu'on fouille dedans --")
	var coffre: Node3D = _maison._corps[_ou()]
	_joueur.global_position = _dedans()
	coffre.fenetre.ouvrir()
	_verifier(coffre.fenetre.est_ouverte(), "sa fenêtre est ouverte")
	_detruire()
	await _images(5)
	_verifier(not _maison.plan.pieces.has(_ou()) and not is_instance_valid(coffre), "le coffre n'est plus là")
	_verifier(get_nodes_in_group("fenetres_ouvertes").is_empty(), "sa fenêtre s'est fermée")
	_verifier(_lignes.any(func(l: String) -> bool: return l.contains("le coffre est détruit, %d case" % CONTENU.size())), "le journal dit ce qui est gardé")
	await _verifier_garde("détruit")


func _tester_reconstruit() -> void:
	print("\n-- Reconstruit, puis rechargé --")
	await _reconstruire()
	_verifier(await _lire(_maison._corps[_ou()]), "reconstruit : tout y est encore")
	await _recharger()
	_verifier(_maison.plan.pieces.has(_ou()), "rechargé : le coffre est là")
	_verifier(await _lire(_maison._corps[_ou()]), "rechargé : tout y est encore")
	await _verifier_garde("rechargé")


func _tester_quitte_aussitot() -> void:
	print("\n-- Jeu quitté juste après --")
	_detruire()
	await process_frame
	await _recharger()
	await _verifier_garde("détruit, quitté aussitôt, relu")
	await _reconstruire()
	_verifier(await _lire(_maison._corps[_ou()]), "reconstruit : tout y est encore")


func _tester_un_mur_tombe() -> void:
	print("\n-- Un éléphant abat le mur du coffre --")
	_joueur.global_position = _dedans()
	await _images(3)
	var mur := Plan.bord(_coin, Vector2i.LEFT)
	_verifier(_attaque.encaisser(mur, 1, Vector3.RIGHT), "la charge porte")
	await _images(5)
	_verifier(not _maison.plan.pieces.has(mur) and _maison.plan.pieces.has(_ou()), "le mur tombe, le coffre reste debout")
	_verifier(not MurCassable.de(_maison._corps[_ou()]) is Node, "une charge ne casse pas un coffre")
	await _verifier_garde("mur tombé")


func _tester_repris() -> void:
	print("\n-- Repris par le joueur, puis reposé --")
	_se_placer()
	await _images(3)
	_verifier(_chantier.reprendre(_ou()), "le coffre repris")
	await _verifier_garde("repris")
	_se_placer()
	await _images(3)
	_verifier(_chantier.poser("coffre", _ou()), "reposé avec les matériaux rendus")
	await _images(3)
	_verifier(await _lire(_maison._corps[_ou()]), "reposé : tout y est encore")


func _tester_la_mort() -> void:
	print("\n-- Le héros meurt juste après --")
	_joueur.global_position = _dedans()
	_detruire()
	await _images(2)
	_verifier(_auto.perdre_la_partie(Vector3.UP), "la partie est perdue")
	await _recharger()
	_verifier(_sac.compter("pierre") == 0, "le sac, lui, est vide")
	await _verifier_garde("après la mort")
	await _reconstruire()
	_verifier(await _lire(_maison._corps[_ou()]), "reconstruit : tout y est encore")


func _tester_maison_demolie() -> void:
	print("\n-- Toute la maison reprise, coffre ouvert --")
	_joueur.global_position = _dedans()
	_maison._corps[_ou()].fenetre.ouvrir()
	_verifier(_chantier.tout_reprendre() and _maison.plan.pieces.is_empty(), "la maison n'est plus là")
	await _images(3)
	_verifier(get_nodes_in_group("fenetres_ouvertes").is_empty(), "la fenêtre s'est fermée")
	await _verifier_garde("maison démolie")
