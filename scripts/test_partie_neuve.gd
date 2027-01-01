extends SceneTree
## =============================================================================
## test_partie_neuve.gd — Sur Jeanzantest, chaque partie repart de zéro, coffre compris
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_partie_neuve.gd
## La mort, le château tombé et la victoire, à travers le vrai fichier. Seul le record
## des vagues reste. Quitter puis reprendre ne perd rien.

const Cartes := preload("res://scripts/cartes.gd")
const FICHIER := "user://test_partie_neuve.json"
const ECRIT := "user://test_partie_neuve_jeanzantest.json"
const QUETE := "quete_vagues"
const RECORD := {"victoire": false, "vague": 2, "tues": 12, "temps_s": 90.0, "foule": 4}

var _echecs := 0
var _auto: Node
var _joueur: Node
var _neuve := {}  # ce qu'a une toute première partie


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_auto = root.get_node("Sauvegarde")
	_joueur = root.get_node("Joueur")
	_nettoyer()
	_auto.chemin_carnet = "user://test_partie_neuve_manches.cfg"
	_auto._automatique = true  # comme en jeu, dans ce fichier
	_auto._autre_chemin = FICHIER
	await _ouvrir()
	_neuve = _etat()

	await _une_ancienne_sauvegarde()
	await _quitter_et_reprendre()
	await _finir("la mort", func() -> void: _joueur.personnage.definir_pv(0), "Tué par", 4)
	await _finir("le château tombe", func() -> void:
		current_scene.get_node("Player/CombatJoueur").tuer(true, "chute du château"), "Le château est tombé", 6)
	await _fermer_devant_l_ecran()
	await _la_victoire()
	_les_autres_cartes()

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
		if fichier.begins_with("test_partie_neuve"):
			DirAccess.remove_absolute("user://" + fichier)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _ouvrir() -> void:
	paused = false
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	await _attendre_la_carte()


func _attendre_la_carte(ancienne: Node = null) -> void:
	for i in 1800:
		await process_frame
		if current_scene != null and current_scene != ancienne and current_scene.is_node_ready() and current_scene.has_node("Vagues"):
			break
	await _images(12)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


# Comme fermer le jeu puis le relancer : l'accueil ne garde rien en mémoire.
func _relancer() -> void:
	paused = false
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(20)
	await _ouvrir()


# Tout ce qu'a le héros. La graine des vagues est tirée au hasard, la vie se régénère.
func _etat() -> Dictionary:
	var etat: Dictionary = _joueur.vers_dictionnaire()
	etat["assaut"].erase("graine")
	etat.erase("attentes")  # elles baissent pendant le test, voir _fichier_neuf()
	for cle in ["points_de_vie", "mana"]:
		etat["personnage"].erase(cle)
	etat["coffre"] = _auto.coffre.vers_dictionnaire()
	etat["au_sol"] = _auto.au_sol.size()
	return JSON.parse_string(JSON.stringify(etat))


func _ecarts(avant: Dictionary, apres: Dictionary) -> Array:
	return avant.keys().filter(func(cle: String) -> bool: return avant[cle] != apres.get(cle)).map(
		func(cle: String) -> String: return "%s : %s au lieu de %s" % [cle, apres.get(cle), avant[cle]])


func _lire() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(ECRIT))


# De quoi remplir chaque endroit où une partie peut laisser quelque chose.
func _enrichir(vague: int) -> void:
	_joueur.personnage.definir_niveau(14)
	for cle: String in ["cuirasse:rare", "epee:epique"]:
		_joueur.inventaire.ajouter(cle)
	_joueur.equiper("torse", "cuirasse:rare")
	_joueur.inventaire.ajouter("potion_vie", 9)
	_joueur.inventaire.gagner_pieces(54321)
	_joueur.poser_dans_barre(0, "potion_vie")
	_joueur.marchand.stock = {"hache:legendaire": 1}
	_joueur.marchand.cycle = 3
	_joueur.marchand.rachats = [{"cle": "arc:legendaire", "quantite": 1, "prix": 5}]
	_joueur.cadeaux.append("arc")
	_joueur.attentes = {"potion_mana": 20.0}
	_joueur.bisous = 2
	_joueur.ameliorations.charger_dictionnaire({"acquises": {"vie": 2}, "paliers_choisis": 2})
	_joueur.quetes.passer("quete_premiers_os")
	_joueur.assaut.prochaine = vague + 1
	_joueur.assaut.tues = 40 * vague
	_joueur.assaut.temps_s = 300.0
	_auto.coffre.ajouter("dague:legendaire")
	_auto.au_sol = [{"cle": "ecu:rare", "quantite": 1, "position": [-110.0, 0.5, 60.0]}]
	_auto.compte["cethiel_battu"] = {"total": 1, "premiere": {}}
	await _images(6)


