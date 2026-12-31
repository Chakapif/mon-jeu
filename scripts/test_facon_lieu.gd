extends SceneTree
## =============================================================================
## test_facon_lieu.gd — /facon et /style disent ce qui marche ici ; /lieu va d'une carte à l'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_facon_lieu.gd
## Carte d'essai : /facon seul et une façon inconnue donnent la liste en une phrase, sans le
## fusil tant que le héros ne l'a pas eu ; /style y mène à /facon. « /lieu orage orage » passe
## comme « /lieu orages orage ». Du grand siège, « /lieu base » (le château) ouvre la carte d'essai, puis
## y va ; arrivé dans un monde, il repart vers un autre sans revenir. N'écrit que dans des fichiers à lui, effacés à la fin. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Aide := preload("res://scripts/aide_commandes.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const FICHIER := "user://test_facon_lieu.json"
const FUSIL := "fusil_du_futur"

var _echecs := 0
var _auto: Node
var _joueur: Node
var _journal: Array[String] = []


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
		if fichier.begins_with("test_facon_lieu"):
			DirAccess.remove_absolute("user://" + fichier)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _arriver(carte)


func _arriver(carte: String) -> void:
	var scene: String = Cartes.CARTES[carte]["scene"]
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _pas(90)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _ligne(debut: String) -> String:
	for i in range(_journal.size() - 1, -1, -1):
		if debut in _journal[i]:
			return _journal[i]
	return ""


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _journal.append(ligne))
	_nettoyer()
	_auto.chemin_carnet = "user://test_facon_lieu_manches.cfg"
	_auto._automatique = true
	_auto._autre_chemin = FICHIER
	await _ouvrir("essai")
	_joueur.reinitialiser()
	await _pas(5)
	_tester_les_facons()
	_tester_style()
	_tester_l_etape()
	await _tester_d_un_monde_a_l_autre()
	await _tester_d_une_autre_carte()
	_auto.actif = false
	_nettoyer()
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_les_facons() -> void:
	print("\n-- /facon dit ce qui marche ici --")
	var seul := Commandes.executer("/facon")
	_verifier("/facon tisseombre" in seul and "/facon normal" in seul and not "soldat" in seul and not "\n" in seul,
		"/facon seul, en une phrase : %s" % seul)
	for mot: String in ["mage", "archer"]:
		var dit := Commandes.executer("/facon " + mot)
		_verifier(("« %s »" % mot) in dit and "/facon tisseombre" in dit and not "soldat" in dit and not "\n" in dit,
			"/facon %s : %s" % [mot, dit])
	_joueur.inventaire.ajouter(FUSIL, 1)
	var avec := Commandes.executer("/facon")
	_verifier("/facon soldat" in avec, "le fusil au sac : la façon du fusil est nommée (%s)" % avec)
	_joueur.inventaire.retirer(FUSIL, 1)
	_verifier(not "soldat" in Commandes.executer("/facon"), "sans fusil, elle se tait de nouveau")


func _tester_style() -> void:
	print("\n-- /style mène à /facon sur cette carte --")
	_verifier(not Aide.marche_ici("style") and Aide.corriger("/style mage") == "/facon mage" and Aide.corriger("/style") == "/facon",
		"« /style mage » se lit « /facon mage » (%s)" % Aide.corriger("/style mage"))
	var chat := get_first_node_in_group("terminal")
	var mage: String = chat.lancer("/style mage", "test")
	_verifier("/facon tisseombre" in mage and not "\n" in mage, "/style mage dit quoi taper : %s" % mage)
	var tisse: String = chat.lancer("/style tisseombre", "test")
	var facons: Node = current_scene.find_child("FaconsDeJouer", true, false)
	_verifier("C'est fait" in tisse and facons.en_cours == "tisseombre", "/style tisseombre fait comme /facon tisseombre : %s" % tisse)
	Commandes.executer("/facon normal")
	_verifier(facons.en_cours == "", "/facon normal rend le héros")


func _tester_l_etape() -> void:
	print("\n-- Une étape après un autre nom du lieu --")
	var dit := Commandes.executer("/lieu orage orage")
	_verifier("étape « orage »" in dit, "/lieu orage orage : %s" % dit)
	dit = Commandes.executer("/lieu cercle calme")
	_verifier("étape « calme »" in dit, "/lieu cercle calme : %s" % dit)
	dit = Commandes.executer("/lieu orages calme")
	_verifier("étape « calme »" in dit, "et toujours par son id : %s" % dit)


func _attendre_le_monde(passage: Node, nom: String) -> void:
	for i in 60 * 10:
		await physics_frame
		if passage.nom == nom and not passage._en_route:
			break
	await _pas(10)


func _tester_d_un_monde_a_l_autre() -> void:
	print("\n-- Arrivé dans un monde, il repart vers un autre --")
	var heros: CharacterBody3D = current_scene.get_node("Player")
	var depart := heros.global_position
	var passage: Node = PassageMonde.de(heros)
	var chat := get_first_node_in_group("terminal")
	Catalogue.forcer_systeme("arene_vide", true)  # en réserve : un monde sans combat, pour l'essai du passage
	chat.lancer("/monde arene_vide", "test")
	await _attendre_le_monde(passage, "arene_vide")
	_verifier(passage.nom == "arene_vide", "dans l'arène à la dérive")
	var dit: String = chat.lancer("/lieu clairiere", "test")
	await _attendre_le_monde(passage, "clairiere")
	_verifier(passage.nom == "clairiere" and not "déjà en voyage" in dit, "de là, /lieu clairiere y va tout droit : %s" % dit)
	passage.revenir(heros)
	await _attendre_le_monde(passage, "")
	_verifier(passage.nom == "" and heros.global_position.distance_to(depart) < 3.0,
		"le retour ramène là d'où il était parti de la carte (à %.1f m)" % heros.global_position.distance_to(depart))


func _tester_d_une_autre_carte() -> void:
	print("\n-- Du grand siège, /lieu base --")
	await _ouvrir("grand_siege")
	for nom: String in ["chateau", "base", "cour", "marche"]:
		var la_bas: Dictionary = EmmeneMoi._sur_l_autre_carte(self, nom)
		_verifier(not la_bas.is_empty() and la_bas["carte"]["carte"] == "essai" and la_bas["lieu"]["id"] == ("marche" if nom == "marche" else "chateau"),
			"du siège, « %s » est un lieu de la carte d'essai" % nom)
	_verifier(EmmeneMoi._sur_l_autre_carte(self, "essai").is_empty() and "carte d'essai" in Commandes.executer("/lieu"),
		"/lieu essai reste le retour, et la liste ne change pas")
	var dit: String = get_first_node_in_group("terminal").lancer("/lieu base", "test")
	_verifier("carte d'essai" in dit and "château" in dit and not "\n" in dit, "une phrase dit ce qui se passe : %s" % dit)
	await _arriver("essai")
	for i in 60 * 5:
		await physics_frame
		if _ligne("carte rechargée, /lieu chateau") != "" or _ligne("/lieu chateau oubliée") != "":
			break
	var arrive := _ligne("carte rechargée, /lieu chateau")
	_verifier("Tu es au château" in arrive, "la carte d'essai ouverte, il est au château : %s" % arrive)
