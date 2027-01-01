extends SceneTree
## =============================================================================
## test_vrai_siege.gd — Le vrai siège se joue avec le héros du joueur, et sa mort est la vraie
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_vrai_siege.gd
## Sauvegarde.partir_en_visite("grand_siege") : même héros, même fichier. On y va et on revient, on
## y prend l'objet du coffre, on y meurt (relevé sur place : test_mort_au_siege.gd), on fuit, le jeu s'arrête net. Le siège d'essai, celui du
## menu, a son propre fichier, qui ne doit pas bouger (l'inverse : test_quitter_le_siege.gd).
## N'écrit que dans des fichiers à lui, effacés à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const FICHIER := "user://test_siege_quitter.json"
const ICI := Vector3(20.0, 0.5, -45.0)
const JETE := {"cle": "hache", "quantite": 1, "position": [18.0, 0.3, -44.0]}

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


func _attendre(carte: String) -> void:
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and current_scene.is_node_ready():
			break
	await _pas(90)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _partie() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FICHIER)).get("partie", {})


func _au_chateau() -> void:
	var place: Array = load("res://scripts/retour_au_spawn.gd").regles()["chateau"]["essai"]
	var ici: Vector3 = current_scene.get_node("Player").global_position
	_verifier(Vector2(ici.x - place[0], ici.z - place[2]).length() < 4.0, "au château, en %s" % ici.snappedf(0.1))


