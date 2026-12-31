extends SceneTree
## =============================================================================
## test_blancs_en_or.gd — Un objet blanc déjà porté en mieux devient de l'or
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_blancs_en_or.gd
## Sur Jeanzantest seulement, en fouillant un corps ou un coffre. De vrais corps,
## de vrais coffres, la vraie boutique. Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Butin := preload("res://scripts/butin.gd")
const VIDE := {"arme": "", "bouclier": "", "casque": "", "torse": ""}
const PARTIE_D_AVANT := '{"personnage": {"classe": "mj", "equipement": {"arme": "epee:rare", "torse": "cape_elfe"}, "niveau": 3, "nom": "Héros"}, "inventaire": {"hache": 2, "casque": 1}, "pieces": 50}'


class Oreille extends Logger:
	var lignes: PackedStringArray = []

	func _log_message(message: String, _erreur: bool) -> void:
		if message.begins_with("[partie]"):
			lignes.append(message.strip_edges())


var _echecs := 0
var _oreille := Oreille.new()
var _joueur: Node
var _corps: CharacterBody3D
var _butin: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _aller(carte: String) -> void:
	change_scene_to_file(Cartes.ACCUEIL)
	await _images(10)
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _images(20)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	# Les morts font monter de niveau : pas de carte à choisir, qui mettrait en pause.
	for ecran in current_scene.find_children("EcranChoix", "", true, false):
		ecran.free()
	_corps = current_scene.get_node("Player")
	_butin = current_scene.get_node("ButinJoueur")


# Le héros porte [param tenue], sac et bourse vides.
func _porter(tenue: Dictionary) -> void:
	_joueur.inventaire.charger_dictionnaire({})
	_joueur.inventaire.pieces = 0
	_joueur.personnage.equipement.charger_dictionnaire(VIDE.merged(tenue, true))
	for ligne in _butin._messages.get_children():
		ligne.free()
	_oreille.lignes.clear()


func _un_mort(contenu: Dictionary) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _corps.global_position + Vector3(0.0, 0.0, 1.0)
	ennemi.subir_degats(999999)
	await _images(2)
	ennemi.butin = contenu
	return ennemi


func _fouiller(corps: Node3D) -> bool:
	_corps.global_position = corps.global_position + Vector3(0.0, 0.2, 1.0)
	return _butin.fouiller(corps)


func _objet(id: String, rarete := "commun", avec: Array = []) -> Dictionary:
	var trouve := {"id": id, "rarete": rarete, "quantite": 1}
	if not avec.is_empty():
		trouve["avec"] = avec
	return trouve


func _messages() -> Array:
	return _butin._messages.get_children().map(func(ligne: Label) -> String: return ligne.text)


func _sac() -> Dictionary:
	return _joueur.inventaire.vers_dictionnaire()


# Ce que Gaspard donne vraiment pour cet objet.
func _prix_chez_gaspard(cle: String) -> int:
	var sac := Inventaire.new()
	sac.ajouter(cle)
	Marchand.new().vendre(cle, sac)
	return sac.pieces


# Trouvé sur un corps, avec ce que le héros porte : [param attendu] est le sac, [param pieces] la bourse.
func _cas(texte: String, tenue: Dictionary, trouve: Dictionary, attendu: Dictionary, pieces := 0) -> void:
	_porter(tenue)
	var mort := await _un_mort(trouve)
	var pris := _fouiller(mort)
	_verifier(pris and mort.butin.is_empty() and _sac() == attendu and _joueur.inventaire.pieces == pieces,
		"%s : sac %s, %d cuivre" % [texte, _sac(), _joueur.inventaire.pieces])


