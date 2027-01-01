extends SceneTree
## =============================================================================
## test_pieces_sans_niveau.gd — Une pièce de départ, sans niveau dans sa clé, passe partout
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pieces_sans_niveau.gd
## Après « -- --joueurs » : la même chose dans la version des joueurs.
## La clé d'une pièce blanche de niveau 1 est son seul nom (« cuirasse ») : elle compte comme
## niveau 1, sans tendance ni enchantement. Ici, chaque pièce du jeu, puis chaque pièce en vente,
## est portée devant Mélusine, Gaspard, Isaure, Thibault et l'enclume. On ouvre leurs fenêtres, on
## compare, on grave, on vend, on reprend. Une seule erreur de script fait échouer l'essai : dans
## le jeu exporté, elle couperait la fenêtre en deux. À la fin, l'étape « enchanter » de la quête 8,
## la cuirasse de départ sur le dos : gravée, l'histoire passe à la suite.

const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Enchantements := preload("res://scripts/enchantements.gd")
const Fournisseur := preload("res://scripts/fournisseur_donnees_personnage_joueur.gd")
const JoueurNeuf := preload("res://scripts/joueur.gd")
const Styles := preload("res://scripts/styles.gd")
const MARCHANDS := ["pnj_marchand", "pnj_marchande_armes", "pnj_marchand_armures"]
const OFFRANDE := "casque:commun:3"
const NIVEAU := 8

## Les erreurs de script, d'où qu'elles viennent.
class Oreille extends Logger:
	var erreurs: Array[String] = []

	func _log_error(fonction: String, fichier: String, ligne: int, code: String, raison: String,
			_notifier: bool, sorte: int, _piles: Array[ScriptBacktrace]) -> void:
		if sorte == ErrorType.ERROR_TYPE_SCRIPT:
			erreurs.append("%s %s:%d %s" % [fonction, fichier.get_file(), ligne, raison if raison != "" else code])


var _nb := 0
var _echecs := 0
var _oreille := Oreille.new()
var _joueur: Node
var _heros: CharacterBody3D
var _donnees: Fournisseur


func _initialize() -> void:
	if "--joueurs" in OS.get_cmdline_user_args():  # la version des joueurs, comme dans le paquet
		load("res://scripts/livraison/joueurs.gd").force = 1
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Les pièces sans niveau ===")
	OS.add_logger(_oreille)
	seed(7)
	root.size = Vector2i(1280, 720)
	_joueur = root.get_node("Joueur")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_heros = get_first_node_in_group("joueur")
	_heros.set_physics_process(false)
	_donnees = Fournisseur.new(_joueur)
	await _images(5)
	_oreille.erreurs.clear()  # celles d'avant ne sont pas le sujet
	var pieces := _toutes_les_pieces()
	_tester_la_fiche(pieces)
	for cle: String in pieces:
		await _chez_melusine(cle)
	for cle: String in pieces:
		await _chez_les_marchands(cle)
	await _a_l_enclume(pieces)
	await _dans_l_histoire()
	_verifier(_oreille.erreurs.is_empty(), "aucune erreur de script : %s" % [_oreille.erreurs.slice(0, 5)])
	OS.remove_logger(_oreille)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame
	await process_frame


func _personnage(id: String) -> Node3D:
	var trouves := get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.id_pnj == id)
	return null if trouves.is_empty() else trouves[0]


func _place(cle: String) -> String:
	var places: Array = Equipement.emplacements_pour(Catalogue.obtenir_objet(cle)["emplacement"])
	return "" if places.is_empty() else places[0]


# L'arme du départ, tout ce qui s'équipe, puis ce que vendent les trois marchands à un héros de
# niveau 1 et de niveau 8, à chaque réputation.
func _toutes_les_pieces() -> Array[String]:
	var pieces: Array[String] = [Styles.reglages()["arme_de_depart"]]
	for objet: Dictionary in Catalogue.lister_equipements():
		if objet["id"] not in pieces:
			pieces.append(objet["id"])
	var sans_niveau := pieces.size()
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	_joueur.reinitialiser()
	var quete = _joueur.quetes.enregistrer_quete("quete_squelettes", 10)
	for rendues in 8:
		quete.fois_rendue = rendues
		for niveau: int in [1, NIVEAU]:
			_joueur.marchand.cycle = -1
			_joueur.marchand.renouveler_si_besoin(_joueur.quetes, hasard, niveau, "epee")
			for cle: String in _joueur.marchand.stock:
				if Butin.a_un_niveau(cle) and cle not in pieces:
					pieces.append(cle)
	_verifier("cuirasse" in pieces and pieces.size() > sans_niveau,
		"%d pièces sans niveau, %d de plus chez les marchands" % [sans_niveau, pieces.size() - sans_niveau])
	var portables: Array[String] = []
	portables.assign(pieces.filter(func(cle: String) -> bool: return _place(cle) != ""))
	return portables


