extends SceneTree
## =============================================================================
## test_cartes.gd — Accueil, les deux cartes, leurs sauvegardes et le menu Échap
## =============================================================================
##   godot --headless --path . -s res://scripts/test_cartes.gd

const Cartes := preload("res://scripts/cartes.gd")
const Accueil := preload("res://scripts/accueil.gd")

const CHEMIN := "user://test_cartes.json"       # carte d'essai
const CHEMIN_JEU := "user://test_cartes_jeu.json"
const CHOIX := "user://test_cartes.cfg"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _aller(scene: String) -> Node:
	change_scene_to_file(scene)
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(5)
	return current_scene


# Les enfants de la carte, sans les nœuds nommés par le moteur.
func _noms_des_noeuds(carte: Node) -> Array:
	return carte.get_children().map(func(n) -> String: return String(n.name)).filter(
		func(nom: String) -> bool: return not nom.begins_with("@"))


func _echap() -> void:
	for presse in [true, false]:
		var evenement := InputEventKey.new()
		evenement.physical_keycode = KEY_ESCAPE
		evenement.keycode = KEY_ESCAPE
		evenement.pressed = presse
		root.push_input(evenement)
	await _images(3)


func _effacer() -> void:
	for chemin in [CHEMIN, CHEMIN_JEU, CHOIX]:
		for fichier in [chemin, chemin + ".precedent"]:
			if FileAccess.file_exists(fichier):
				DirAccess.remove_absolute(fichier)


