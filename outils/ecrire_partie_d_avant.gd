extends SceneTree
## =============================================================================
## ecrire_partie_d_avant.gd — La fausse partie de scripts/parties_d_essai/
## =============================================================================
## Déjà fait, à ne pas rejouer sur le jeu d'aujourd'hui : elle doit venir d'un jeu
## d'AVANT les métiers et les classes au choix. Joué sur la version 675a0c361 de main,
## carte d'essai ouverte pour de vrai :
##   godot --headless --path . -s res://outils/ecrire_partie_d_avant.gd -- --sortie=partie.json
## Un héros inventé, niveau 30, avec un peu de tout : équipement, pièce enchantée, coffre,
## talents, maison, quête, objet jeté, objets protégés. test_partie_d_avant.gd la relit.
## Un seul nombre a été changé ensuite, la vie : 4087 au lieu de 4904. C'est ce que ce même
## jeu écrit quand il la relit après un nouveau lancement : la vie que donne un talent n'y est
## pas encore comptée.

const Butin := preload("res://scripts/butin.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const CHEMIN := "user://ecrire_partie_d_avant.json"


func _initialize() -> void:
	_ecrire.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _exiger(condition: bool, quoi: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + quoi)
	if not condition:
		quit(1)


func _ecrire() -> void:
	Catalogue.choisir_reglages("essai")
	_exiger(not Catalogue.systeme_actif("metiers") and not Catalogue.systeme_actif("classes_jouables"),
		"un jeu d'avant les métiers et les classes")
	var joueur := root.get_node("Joueur")
	var sauvegarde := root.get_node("Sauvegarde")
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	sauvegarde.chemin = CHEMIN
	sauvegarde.demarrer()
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	await _images(10)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	while not Navigation.pour(scene).est_prete():
		await _images(10)

	joueur.personnage.gagner_niveaux(29)
	joueur.inventaire.gagner_pieces(1234567)
	for quoi: Array in [["epee", "rare"], ["ecu", "epique"], ["casque", "peu_commun"], ["cuirasse", "commun"],
			["bottes", "legendaire"], ["anneau_vie", "rare"]]:
		var cle := Butin.au_niveau(joueur, quoi[0], quoi[1])
		joueur.inventaire.ajouter(cle)
		_exiger(joueur.equiper(Catalogue.obtenir_objet(quoi[0])["emplacement"], cle), "équipé : %s" % cle)
	var sacrifice := Butin.au_niveau(joueur, "hache", "commun")
	joueur.inventaire.ajouter(sacrifice)
	_exiger(Enchantements.enchanter(joueur, "arme", "brulure", sacrifice) == "", "épée enchantée")
	var gardee := Butin.au_niveau(joueur, "arc", "epique")
	joueur.inventaire.ajouter(gardee)
	joueur.inventaire.proteger(gardee)
	joueur.inventaire.ajouter("potion_vie", 7)
	joueur.poser_dans_barre(0, "potion_vie")
	joueur.inventaire.ajouter("buche", 60)
	joueur.inventaire.ajouter("pierre", 60)
	sauvegarde.coffre.ajouter("baton:epique:12")
	sauvegarde.coffre.ajouter("buche", 25)
	var mis := 0
	for essai in 30:
		for talent: Dictionary in joueur.talents.talents():
			if joueur.talents.refus(talent["id"]) == "" and joueur.talents.mettre(talent["id"]):
				mis += 1
	_exiger(mis > 5, "%d points de talents" % mis)
	var chantier: Node = scene.get_node("Construction")
	var poses := 0
	for x in range(-12, 13):
		for z in range(-12, 13):
			if poses < 3 and chantier.refus("sol", Plan.sol(Vector2i(x, z))) == "" and chantier.poser("sol", Plan.sol(Vector2i(x, z))):
				poses += 1
	_exiger(poses == 3, "trois dalles de maison")
	var quete: EtatQuete = joueur.quetes.enregistrer_quete("quete_squelettes", 3)
	quete.commencer()
	quete.avancer_etape()
	sauvegarde.au_sol.append({"cle": "potion_vie", "quantite": 2, "position": [4.0, 0.2, 4.0]})
	joueur.personnage.restaurer_tout()
	await _images(10)
	scene.free()  # quitter la carte écrit la partie
	await process_frame
	# Relue et requittée une fois par ce même jeu : la relecture recalcule la vie, et ce qui
	# était en l'air se pose. Ce qui changerait ensuite viendrait d'un jeu plus récent.
	sauvegarde.demarrer()
	scene = load("res://scenes/essai.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _images(60)
	scene.free()
	await process_frame
	var ecrite = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	_exiger(ecrite is Dictionary and ecrite["partie"]["joueur"]["personnage"]["niveau"] == 30, "partie écrite en quittant")
	var sortie := "res://partie_d_avant.json"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--sortie="):
			sortie = argument.trim_prefix("--sortie=")
	_exiger(DirAccess.copy_absolute(CHEMIN, sortie) == OK, "copiée dans %s" % sortie)
	quit()