# Une partie connue sur la carte d'essai : niveau 7, 123 pièces, une hache au sol, un lieu avancé.
func _commencer() -> void:
	_auto.visite = {}
	for fichier: String in [FICHIER, FICHIER + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	await _ouvrir("essai")
	_joueur.reinitialiser()
	_joueur.personnage.gagner_niveaux(6)
	_joueur.inventaire.gagner_pieces(123)
	_auto.au_sol = [JETE.duplicate(true)]
	_auto.lieux["essai_du_siege"] = {"etape": "commence", "memoire": {"n": 3}}
	current_scene.get_node("Player").global_position = ICI
	await _pas(30)


func _partir() -> Node3D:
	_verifier(_auto.partir_en_visite("grand_siege"), "il part au siège")
	await _attendre("grand_siege")
	_verifier(_auto.en_visite() and _auto.chemin == FICHIER and _joueur.personnage.obtenir_niveau() == 7 and _joueur.inventaire.pieces == 123,
		"c'est le même héros : niveau %d, %d pièces, sans rien de donné" % [_joueur.personnage.obtenir_niveau(), _joueur.inventaire.pieces])
	return current_scene.nuit


func _assaut(nuit: Node3D) -> void:
	nuit._passer(nuit.Acte.ECHELLES)
	nuit._attente_echelle = 100000.0
	await _pas(60)


# Les moments du siège que lance un bouton « Y aller » de la liste « À tester ».
func _moments_des_boutons() -> Array[String]:
	var moments: Array[String] = []
	for ligne: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/a_tester.json"))["listes"]["grand_siege"]["lignes"]:
		var commande := str(ligne.get("commande", ""))
		if commande.begins_with("/nuit ") and not commande.trim_prefix("/nuit ") in moments:
			moments.append(commande.trim_prefix("/nuit "))
	return moments


# Pendant la nuit de l'histoire, chaque bouton refuse, dit pourquoi et où essayer, et l'écrit au journal.
func _chaque_moment_refuse(nuit: Node3D) -> void:
	var lignes: Array[String] = []
	var ecouter := func(l: String) -> void: lignes.append(l)
	root.get_node("Debug").ligne_notee.connect(ecouter)
	var heure: float = nuit.heure
	var moments := _moments_des_boutons()
	_verifier(moments.size() >= 7, "les moments de la liste « À tester » : %s" % ", ".join(moments))
	for nom: String in moments:
		var dit := Commandes.executer("/nuit " + nom)
		_verifier("cette nuit compte" in dit and "« %s » sur l'écran d'accueil" % Cartes.CARTES["grand_siege"]["nom"] in dit, "/nuit %s : « %s »" % [nom, dit])
		_verifier(lignes.any(func(l: String) -> bool: return "[siege]" in l and "moment « %s » refusé" % nom in l), "au journal : %s refusé" % nom)
	_verifier(nuit.vraie_mort() and absf(nuit.heure - heure) < 1.0, "la nuit de l'histoire n'a pas bougé, elle compte toujours")
	root.get_node("Debug").ligne_notee.disconnect(ecouter)


# Le chemin que dit le refus : la nuit finie, « Le grand siège » de l'écran d'accueil.
func _le_chemin_indique() -> void:
	_verifier(Cartes.CARTES["grand_siege"].get("menu", true), "« %s » est sur l'écran d'accueil" % Cartes.CARTES["grand_siege"]["nom"])
	await _ouvrir("grand_siege")
	for nom: String in _moments_des_boutons():
		var dit := Commandes.executer("/nuit " + nom)
		_verifier("La nuit repart : %s" % nom in dit, "de l'accueil, /nuit %s : « %s »" % [nom, dit])
		await _pas(10)
	_verifier(not _auto.en_visite(), "un siège d'essai, pas celui de l'histoire")


func _sa_carte_l_attend(quand: String) -> void:
	var partie := _partie()
	var p: Dictionary = partie["position"]
	_verifier(Vector2(p["x"], p["z"]).distance_to(Vector2(ICI.x, ICI.z)) < 1.5 and partie.get("au_sol", []).size() == 1
		and partie.get("lieux", {}).has("essai_du_siege"), "%s, sa place, ses objets au sol et ses lieux sont dans la partie" % quand)


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_siege_quitter_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER

	print("\n-- Le siège d'essai, du menu --")
	var du_menu: String = _auto.chemin_de("grand_siege")
	await _ouvrir("grand_siege")
	_verifier(not _auto.en_visite() and _auto.chemin == du_menu and _joueur.personnage.obtenir_niveau() == 60, "un héros à part, dans un fichier à part")
	await _pas(10)
	_auto.conclure()
	await _ouvrir("essai")
	var empreinte := FileAccess.get_md5(du_menu)

	print("\n-- Aller, gagner, revenir --")
	await _commencer()
	var nuit := await _partir()
	_verifier(_auto.au_sol.is_empty() and _auto.lieux.is_empty(), "rien de sa carte ne traîne au siège")
	_chaque_moment_refuse(nuit)
	_auto._sauvegarder_partie()
	_sa_carte_l_attend("pendant le siège")
	nuit._voir_l_aube()
	await _pas(60 * (int(nuit.reglages["recompense"]["apres_s"]) + 2))
	var cle: String = nuit.coffre.objets[0]
	nuit.coffre.fenetre.pris.emit({}, cle)
	await _pas(5)
	get_first_node_in_group("terminal").lancer("/lieu essai", "test")
	await _attendre("essai")
	_verifier(not _auto.en_visite() and _joueur.inventaire.possede(cle) and _joueur.inventaire.pieces == 123, "de retour avec ce qu'il a pris : %s" % cle)
	_verifier(current_scene.get_node("Player").global_position.distance_to(ICI) < 2.0 and _auto.au_sol.size() == 1 and _auto.lieux.has("essai_du_siege"),
		"là d'où il est parti, sa carte comme avant")

	print("\n-- Y mourir --")
	var pertes := [0]
	_auto.partie_perdue.connect(func() -> void: pertes[0] += 1)
	await _commencer()
	nuit = await _partir()
	await _assaut(nuit)
	_joueur.personnage.modifier_pv(-_joueur.personnage.obtenir_pv())
	for i in 60 * 40:
		await physics_frame
		if get_first_node_in_group("ecran_mort") == null and _joueur.personnage.est_vivant() and nuit.attente():
			break
	_verifier(pertes[0] == 0 and _auto.en_visite() and nuit == current_scene.nuit and _joueur.personnage.obtenir_niveau() == 7 and _joueur.inventaire.pieces == 123,
		"une vraie mort : le même héros, rien de perdu, toujours dans la gorge (niveau %d, %d pièces)" % [_joueur.personnage.obtenir_niveau(), _joueur.inventaire.pieces])
	_verifier(nuit.attente() and nuit.vraie_mort() and _joueur.personnage.est_vivant(), "debout, la nuit recommence, et elle compte")
	_verifier(not _auto.quitter_tue and not _partie().has("quitter_tue"), "rien à payer de plus")
	_auto._sauvegarder_partie()
	_sa_carte_l_attend("après cette mort")

	for coupure: bool in [false, true]:
		print("\n-- %s --" % ("Le jeu s'arrête net en plein assaut" if coupure else "Fuir en plein assaut, par le menu"))
		await _commencer()
		nuit = await _partir()
		await _assaut(nuit)
		_verifier(_auto.quitter_tue, "quitter tuerait")
		_auto._sauvegarder_partie()
		var comme_avant := FileAccess.get_file_as_string(FICHIER)
		current_scene.get_node("MenuPause").changer_de_carte()
		for i in 600:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == Cartes.ACCUEIL:
				break
		if coupure:  # le fichier est resté comme pendant l'assaut
			var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
			fichier.store_string(comme_avant)
			fichier.close()
		await _ouvrir("essai")
		_verifier(_joueur.inventaire.pieces == 123 and _joueur.personnage.est_vivant(), "rouvert : rien n'est perdu (%d pièces)" % _joueur.inventaire.pieces)
		_verifier(int(_joueur.histoire.depart.get("fois", 0)) == (0 if coupure else 1), "la quête est à refaire s'il a fui, pas après une panne")
		_au_chateau()

	_verifier(FileAccess.get_md5(du_menu) == empreinte, "le siège d'essai n'a pas bougé, octet pour octet")

	print("\n-- La nuit finie, le chemin que dit le refus --")
	await _le_chemin_indique()
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