func _tout_est_neuf(comment: String, vague: int) -> void:
	var ecarts := _ecarts(_neuve, _etat())
	_verifier(ecarts.is_empty(), "%s : comme une toute première partie %s" % [comment, ecarts])
	_verifier(_joueur.personnage.est_vivant() and _joueur.marchand.rachats.is_empty() and _auto.coffre.cases().is_empty(),
		"plus rien à racheter, le coffre est vide")
	_verifier(_auto.compte.keys() == ["record_vagues"] and int(_auto.compte["record_vagues"]["vague"]) == vague,
		"seul reste le record, vague %d : %s" % [vague, _auto.compte])


func _fichier_neuf(vague: int) -> bool:
	var lu := _lire()
	var joueur: Dictionary = lu["partie"]["joueur"]
	return joueur["pieces"] == 0.0 and joueur["marchand"]["rachats"].is_empty() and joueur["personnage"]["niveau"] == 1.0 \
		and not joueur.has("attentes") and not lu["partie"].has("au_sol") and lu["compte"].keys() == ["record_vagues"] and int(lu["compte"]["record_vagues"]["vague"]) == vague


func _attendre_l_ecran() -> Node:
	for i in 900:
		await physics_frame
		var ecran = current_scene.get_node("Vagues")._ecran
		if ecran != null and ecran.est_ouvert():
			return ecran
	return null


# --- Les cas ---------------------------------------------------------------------

func _une_ancienne_sauvegarde() -> void:
	print("\n-- Une sauvegarde d'avant : elle s'ouvre avec tout --")
	await _enrichir(3)
	_auto.compte["record_vagues"] = RECORD.duplicate()
	var avant := _etat()
	_auto.conclure()
	await _relancer()
	var ecarts := _ecarts(avant, _etat())
	_verifier(ecarts.is_empty() and _joueur.inventaire.pieces == 54321, "rien n'a changé %s" % [ecarts])


func _quitter_et_reprendre() -> void:
	print("\n-- Quitter puis reprendre --")
	var avant := _etat()
	for tour in 2:
		_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		await _relancer()
	var ecarts := _ecarts(avant, _etat())
	_verifier(ecarts.is_empty() and _auto.coffre.possede("dague:legendaire"), "deux fois de suite, rien de perdu %s" % [ecarts])


func _finir(comment: String, action: Callable, cause: String, vague: int) -> void:
	print("\n-- Fin de partie : %s --" % comment)
	await _enrichir(vague)
	var carte := current_scene
	action.call()
	_verifier(_fichier_neuf(vague), "le fichier est neuf tout de suite, record compris")
	var ecran := await _attendre_l_ecran()
	var texte: String = ecran.texte() if ecran != null else ""
	_verifier("VAGUE %d" % vague in texte and cause in texte and "Ennemis tués : %d" % (40 * vague) in texte and "Nouveau record !" in texte,
		"l'écran montre encore la partie : %s" % texte.replace("\n", " | "))
	if ecran != null:
		ecran._fermer()
	await _attendre_la_carte(carte)
	_tout_est_neuf(comment, vague)
	await _relancer()
	_tout_est_neuf("relancé", vague)


func _fermer_devant_l_ecran() -> void:
	print("\n-- Fermer le jeu devant l'écran de fin --")
	await _enrichir(3)  # moins bien que le record
	_joueur.personnage.definir_pv(0)
	var ecran := await _attendre_l_ecran()
	_verifier(ecran != null and "Record : vague 6" in ecran.texte() and not "Nouveau record" in ecran.texte(), "le record d'avant est rappelé")
	_auto.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _relancer()
	_tout_est_neuf("fermé", 6)


func _la_victoire() -> void:
	print("\n-- Après la victoire --")
	await _enrichir(9)
	_joueur.assaut.gagnee = true
	var vagues := current_scene.get_node("Vagues")
	vagues._faire_le_bilan(true)
	vagues._montrer_l_ecran()
	await process_frame
	_verifier("VICTOIRE" in vagues._ecran.texte() and "Nouveau record !" in vagues._ecran.texte(), "l'écran de victoire, et son record")
	vagues._ecran._fermer()
	await _images(5)
	_verifier(_joueur.inventaire.pieces == 54321 and not paused, "« Continuer » : il se promène encore avec tout")
	var carte := current_scene
	_joueur.quetes.accepter(QUETE)
	await _attendre_la_carte(carte)
	_tout_est_neuf("la partie suivante", 10)
	_verifier(_auto.compte["record_vagues"]["victoire"], "le record dit que c'était une victoire")
	_verifier(_joueur.quetes.situation(QUETE) != "en_cours" and current_scene.get_node("Vagues").numero == 0, "aucune vague ne part toute seule")


func _les_autres_cartes() -> void:
	print("\n-- Les autres cartes --")
	for cas: Array in [["", false], ["essai", true]]:
		Catalogue.choisir_reglages(cas[0])
		_verifier(not _auto.tout_perdu() and _auto.quete_refaite() == cas[1] and not Catalogue.systeme_actif("coffre_perdu_a_la_mort"),
			"%s, le coffre reste" % ("carte d'essai : mourir fait refaire la quête, rien n'est perdu" if cas[1] else "carte de jeu : la règle de la mort ne change pas"))