func _lancer() -> void:
	OS.add_logger(_oreille)
	_joueur = root.get_node("Joueur")
	print("\n-- Les deux autres cartes ne changent pas --")
	for carte: String in ["jeu", "essai"]:
		await _aller(carte)
		_porter({"arme": "hache:rare"})
		_fouiller(await _un_mort(_objet("hache")))
		# Sur la carte d'essai, le corps a aussi sa petite monnaie ; vendue, la hache ne serait pas dans le sac.
		_verifier(_sac().size() == 1 and _sac().keys()[0].begins_with("hache") and (carte == "essai" or _joueur.inventaire.pieces == 0),
			"%s : la hache blanche va dans le sac, %s" % [carte, _sac()])

	print("\n-- Jeanzantest --")
	await _aller("jeanzantest")
	await _devient_de_l_or()
	await _reste_un_objet()
	await _les_tenues()
	await _un_objet_different()
	await _plusieurs_corps()
	await _ce_qui_ne_se_fouille_pas()
	await _une_partie_d_avant()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _devient_de_l_or() -> void:
	print("\n-- Un objet blanc, et le même porté en mieux --")
	var hache := _prix_chez_gaspard("hache")
	_verifier(hache > 0, "Gaspard achète la hache blanche %d cuivre" % hache)
	for rarete: String in ["peu_commun", "rare", "epique", "legendaire"]:
		await _cas("hache %s portée, hache blanche" % rarete, {"arme": "hache:" + rarete}, _objet("hache"), {}, hache)
	for id: String in ["couronne_elfe", "chapeau_magicien", "casque"]:
		await _cas("la même coiffe en mieux, %s" % id, {"casque": id + ":rare"}, _objet(id), {}, _prix_chez_gaspard(id))
	for id: String in ["livre_magicien", "anneau_elfique", "ecu"]:
		await _cas("la même main gauche en mieux, %s" % id, {"arme": "epee:rare", "bouclier": id + ":rare"}, _objet(id), {}, _prix_chez_gaspard(id))

	_porter({"arme": "hache:rare"})
	var sons: Node = root.get_node("Sons")
	sons._dernier.clear()  # le même son vient de partir, au même instant
	for lecteur: AudioStreamPlayer in sons._lecteurs:
		lecteur.stop()
		lecteur.stream = null
	_fouiller(await _un_mort(_objet("hache")))
	_verifier(_messages() == ["Changé en or : Hache, + " + Butin.texte_monnaie(hache)], "à l'écran : %s" % [_messages()])
	_verifier(sons._lecteurs.any(func(lecteur: AudioStreamPlayer) -> bool:
		return lecteur.stream != null and lecteur.stream.resource_path.contains("handleCoins")), "le son des pièces")
	_verifier(_oreille.lignes.size() == 1 and _oreille.lignes[0].contains(
		" objet changé en or : Hache (commun), 1, corps de Squelette guerrier, %s, niveau " % Butin.texte_monnaie(hache)),
		"au journal : %s" % [_oreille.lignes])

	var coffre: Node3D = current_scene.find_child("CoffreChateau", true, false)
	_porter({"arme": "hache:rare"})
	coffre.butin = _objet("hache")
	_fouiller(coffre)
	_verifier(_sac().is_empty() and _joueur.inventaire.pieces == hache and coffre.butin.is_empty()
		and _oreille.lignes.size() == 1 and _oreille.lignes[0].contains(", coffre CoffreChateau, "), "dans un coffre aussi : %s" % [_oreille.lignes])

	_porter({"arme": "hache:rare"})
	_joueur.inventaire.ajouter("dague", 60)
	var plein := _sac()
	_fouiller(await _un_mort(_objet("hache")))
	_verifier(_sac() == plein and _joueur.inventaire.pieces == hache, "sac plein : l'or entre quand même")
	var mort := await _un_mort(_objet("couronne_elfe"))
	_verifier(not _fouiller(mort) and mort.butin["id"] == "couronne_elfe" and _sac() == plein and _joueur.inventaire.pieces == hache
		and _messages().back() == "Sac plein : Couronne d'elfe reste sur le corps", "sac plein : un objet différent attend sur le corps, %s" % [_messages().back()])
	_joueur.inventaire.retirer("dague", 60)
	_verifier(_fouiller(mort) and _sac() == {"couronne_elfe": 1}, "une place se libère : il entre")