func _tester_la_fiche(pieces: Array[String]) -> void:
	print("-- Leur fiche --")
	var fausses: Array = pieces.filter(func(cle: String) -> bool:
		var objet := Catalogue.obtenir_objet(cle)
		return int(objet.get("niveau", 0)) != maxi(int(Butin.objet_possede(cle).get("niveau", 1)), 1) \
			or not objet.has("tendance") or not objet.has("enchantement") or not objet.has("rarete"))
	_verifier(fausses.is_empty(), "chacune a son niveau, 1 s'il n'est pas dit : %s" % [fausses])
	_verifier(pieces.all(func(cle: String) -> bool: return Butin.cle_permise(cle) == cle), "aucune clé ne change")
	_verifier(not Catalogue.obtenir_objet("potion_vie").has("niveau") and not Catalogue.obtenir_objet("pioche").has("niveau"),
		"une potion et un outil n'ont toujours pas de niveau")


# Un héros qui porte cette pièce, et elle seule ; une offrande au sac, et un double de la pièce.
func _habiller(cle: String) -> void:
	_joueur.reinitialiser()
	_joueur.personnage.definir_niveau(NIVEAU)
	for place: String in _joueur.personnage.equipement.vers_dictionnaire():
		_joueur.personnage.equipement.retirer_objet(place)
	_joueur.personnage.equipement.equiper_objet(_place(cle), cle)
	_joueur.inventaire.ajouter(OFFRANDE)
	_joueur.inventaire.ajouter(cle)
	_joueur.inventaire.gagner_pieces(1000000)


func _chez_melusine(cle: String) -> void:
	var avant := _oreille.erreurs.size()
	_habiller(cle)
	var melusine: Node3D = _personnage("pnj_enchanteresse")
	var fenetre: CanvasLayer = current_scene.get_node("Essais/Enchanteresse/Fenetre")
	_heros.global_position = melusine.global_position + Vector3(0.0, 0.0, 2.5)
	current_scene.get_node("Dialogue")._ouvrir(melusine)
	await _images(1)
	var listees: Array = fenetre.liste_pieces.get_children().filter(func(n: Node) -> bool: return n is Button and n.get_meta("cle") == cle)
	fenetre.choisir_piece(_place(cle))
	var choix: Array = Enchantements.choix(cle, NIVEAU)
	if not choix.is_empty():
		fenetre.choisir_enchantement(choix[0]["id"])
	fenetre.choisir_sacrifice(OFFRANDE)
	fenetre.bouton_enchanter.pressed.emit()
	fenetre.bouton_oui.pressed.emit()
	await _images(1)
	var portee: String = _joueur.personnage.equipement.obtenir(_place(cle))
	var relu := JoueurNeuf.new()
	relu.charger_dictionnaire(JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire())))
	var gardee: String = relu.personnage.equipement.obtenir(_place(cle))
	relu.free()
	fenetre.fermer()
	_verifier(listees.size() == 1 and not choix.is_empty() and Enchantements.nom_sur(portee) != "" and gardee == portee
		and _oreille.erreurs.size() == avant, "Mélusine, %s : gravée, %s %s" % [cle, portee, _oreille.erreurs.slice(avant, avant + 2)])


