extends SceneTree
## Tests headless : quitter pendant la mort ne fait pas échapper à ce qu'elle
## coûte (#260). Chaque chemin, pour les deux règles, sur la carte d'essai.
##   godot --headless --fixed-fps 60 --path . -s scripts/test_quitter_pendant_la_mort.gd

const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_quitter.json"
const TOUT := "tout perdu"
const NIVEAUX := "niveaux et équipement perdus"

var _echecs := 0
var _auto: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_quitter"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(regle: String) -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"] \
			or not current_scene.is_node_ready():
		await process_frame
	await _images(10)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", regle == TOUT)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)  # la règle de la carte d'essai : test_mort_au_chateau.gd
	Catalogue.forcer_systeme("niveaux_perdus_a_la_mort", regle == NIVEAUX)
	Catalogue.forcer_systeme("equipement_perdu_a_la_mort", regle == NIVEAUX)


# Niveau 5, une épée, de l'or, puis la mort. [param noir] : attend l'écran noir.
func _mourir(noir := false) -> void:
	_joueur.reinitialiser()
	_joueur.personnage.gagner_niveaux(4)
	_joueur.inventaire.ajouter("epee")
	_joueur.equiper("arme", "epee")
	_joueur.inventaire.gagner_pieces(77)
	_auto.demander_sauvegarde()
	await _images(3)
	_verifier(_niveau_ecrit() == 5, "la partie d'avant est écrite")
	_joueur.personnage.definir_pv(0)
	await _images(20)
	var retour: Node = current_scene.get_node("Player/RetourAuSpawn")
	while noir and (retour._voile == null or retour._voile.color.a < 1.0):
		await process_frame
	_verifier(retour.en_cours() and not _joueur.personnage.est_vivant(), "la scène de la mort est en cours")
	if _auto.tout_perdu():
		_verifier(_niveau_ecrit() == 1, "la partie neuve est déjà écrite : même un plantage ne rend rien")


func _niveau_ecrit() -> int:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return int(lu["partie"]["joueur"]["personnage"]["niveau"]) if lu is Dictionary else -1


# Échap, avec la vraie touche.
func _ouvrir_le_menu() -> Node:
	for appui in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_ESCAPE
		e.keycode = KEY_ESCAPE
		e.pressed = appui
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await _images(2)
	var menu: Node = current_scene.get_node("MenuPause")
	_verifier(menu.est_ouvert() and paused, "Échap ouvre le menu")
	return menu


func _cliquer(menu: Node, texte: String) -> void:
	for bouton: Button in menu.find_children("*", "Button", true, false):
		if bouton.text == texte:
			bouton.pressed.emit()


func _verifier_au_retour(regle: String, chemin: String) -> void:
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	_verifier(get_first_node_in_group("ecran_mort") == null, "l'écran noir est parti avec la carte")
	await _ouvrir(regle)
	var perso: Personnage = _joueur.personnage
	_verifier(perso.obtenir_niveau() == 1 and perso.equipement.obtenir("arme") == ""
		and _joueur.inventaire.compter("epee") == 0 and _joueur.inventaire.pieces == (0 if regle == TOUT else 77),
		"%s, %s : niveau %d, arme « %s », %d pièces" % [regle, chemin, perso.obtenir_niveau(),
		perso.equipement.obtenir("arme"), _joueur.inventaire.pieces])
	_verifier(perso.est_vivant() and perso.obtenir_pv() == perso.obtenir_pv_max(), "debout, vie pleine")


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_quitter_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER

	for regle in [TOUT, NIVEAUX]:
		await _ouvrir(regle)
		for noir in [false, true]:
			print("\n-- %s : Échap, « Changer de carte », %s --" % [regle, "écran noir" if noir else "pendant la chute"])
			await _mourir(noir)
			_cliquer(await _ouvrir_le_menu(), "Changer de carte")
			await _verifier_au_retour(regle, "changer de carte")
		print("\n-- %s : fermer la fenêtre --" % regle)
		await _mourir()
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await _verifier_au_retour(regle, "fenêtre fermée")
		print("\n-- %s : Échap, puis fermer la fenêtre --" % regle)
		await _mourir()
		await _ouvrir_le_menu()
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await _verifier_au_retour(regle, "fenêtre fermée, menu ouvert")

	# « Quitter » arrête vraiment le jeu, à la fin de cette image : en dernier, sans
	# attendre, et pour une seule règle (l'autre : test_mort_tout_perdu.gd). La
	# carte sort de l'arbre comme à la fermeture.
	print("\n-- %s : Échap, « Quitter » --" % NIVEAUX)
	await _mourir()
	_cliquer(await _ouvrir_le_menu(), "Quitter")
	var carte := current_scene
	root.remove_child(carte)
	carte.free()
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))["partie"]["joueur"]
	_verifier(_niveau_ecrit() == 1 and lu["personnage"]["equipement"].get("arme", "") == ""
		and not lu["inventaire"].has("epee"), "niveau %d écrit, équipement perdu" % _niveau_ecrit())

	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
