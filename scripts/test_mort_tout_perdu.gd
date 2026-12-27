extends SceneTree
## Tests headless de la mort qui fait tout perdre :
##   godot --headless --path . --script res://scripts/test_mort_tout_perdu.gd

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0
var _auto: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await process_frame


# Attend la scène (rechargée ou nouvelle) et fige les ennemis.
func _attendre_scene() -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _ouvrir(carte: String, chemin: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _attendre_scene()
	_reprendre(chemin)
	await _images(5)


# En headless la sauvegarde automatique est coupée : le test la lance.
func _reprendre(chemin: String) -> void:
	_auto.chemin = chemin
	_auto.demarrer()
	_auto.suivre(current_scene.get_node("Player"))


func _enrichir() -> void:
	_joueur.personnage.ajouter_experience(100000)
	if _joueur.inventaire.compter("epee:rare") == 0:
		_joueur.inventaire.ajouter("epee:rare")
	_joueur.inventaire.gagner_pieces(1234 - _joueur.inventaire.pieces)


func _riche() -> bool:
	return _joueur.personnage.obtenir_niveau() > 1 and _joueur.inventaire.pieces == 1234 \
		and _joueur.inventaire.compter("epee:rare") == 1


func _neuf() -> bool:
	return _joueur.personnage.obtenir_niveau() == 1 and _joueur.inventaire.pieces == 0 \
		and _joueur.inventaire.compter("epee:rare") == 0 and _joueur.personnage.est_vivant()


func _mourir() -> void:
	_joueur.personnage.definir_pv(0)
	# Sur la carte d'essai, le retour a lieu quand l'écran est noir.
	var retour := current_scene.get_node("Player/RetourAuSpawn")
	for i in 100000:
		if not retour.en_cours():
			break
		await process_frame
	await _images(5)


func _ecran() -> Node:
	return current_scene.get_node_or_null("Player/RetourAuSpawn/EcranFin")


func _recommencer() -> void:
	(_ecran().find_child("Recommencer", true, false) as Button).pressed.emit()
	await _attendre_scene()


func _ecrire(chemin: String, texte: String) -> void:
	var fichier := FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()


func _nettoyer(chemin: String) -> void:
	for suffixe in ["", ".precedent", ".abri", ".tmp"]:
		if FileAccess.file_exists(chemin + suffixe):
			DirAccess.remove_absolute(chemin + suffixe)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_auto.chemin_carnet = "user://test_manches.cfg"
	var essai := "user://test_essai.json"
	var jeu := "user://test_jeu.json"
	_nettoyer(essai)
	_nettoyer(jeu)
	if FileAccess.file_exists(_auto.chemin_carnet):
		DirAccess.remove_absolute(_auto.chemin_carnet)

	print("\n-- Carte d'essai, réglage de départ : rien n'est perdu --")
	await _ouvrir("essai", essai)
	_verifier(not _auto.tout_perdu(), "rien n'est perdu par défaut")
	_enrichir()
	await _mourir()
	# Les niveaux, eux, sont le prix d'une mort ordinaire sur cette carte.
	_verifier(_ecran() == null and _joueur.inventaire.pieces == 1234 and _joueur.personnage.est_vivant(),
		"mort : retour au départ, pas d'écran de fin, l'or est là")
	_enrichir()
	_auto.demander_sauvegarde()
	await _images(3)

	print("\n-- Carte d'essai, essai « tout perdu » : la partie est à l'abri --")
	_auto.essayer_tout_perdu(true)
	var avant := FileAccess.get_file_as_string(essai + ".abri")
	_verifier(_auto.tout_perdu() and "epee:rare" in avant and "1234" in avant, "la partie est copiée avant l'essai")
	await _mourir()
	_verifier(_ecran() != null and paused, "écran de fin, jeu en pause")
	_verifier(not FileAccess.file_exists(essai) and not FileAccess.file_exists(essai + ".precedent"), "la sauvegarde de l'essai est effacée")
	_verifier(FileAccess.get_file_as_string(essai + ".abri") == avant, "la copie à l'abri n'a pas bougé")
	await _recommencer()
	_verifier(_neuf() and not paused and _auto.manche() == 2, "Recommencer : joueur neuf, manche 2")
	_reprendre(essai)
	_joueur.inventaire.gagner_pieces(7)
	_auto.demander_sauvegarde()
	await _images(3)
	await _mourir()
	_verifier(FileAccess.get_file_as_string(essai + ".abri") == avant, "deux morts plus tard, la copie est toujours la première")
	await _recommencer()
	_reprendre(essai)
	_auto.essayer_tout_perdu(false)
	await _attendre_scene()
	_verifier(FileAccess.get_file_as_string(essai) == avant and not FileAccess.file_exists(essai + ".abri"),
		"essai coupé : la partie d'avant est remise, à l'octet près")
	_reprendre(essai)
	_verifier(_riche(), "et elle se relit : niveau, épée, 1234 pièces")

	print("\n-- Jeu fermé pendant l'essai, puis essai coupé ailleurs --")
	_auto.essayer_tout_perdu(true)
	await _mourir()
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	_auto.carte = "essai"
	_auto._noter_au_carnet("essais", false)
	_auto._automatique = true
	_auto._autre_chemin = essai
	_auto.ouvrir_carte("essai")
	_verifier(_riche() and not FileAccess.file_exists(essai + ".abri"), "à l'ouverture, la partie à l'abri est rendue")
	_auto._automatique = false
	_auto._autre_chemin = ""
	_auto.actif = false

	print("\n-- Les chemins qui pourraient effacer la partie --")
	_auto.carte = "essai"
	_auto.chemin = essai
	var vraie := "la vraie partie"
	_nettoyer(essai)
	_ecrire(essai + ".abri", vraie)
	_ecrire(essai, "les progrès")
	FileAccess.set_unix_permissions(essai + ".abri", 0)
	var rendue: bool = _auto._rendre_la_partie()
	FileAccess.set_unix_permissions(essai + ".abri", 0x180)  # rw-------
	_verifier(not rendue and FileAccess.get_file_as_string(essai) == "les progrès"
		and FileAccess.get_file_as_string(essai + ".abri") == vraie, "copie illisible : rien n'est touché")
	_verifier(_auto._rendre_la_partie() and not FileAccess.file_exists(essai + ".abri"), "rendue : la copie n'existe plus")
	_ecrire(essai, "la suite")
	_verifier(not _auto._rendre_la_partie() and FileAccess.get_file_as_string(essai) == "la suite",
		"elle ne revient pas par-dessus les progrès")
	_nettoyer(essai)
	_ecrire(essai + ".abri", "")
	_ecrire(essai, "l'essai")
	_ecrire(essai + ".precedent", "l'essai")
	_verifier(_auto._rendre_la_partie() and not FileAccess.file_exists(essai)
		and not FileAccess.file_exists(essai + ".precedent"), "sans partie avant l'essai : rien de l'essai ne reste")
	_ecrire(essai + ".precedent", vraie)
	_verifier(_auto._abriter() and FileAccess.get_file_as_string(essai + ".abri") == vraie,
		"partie absente : c'est le secours qui est mis à l'abri")
	_nettoyer(essai)

	_ecrire(essai, vraie)
	var normal: Callable = _auto.copier
	_auto.copier = func(de: String, vers: String) -> int:
		var octets := FileAccess.get_file_as_bytes(de)
		var f := FileAccess.open(vers, FileAccess.WRITE)
		f.store_buffer(octets.slice(0, octets.size() / 2))
		f.close()
		return OK  # la copie s'arrête au milieu sans le dire
	var abritee: bool = _auto._abriter()
	_auto.copier = normal
	_verifier(not abritee and not FileAccess.file_exists(essai + ".abri")
		and FileAccess.get_file_as_string(essai) == vraie, "copie incomplète : refusée, la partie est intacte")
	var carnet: String = _auto.chemin_carnet
	_auto.chemin_carnet = essai + ".absent/manches.cfg"
	_auto.essayer_tout_perdu(true)
	_auto.chemin_carnet = carnet
	_verifier(not _auto.tout_perdu() and not FileAccess.file_exists(essai + ".abri"),
		"carnet non écrit : essai éteint, aucune copie ne reviendra")
	_nettoyer(essai)

	print("\n-- Carte de jeu : un seul réglage --")
	_joueur.reinitialiser()
	await _ouvrir("jeu", jeu)
	_verifier(not _auto.tout_perdu(), "livré éteint")
	Catalogue._systemes["tout_perdu_a_la_mort"] = true
	_enrichir()
	_auto.demander_sauvegarde()
	await _images(3)
	_verifier(_auto.tout_perdu() and FileAccess.file_exists(jeu), "allumé : la partie est écrite avant la mort")
	await _mourir()
	_verifier(_ecran() != null and not FileAccess.file_exists(jeu), "mort : écran de fin, sauvegarde effacée")
	await _recommencer()
	_verifier(_neuf() and _joueur.quetes.vers_dictionnaire().is_empty() and _auto.manche() == 2,
		"niveau, sac, pièces, quêtes repartent de zéro")
	_reprendre(jeu)
	_joueur.inventaire.gagner_pieces(55)
	_auto.demander_sauvegarde()
	await _images(3)
	_joueur.reinitialiser()
	_auto.demarrer()
	_verifier(_joueur.inventaire.pieces == 55, "quitter puis reprendre : la partie en cours est relue")
	_auto.actif = false

	print("\n-- La vraie partie de la carte d'essai --")
	_auto.carte = "essai"
	_auto.chemin = Cartes.CARTES["essai"]["sauvegarde"]
	_verifier(_auto._partie_reelle_interdite() and not _auto._abriter(), "sans fenêtre, elle n'est ni copiée ni effacée")
	_verifier(Cartes.CARTES["essai"]["abri"] and not Cartes.CARTES["jeu"]["abri"], "elle est déclarée à l'abri")

	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)