func _lancer() -> void:
	_effacer()
	var sauvegarde: Node = root.get_node("Sauvegarde")
	var joueur: Node = root.get_node("Joueur")
	var personnage: Object = joueur.personnage

	print("\n-- Cartes --")
	_verifier(ProjectSettings.get_setting("application/run/main_scene") == Cartes.ACCUEIL,
		"le jeu démarre sur l'écran d'accueil")
	_verifier(sauvegarde.chemin_de("essai") == "user://sauvegarde.json"
		and sauvegarde.chemin_de("jeu") == "user://sauvegarde_jeu.json",
		"la partie déjà commencée reste celle de la carte d'essai")
	_verifier(Accueil.carte_demandee(["--carte=essai"]) == "essai"
		and Accueil.carte_demandee(["--debug"]) == ""
		and Accueil.carte_demandee(["--scenario=x.json"]) == "jeu"
		and Accueil.carte_demandee(["--carte=lune"]) == "",
		"ligne de commande : --carte= saute l'accueil")

	# Comme en jeu : ouvrir une carte lit et écrit sa partie.
	sauvegarde._automatique = true
	sauvegarde._autre_chemin = CHEMIN

	print("\n-- Accueil --")
	var accueil := await _aller(Cartes.ACCUEIL)
	accueil.chemin_choix = CHOIX
	_verifier(accueil.boutons["jeu"].text == "Carte de jeu"
		and accueil.boutons["essai"].text == "Carte d'essai"
		and accueil.boutons["jeanzantest"].text == "Jeanzantest", "trois boutons")
	_verifier(accueil.boutons["essai"].get_parent().get_node("Etat").text == "Nouvelle partie",
		"sans sauvegarde : « Nouvelle partie »")
	_verifier(accueil.boutons.values().any(func(b: Button) -> bool: return b.has_focus()),
		"un bouton a le clavier")

	print("\n-- Carte d'essai, puis carte de jeu --")
	accueil.choisir("essai")
	_verifier(accueil.chargement.visible and not accueil.menu.visible, "« Chargement… » affiché")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"]:
			break
	await _images(10)
	var essai := current_scene
	_verifier(essai.carte == "essai" and essai.has_node("Essais") and essai.has_node("Player")
		and essai.has_node("Terrain"), "la carte d'essai hérite du monde et ajoute Essais")
	var noeuds_essai := _noms_des_noeuds(essai)
	_verifier(essai.get_node("Minimap/ZoneMinimap/NomCarte").text == "Carte d'essai", "nom de la carte écrit")
	var essai_pose := essai.get_node("Essais").get_children().map(func(n) -> String: return String(n.name))
	joueur.inventaire.gagner_pieces(500)
	personnage.gagner_niveaux(3)
	joueur.quetes.accepter(Catalogue.lister_quetes()[0]["id"])
	var niveau: int = personnage.obtenir_niveau()

	print("\n-- Menu Échap --")
	var menu: Node = essai.get_node("MenuPause")
	var hud: Node = essai.get_node("Hud")
	hud._basculer_panneau(hud.panneau_sac)
	await _echap()
	_verifier(not menu.est_ouvert() and hud.panneau_ouvert == null, "Échap ferme d'abord le panneau")
	await _echap()
	_verifier(menu.est_ouvert() and paused, "puis ouvre le menu, jeu en pause")
	await _echap()
	_verifier(not menu.est_ouvert() and not paused, "Échap le referme")

	await _echap()
	menu.changer_de_carte()
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
			break
	await _images(10)
	accueil = current_scene
	accueil.chemin_choix = CHOIX
	var noeuds_accueil := root.get_children().map(func(n: Node) -> String: return String(n.name))
	_verifier(FileAccess.file_exists(CHEMIN) and not paused, "partie d'essai écrite en partant")
	_verifier(joueur.inventaire.pieces == 0 and personnage.obtenir_niveau() == 1
		and joueur.quetes.total_rendues() == 0 and joueur.personnage == personnage
		and not sauvegarde.actif, "le Joueur est remis à neuf, mêmes objets")
	_verifier(accueil.boutons["essai"].get_parent().get_node("Etat").text.begins_with("Niveau %d, jouée le " % niveau),
		"l'accueil annonce le niveau de la carte d'essai")
	_verifier(accueil.boutons["jeu"].get_parent().get_node("Etat").text == "Nouvelle partie",
		"la carte de jeu n'a rien reçu")

	var jeu := await _aller(Cartes.CARTES["jeu"]["scene"])
	_verifier(jeu.carte == "jeu" and not jeu.has_node("Essais"), "la carte de jeu n'a pas d'essais")
	_verifier(jeu.get_node("Minimap/ZoneMinimap/NomCarte").text == "Carte de jeu"
		and not jeu.has_node("Minimap/ZoneMinimap/BoutonEssais"), "son nom sous la minimap, sans bouton des essais")
	# La règle, pas le contenu du moment : le jeu est inclus dans l'essai.
	var absents := _noms_des_noeuds(jeu).filter(func(nom) -> bool: return nom not in noeuds_essai)
	_verifier(absents.is_empty(), "tout ce qui est sur la carte de jeu est sur la carte d'essai %s" % [absents])
	var doubles := _noms_des_noeuds(jeu).filter(func(nom) -> bool: return essai_pose.has(nom))
	_verifier(doubles.is_empty(), "aucun essai en double sur la carte de jeu %s" % [doubles])
	_verifier(joueur.inventaire.pieces == 0 and personnage.obtenir_niveau() == 1,
		"ni pièces ni niveaux de l'essai")
	joueur.inventaire.gagner_pieces(7)
	await _aller(Cartes.ACCUEIL)
	# Les noms, pas leur nombre : l'histoire s'en va exprès sur la carte de jeu, il y en a donc un de moins.
	var en_trop := root.get_children().map(func(n: Node) -> String: return String(n.name)).filter(
		func(nom: String) -> bool: return nom not in noeuds_accueil)
	_verifier(FileAccess.file_exists(CHEMIN_JEU) and en_trop.is_empty(), "retour : partie de jeu écrite, aucun nœud en trop %s" % [en_trop])

	await _aller(Cartes.CARTES["essai"]["scene"])
	_verifier(joueur.inventaire.pieces == 500 and personnage.obtenir_niveau() == niveau,
		"la carte d'essai retrouve sa partie")
	await _aller(Cartes.ACCUEIL)
	await _aller(Cartes.CARTES["jeu"]["scene"])
	_verifier(joueur.inventaire.pieces == 7, "la carte de jeu retrouve la sienne")
	await _aller(Cartes.ACCUEIL)

	accueil = current_scene
	accueil.chemin_choix = CHOIX
	var fichier := ConfigFile.new()
	fichier.set_value("accueil", "carte", "jeu")
	fichier.save(CHOIX)
	_verifier(accueil.dernier_choix() == "jeu", "le dernier choix est retenu")

	_effacer()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