func _chez_les_marchands(cle: String) -> void:
	var avant := _oreille.erreurs.size()
	var boutique: CanvasLayer = current_scene.get_node("Boutique")
	var faits := 0
	for id: String in MARCHANDS:
		_habiller(cle)
		var marchand := _personnage(id)
		if marchand == null:
			continue
		_heros.global_position = marchand.global_position + Vector3(0.0, 0.5, 2.0)
		boutique.ouvrir(marchand)
		for onglet in boutique.onglets.get_tab_count():
			boutique.onglets.current_tab = onglet
			await _images(1)
		_donnees.montrer_objet(cle)
		_donnees.comparaison(cle)
		_donnees.montrer_cases(_joueur.inventaire)
		_donnees.obtenir_equipement_detaille()
		var bourse: int = _joueur.inventaire.pieces
		boutique._vendre(cle)
		await _images(1)
		var vendue: bool = not _joueur.inventaire.possede(cle, 1) and _joueur.inventaire.pieces > bourse
		boutique._reprendre(cle, 0)
		await _images(1)
		if vendue and _joueur.inventaire.possede(cle, 1):
			faits += 1
		boutique.fermer()
	_verifier(faits == MARCHANDS.size() and _oreille.erreurs.size() == avant,
		"marchands, %s : vendue et reprise chez %d %s" % [cle, faits, _oreille.erreurs.slice(avant, avant + 2)])


func _a_l_enclume(pieces: Array[String]) -> void:
	print("-- À l'enclume --")
	var enclume: Node = current_scene.find_child("EnclumeDuForgeron", true, false)
	_verifier(enclume != null, "l'enclume est là")
	if enclume == null:
		return
	for cle: String in pieces:
		var avant := _oreille.erreurs.size()
		_habiller(cle)
		_heros.global_position = enclume.global_position + Vector3(0.0, 0.3, 1.5)
		enclume.fenetre.ouvrir()
		enclume.fenetre.choisir(_place(cle))
		await _images(1)
		var une: Dictionary = enclume.forgeron.recette(_place(cle))
		var apres: String = cle if une.is_empty() else enclume.forgeron.apres(cle, une)
		enclume.fenetre.fermer()
		_verifier(not Catalogue.obtenir_objet(apres).is_empty() and _oreille.erreurs.size() == avant,
			"enclume, %s : deviendrait %s %s" % [cle, apres, _oreille.erreurs.slice(avant, avant + 2)])


func _dans_l_histoire() -> void:
	print("-- Quête 8, l'étape « enchanter » --")
	var histoire := root.get_node_or_null("Histoire")
	_verifier(histoire != null, "l'histoire est là")
	if histoire == null:
		return
	_joueur.reinitialiser()
	_heros.global_position = Vector3(20.0, 1.0, 60.0)  # loin d'elle : elle ne donne rien avant l'heure
	histoire.deroulement.preparer(8)
	var etape := func() -> String: return str(histoire.deroulement.etape_en_cours().get("id", ""))
	for i in 10:
		if etape.call() == "enchanter":
			break
		histoire.deroulement.finir_etape(etape.call())
		await _images(2)
	_verifier(etape.call() == "enchanter", "c'est l'étape de la rune (%s)" % etape.call())
	_habiller_au_torse("cuirasse")
	var melusine := _personnage("pnj_enchanteresse")
	var fenetre: CanvasLayer = current_scene.get_node("Essais/Enchanteresse/Fenetre")
	_heros.global_position = melusine.global_position + Vector3(0.0, 0.0, 2.5)
	await _images(60)
	current_scene.get_node("Dialogue")._ouvrir(melusine)
	await _images(2)
	_verifier(fenetre.est_ouverte(), "sa fenêtre est ouverte")
	fenetre.choisir_piece("torse")
	fenetre.choisir_enchantement("force")
	fenetre.choisir_sacrifice(OFFRANDE)
	fenetre.bouton_enchanter.pressed.emit()
	fenetre.bouton_oui.pressed.emit()
	await _images(60)
	_verifier(_joueur.personnage.equipement.obtenir("torse") == "cuirasse:commun:1::force" and etape.call() == "ruines",
		"la cuirasse de départ est gravée (%s), l'histoire passe à la suite (%s)" % [_joueur.personnage.equipement.obtenir("torse"), etape.call()])


# Sans rien remettre à zéro : l'étape en cours reste.
func _habiller_au_torse(cle: String) -> void:
	_joueur.personnage.equipement.equiper_objet("torse", cle)
	_joueur.inventaire.ajouter(OFFRANDE)
	_joueur.inventaire.gagner_pieces(1000000)
