extends SceneTree
## =============================================================================
## test_sans_hache.gd — Jeanzantest : ni hache de bûcheron, ni coupe des arbres
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sans_hache.gd
## Une partie neuve n'en a pas, Gaspard n'en vend pas. Une sauvegarde qui en a partout
## s'ouvre sans rien perdre d'autre.

const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_sans_hache.json"
const ECRIT := "user://test_sans_hache_jeanzantest.json"
const HACHE := "hache_bucheron"

var _echecs := 0
var _auto: Node
var _joueur: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_sans_hache_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	await _une_partie_neuve()
	await _une_ancienne_sauvegarde()
	_les_textes()
	_la_carte_d_essai()
	_auto.actif = false
	_nettoyer()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _nettoyer() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with("test_sans_hache"):
			DirAccess.remove_absolute("user://" + fichier)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _aller(scene: String) -> void:
	change_scene_to_file(scene)
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
			break
	await _images(12)


# Partout où un objet peut être : sac, porté, barre, cadeaux, étal, rachats, coffre, sol.
func _tout() -> String:
	return JSON.stringify([_joueur.vers_dictionnaire(), _auto.coffre.cases(), _auto.au_sol])


func _l_etal() -> Dictionary:
	var boutique := current_scene.get_node("Boutique")
	boutique.ouvrir(current_scene.get_node("Pnjs/Gaspard"))
	boutique.fermer()
	return _joueur.marchand.stock


func _une_partie_neuve() -> void:
	print("\n-- Une partie neuve --")
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_verifier(not Catalogue.systeme_actif("bois") and not current_scene.has_node("Bucheron"), "aucun arbre ne se coupe")
	_verifier(not HACHE in _tout() and _joueur.inventaire.vers_dictionnaire().is_empty(), "le sac est vide, sans hache %s" % [_joueur.inventaire.vers_dictionnaire()])
	var etal := _l_etal()
	_verifier(not etal.is_empty() and not etal.has(HACHE), "Gaspard n'en vend pas %s" % [etal.keys()])


func _une_ancienne_sauvegarde() -> void:
	print("\n-- Une sauvegarde qui a des haches partout --")
	_auto.conclure()
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	var lu: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ECRIT))
	var joueur: Dictionary = lu["partie"]["joueur"]
	joueur["inventaire"] = {HACHE: 2, "potion_vie": 5, "epee:rare": 1}
	joueur["pieces"] = 777
	joueur["cadeaux"] = [HACHE]
	joueur["proteges"] = [HACHE, "epee:rare"]
	joueur["barre_objets"] = [HACHE, "potion_vie", "", "", "", ""]
	joueur["marchand"]["stock"] = {HACHE: 1, "potion_vie": 3}
	joueur["marchand"]["rachats"] = [{"cle": HACHE, "quantite": 1, "prix": 5}, {"cle": "arc:rare", "quantite": 1, "prix": 9}]
	lu["compte"]["coffre"] = [{"cle": HACHE, "quantite": 1}, {"cle": "dague:rare", "quantite": 1}]
	lu["partie"]["au_sol"] = [{"cle": HACHE, "quantite": 1, "position": [-110.0, 0.5, 60.0]},
		{"cle": "ecu:rare", "quantite": 1, "position": [-112.0, 0.5, 60.0]}]
	FileAccess.open(ECRIT, FileAccess.WRITE).store_string(JSON.stringify(lu))
	await _aller(Cartes.CARTES["jeanzantest"]["scene"])
	_verifier(_auto.actif and not HACHE in _tout(), "elle s'ouvre, et il n'y en a plus une seule")
	_verifier(_joueur.inventaire.vers_dictionnaire() == {"potion_vie": 5, "epee:rare": 1} and _joueur.inventaire.pieces == 777, "le sac et l'or")
	_verifier(_joueur.barre_objets == ["", "potion_vie", "", "", "", ""], "la barre garde ses places %s" % [_joueur.barre_objets])
	_verifier(_auto.coffre.cases().size() == 2 and _auto.coffre.cases()[1]["cle"] == "dague:rare", "le coffre aussi")
	_verifier(_auto.au_sol.size() == 1 and _auto.au_sol[0]["cle"] == "ecu:rare", "ce qui était par terre")
	_verifier(_joueur.marchand.rachats.size() == 1 and _joueur.marchand.rachats[0]["cle"] == "arc:rare", "ce qu'on peut racheter")
	_verifier(not _l_etal().has(HACHE), "l'étal après une visite")
	_verifier(not Array(DirAccess.get_files_at("user://")).any(func(nom: String) -> bool:
		return nom.begins_with("test_sans_hache") and ".abime" in nom), "rien n'est jugé abîmé")
	_auto.conclure()
	_verifier(not HACHE in FileAccess.get_file_as_string(ECRIT), "le fichier n'en a plus non plus")


# Ce que disent les gens, et ce que demandent les quêtes.
func _les_textes() -> void:
	print("\n-- Les textes --")
	var fautes := []
	# « Bûcher » est un autre mot : un feu d'alarme de la carte d'essai, rien à couper.
	# « L'orée du bois » est un endroit, « un corps de bois » une matière : rien à couper non plus.
	var mots := RegEx.create_from_string("(?i)b[uû]cheron|b[uû]che(?!rs?\\b)|couper|(?<!\\borée du )(?<!\\bcorps de )(?<!\\ben )\\bbois\\b")
	var interdits := ["le bûcheron", "des bucherons", "une bûche", "dix bûches", "une buche", "couper un arbre", "du bois",
		"Rapporte-moi du bois", "dix tas de bois", "ton bois"]
	var permis := ["Garde un bûcher d'alarme, sept bûchers", "Ils sont trois, à l'orée du bois.", "Un corps de bois, peint en bois."]
	_verifier(interdits.all(func(mot: String) -> bool: return mots.search(mot) != null)
		and permis.all(func(phrase: String) -> bool: return mots.search(phrase) == null),
		"les mots cherchés, sans confondre bûche et bûcher, ni du bois à couper et l'orée du bois")
	for chemin: String in ["luthien.json", "quetes.json", "essai/quetes.json", "jeanzantest/quetes.json",
			"pnjs.json", "essai/pnjs.json", "jeanzantest/pnjs.json"]:
		var texte := FileAccess.get_file_as_string("res://scripts/bdd/data/" + chemin)
		for trouve in mots.search_all(texte):
			fautes.append("%s : %s" % [chemin, texte.substr(maxi(trouve.get_start() - 40, 0), 90)])
	_verifier(fautes.is_empty(), "ni bûcheron ni bois à couper, chez personne et dans aucune quête %s" % [fautes])


func _la_carte_d_essai() -> void:
	print("\n-- La carte d'essai --")
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif("bois") and Catalogue.reglages_butin()["fournis"]["bois"] == [HACHE]
		and Catalogue.reglages_marchand()["toujours"]["bois"] == [HACHE] and Catalogue.reglages_butin().get("retires", []).is_empty(),
		"elle garde sa hache et ses arbres à couper")
