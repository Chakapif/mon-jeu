extends SceneTree
## =============================================================================
## test_quitter_le_siege.gd — Entrer au grand siège et en sortir sans toucher à l'autre partie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quitter_le_siege.gd
## Chaque carte a son fichier. On joue le siège, on le quitte par le menu, avant ou pendant
## l'assaut, immortel, coupé net, en pleine chute ou la porte enfoncée. Celle de la carte d'essai
## doit rester la même, octet pour octet ; celle du siège non plus n'est jamais perdue : la nuit est à refaire.
## N'écrit que dans des fichiers à lui, effacés à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const FICHIER := "user://test_siege_quitter.json"

var _echecs := 0
var _auto: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _pas(n: int) -> void:
	for i in n:
		await physics_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_siege_quitter"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte: String) -> void:
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _pas(90)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


# Comme le bouton « Changer de carte » du menu Échap.
func _quitter() -> void:
	current_scene.get_node("MenuPause").changer_de_carte()
	paused = false
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
			break
	await _pas(10)
	_verifier(current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL, "de retour au menu")


# « Y aller » sur la carte d'essai, puis « Revenir » au siège : sans passer par le menu.
func _par_les_boutons() -> void:
	print("\n-- Par « /lieu siege », puis « /lieu essai » --")
	await _ouvrir("essai")
	var ici := Vector3(20.0, 0.5, -45.0)
	var lui: CharacterBody3D = current_scene.get_node("Player")
	lui.global_position = ici
	await _pas(30)
	ici = lui.global_position
	_verifier("grand siège" in get_first_node_in_group("terminal").lancer("/lieu siege", "test"), "la carte d'essai sait où est le siège")
	await _arriver("grand_siege")
	_verifier(_joueur.personnage.obtenir_niveau() == 60 and not paused, "le siège s'ouvre avec son propre héros")
	_verifier("carte d'essai" in Commandes.executer("/lieu") and not "/lieu chateau" in Commandes.executer("/lieu"), "de là-bas, seul le retour est proposé")
	get_first_node_in_group("terminal").lancer("/lieu essai", "test")
	await _arriver("essai")
	lui = current_scene.get_node("Player")
	_verifier(_joueur.personnage.obtenir_niveau() == 7 and _joueur.inventaire.pieces == 123 and lui.global_position.distance_to(ici) < 1.5,
		"de retour, à sa place, avec ses affaires (à %.1f m)" % lui.global_position.distance_to(ici))


func _arriver(carte: String) -> void:
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and current_scene.is_node_ready():
			break
	await _pas(90)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_siege_quitter_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	var du_siege: String = _auto.chemin_de("grand_siege")
	_verifier(du_siege != FICHIER and du_siege != _auto.chemin_de("jeu"), "le siège a son propre fichier : %s" % du_siege)

	print("\n-- Une partie sur la carte d'essai --")
	await _ouvrir("essai")
	_joueur.reinitialiser()
	_joueur.personnage.gagner_niveaux(6)
	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee")
	_joueur.inventaire.gagner_pieces(123)
	await _quitter()
	var empreinte := FileAccess.get_md5(FICHIER)
	_verifier(empreinte != "", "elle est écrite")

	# Ce qu'on fait au siège avant de le quitter, et si la partie du siège y passe.
	for cas: Array in [["avant l'assaut", false], ["en plein assaut", true], ["en plein assaut, /immortel", false],
			["le jeu s'arrête net en plein assaut", false], ["en pleine chute", true], ["la dernière porte enfoncée", true]]:
		var comment: String = cas[0]
		print("\n-- Le siège quitté : %s --" % comment)
		await _ouvrir("grand_siege")
		var nuit: Node3D = current_scene.nuit
		var lui: Personnage = _joueur.personnage
		_verifier(lui.obtenir_niveau() == 60 and _joueur.inventaire.compter("potion_vie") > 0, "le héros du siège, niveau %d" % lui.obtenir_niveau())
		_verifier(FileAccess.get_md5(FICHIER) == empreinte, "entrer n'a rien changé à l'autre partie")
		_joueur.inventaire.gagner_pieces(1000 - _joueur.inventaire.pieces)
		lui.immortel = "/immortel" in comment
		if comment != "avant l'assaut":
			nuit._passer(nuit.Acte.ECHELLES)
			nuit._attente_echelle = 100000.0
		await _pas(60)
		_verifier(_auto.quitter_tue == (comment != "avant l'assaut" and not lui.immortel), "quitter %s" % ("tuerait" if _auto.quitter_tue else "ne coûte rien"))
		if _auto.quitter_tue:
			_verifier("Pas maintenant" in Commandes.executer("/lieu essai"), "/lieu essai refuse de le laisser fuir")
		if comment == "en pleine chute":
			lui.modifier_pv(-lui.obtenir_pv())
		elif comment == "la dernière porte enfoncée":
			nuit.suite.cible_salle.recevoir(100000000, null)
		await _pas(20)
		_verifier(lui.est_vivant() == not comment in ["en pleine chute", "la dernière porte enfoncée"], "debout" if lui.est_vivant() else "il est mort")
		_auto._sauvegarder_partie()
		var coupe := FileAccess.get_file_as_string(du_siege)
		await _quitter()
		if "s'arrête net" in comment:  # le fichier est resté comme pendant l'assaut
			var fichier := FileAccess.open(du_siege, FileAccess.WRITE)
			fichier.store_string(coupe)
			fichier.close()
		_verifier(not paused and get_first_node_in_group("ecran_mort") == null, "rien du siège ne reste à l'écran")
		_verifier(FileAccess.get_md5(FICHIER) == empreinte, "l'autre partie est restée la même, octet pour octet")
		await _ouvrir("grand_siege")
		await _pas(60)
		_verifier(_joueur.inventaire.pieces == 1000 and _joueur.personnage.est_vivant() and not _auto.quitter_tue,
			"rouvert : %s, rien de perdu (%d pièces)" % ["après une mort ou une fuite" if cas[1] else "après un départ", _joueur.inventaire.pieces])
		_verifier(("tout est à refaire" in current_scene.nuit.etat_porte.phrase()) == (comment == "en plein assaut"), "l'écran dit : « %s »" % current_scene.nuit.etat_porte.phrase().replace("\n", " "))
		await _quitter()

	await _par_les_boutons()

	print("\n-- De retour sur la carte d'essai --")
	await _ouvrir("essai")
	var perso: Personnage = _joueur.personnage
	_verifier(perso.obtenir_niveau() == 7 and perso.equipement.obtenir("arme") == "epee" and _joueur.inventaire.pieces == 123,
		"le héros est celui d'avant : niveau %d, arme « %s », %d pièces" % [perso.obtenir_niveau(), perso.equipement.obtenir("arme"), _joueur.inventaire.pieces])
	_verifier(perso.est_vivant() and not _auto.quitter_tue, "debout, et la marque du siège ne l'a pas suivi")

	_auto.actif = false  # la mort qui suit n'est que pour l'essai
	perso.definir_pv(0)
	await _pas(5)
	_verifier("Pas maintenant" in Commandes.executer("/lieu siege"), "en pleine mort, il refuse de partir")
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