func _reste_un_objet() -> void:
	print("\n-- Donné comme avant --")
	await _cas("rien en main", {}, _objet("hache"), {"hache": 1})
	await _cas("hache blanche portée", {"arme": "hache"}, _objet("hache"), {"hache": 1})
	await _cas("épée orange portée, épée verte", {"arme": "epee:legendaire"}, _objet("epee", "peu_commun"), {"epee:peu_commun": 1})
	await _cas("mieux ailleurs seulement", {"arme": "epee:epique", "torse": "cuirasse:epique"}, _objet("casque"), {"casque": 1})
	await _cas("une potion", {"arme": "epee:epique"}, _objet("potion_vie"), {"potion_vie": 1})
	await _cas("des pièces", {"arme": "epee:epique"}, {"id": Butin.MONNAIE, "rarete": "commun", "quantite": 30}, {}, 30)
	# Le bon objet est dans le sac, pas sur lui.
	_porter({"arme": "dague_rouillee"})
	_joueur.inventaire.ajouter("hache:epique")
	_fouiller(await _un_mort(_objet("hache")))
	_verifier(_sac() == {"hache:epique": 1, "hache": 1} and _joueur.inventaire.pieces == 0, "mieux dans le sac seulement : %s" % [_sac()])


func _les_tenues() -> void:
	print("\n-- Les tenues --")
	var portee := {"arme": "arc:rare", "torse": "cape_elfe:rare"}
	await _cas("tenue d'un autre style, avec son arme", portee, _objet("cuirasse", "commun", ["epee"]), {"cuirasse": 1, "epee": 1})
	_verifier(_joueur.tenue_trouvee, "elle compte comme une tenue trouvée")
	await _cas("même tenue en blanc, son arme aussi moins bien", portee, _objet("cape_elfe", "commun", ["arc"]), {},
		_prix_chez_gaspard("cape_elfe") + _prix_chez_gaspard("arc"))
	_verifier(not _messages().any(func(texte: String) -> bool: return texte.contains("enfiler")),
		"rien à enfiler : %s" % [_messages()])
	await _cas("même tenue en blanc, arme utile", {"arme": "dague_rouillee", "torse": "cape_elfe:rare"},
		_objet("cape_elfe", "commun", ["arc"]), {"arc": 1}, _prix_chez_gaspard("cape_elfe"))


# Une couleur au même endroit ne suffit plus : un objet différent se garde toujours.
func _un_objet_different() -> void:
	print("\n-- Un objet différent se garde --")
	for cas: Array in [["arme", "epee:rare", "hache"], ["arme", "epee:rare", "dague"], ["arme", "epee:rare", "arc"], ["arme", "epee:rare", "baton"],
			["arme", "arc:peu_commun", "arbalete"], ["arme", "arbalete:epique", "arc"], ["arme", "baton:legendaire", "dague"],
			["casque", "chapeau_magicien:peu_commun", "couronne_elfe"], ["casque", "casque:rare", "couronne_elfe"], ["casque", "casque:rare", "chapeau_magicien"],
			["bouclier", "ecu:rare", "livre_magicien"], ["bouclier", "livre_magicien:epique", "anneau_elfique"], ["bouclier", "ecu:rare", "bouclier_rond"]]:
		await _cas("%s sur lui, %s blanc gardé" % [cas[1], cas[2]], {cas[0]: cas[1]}, _objet(cas[2]), {cas[2]: 1})
	await _cas("même tenue en blanc, épée en main : son arc est gardé", {"arme": "epee:rare", "torse": "cape_elfe:rare"},
		_objet("cape_elfe", "commun", ["arc"]), {"arc": 1}, _prix_chez_gaspard("cape_elfe"))
	await _cas("même tenue en blanc, arbalète en main : son arc est gardé aussi", {"arme": "arbalete:rare", "torse": "cape_elfe:rare"},
		_objet("cape_elfe", "commun", ["arc"]), {"arc": 1}, _prix_chez_gaspard("cape_elfe"))


func _plusieurs_corps() -> void:
	print("\n-- Plusieurs corps d'un coup --")
	_porter({"arme": "epee:rare", "casque": "casque"})
	var contenus := [_objet("epee"), _objet("casque"), _objet("arc", "peu_commun"), _objet("dague"), _objet("potion_vie")]
	for contenu: Dictionary in contenus:
		await _un_mort(contenu)
	_butin.fouiller_autour()
	_verifier(_sac() == {"casque": 1, "arc:peu_commun": 1, "dague": 1, "potion_vie": 1}
		and _joueur.inventaire.pieces == _prix_chez_gaspard("epee"),
		"chacun pour soi : %s, %d cuivre" % [_sac(), _joueur.inventaire.pieces])
	var notes := Array(_oreille.lignes).filter(func(ligne: String) -> bool: return ligne.contains(" objet"))
	_verifier(notes.size() == 5 and notes.filter(func(ligne: String) -> bool: return ligne.contains("objet changé en or")).size() == 1,
		"une ligne par objet au journal (%d)" % notes.size())
	var ligne: Label = _butin._messages.get_child(-1)
	_verifier(_messages().size() == 3 and ligne.get_theme_font_size("font_size") == 16 and ligne.get_theme_constant("outline_size") == 4,
		"à l'écran, les 3 derniers messages, en petit (taille %d, contour %d) : %s" % [ligne.get_theme_font_size("font_size"),
		ligne.get_theme_constant("outline_size"), _messages()])
	await _images(170)
	var encore := _messages().size()
	await _images(20)
	_verifier(encore == 3 and _messages().is_empty(), "ils restent 3 secondes")


func _ce_qui_ne_se_fouille_pas() -> void:
	print("\n-- Cadeaux, achats, coffre personnel et objets au sol --")
	_porter({"arme": "epee:legendaire", "torse": "cape_elfe:legendaire"})
	var offerts := 0
	var maelle: Node = current_scene.get_node("RecompenseQuete")
	for i in 40:
		_joueur.inventaire.charger_dictionnaire({})
		var arme: String = maelle.donner_une_arme()
		offerts += int(Butin.objet_possede(arme)["rarete"] == "commun" and _joueur.inventaire.possede(arme))
	_verifier(offerts > 0 and _joueur.inventaire.pieces == 0, "%d cadeaux blancs sur 40, aucun changé en or" % offerts)

	_porter({"arme": "hache:legendaire"})
	var boutique: Node = current_scene.get_node("Boutique")
	var gaspard: Node3D = current_scene.get_node("Pnjs/Gaspard")
	_corps.global_position = gaspard.global_position + Vector3(1.5, 0.2, 0.0)
	boutique.ouvrir(gaspard)
	_joueur.marchand.stock = {"hache": 1}
	_joueur.inventaire.pieces = Marchand.prix_achat("hache")
	boutique._acheter("hache")
	_verifier(_sac() == {"hache": 1} and _joueur.inventaire.pieces == 0, "acheté chez Gaspard : %s" % [_sac()])
	boutique.fermer()

	var rangement: Inventaire = root.get_node("Sauvegarde").coffre
	rangement.charger_dictionnaire({"hache": 1})
	_porter({"arme": "hache:legendaire"})
	rangement.envoyer(0, _joueur.inventaire)
	_verifier(_sac() == {"hache": 1} and _joueur.inventaire.pieces == 0, "repris au coffre personnel : %s" % [_sac()])

	_corps.global_position = Vector3(-110.0, 0.5, 60.0)
	_corps.velocity = Vector3.ZERO
	await _images(30)
	var sol: Node = current_scene.get_node("Essais/ObjetsAuSol")
	_verifier(sol.jeter(0, "hache") and _sac().is_empty(), "jeté au sol")
	await _images(90)
	for objet in sol._corps_marques():
		sol.fouiller(objet)
	_verifier(_sac() == {"hache": 1} and _joueur.inventaire.pieces == 0, "repris au sol : %s" % [_sac()])


func _une_partie_d_avant() -> void:
	print("\n-- Une partie d'avant --")
	_joueur.charger_dictionnaire(JSON.parse_string(PARTIE_D_AVANT))
	_verifier(_sac() == {"hache": 2, "casque": 1} and _joueur.inventaire.pieces == 50, "son sac et sa bourse n'ont pas bougé : %s" % [_sac()])
	_fouiller(await _un_mort(_objet("epee")))
	_verifier(_sac() == {"hache": 2, "casque": 1} and _joueur.inventaire.pieces == 50 + _prix_chez_gaspard("epee"),
		"l'épée blanche suivante devient de l'or : %d cuivre" % _joueur.inventaire.pieces)
	var relue: Dictionary = JSON.parse_string(JSON.stringify(_joueur.vers_dictionnaire()))
	_joueur.charger_dictionnaire(relue)
	_verifier(_sac() == {"hache": 2, "casque": 1} and _joueur.inventaire.pieces == 50 + _prix_chez_gaspard("epee"), "enregistrée et relue")
