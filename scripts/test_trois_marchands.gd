extends SceneTree
## =============================================================================
## test_trois_marchands.gd — Armes, armures, potions : trois marchands (carte d'essai)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_trois_marchands.gd

const Sacs := preload("res://scripts/sacs.gd")
const Butin := preload("res://scripts/butin.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Joueur := preload("res://scripts/joueur.gd")
const GainsFixes := preload("res://scripts/gains_fixes.gd")
const ARMES := "pnj_marchande_armes"
const ARMURES := "pnj_marchand_armures"
const POTIONS := "pnj_marchand"
const TOUS := [ARMES, ARMURES, POTIONS]
const QUETE := "quete_squelettes"
## Le passage principal de la cour, de l'entrée au donjon : 6 m de large.
const ENTREE := Vector3(61.0, 0.0, -10.0)
const DONJON := Vector3(95.0, 0.0, 0.0)
const LARGEUR_PASSAGE := 6.0
const ARRIVEE_MAX_S := 8.0

var _nb := 0
var _echecs := 0
var _rng := RandomNumberGenerator.new()
var _scene: Node
var _joueur: CharacterBody3D
var _donnees: Node
var _boutique: CanvasLayer


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _lancer() -> void:
	print("=== Trois marchands ===")
	_rng.seed = 5
	root.size = Vector2i(1280, 720)
	_donnees = root.get_node("Joueur")
	Catalogue.choisir_reglages("essai")
	_tester_rayons()
	_tester_piece_ajoutee()
	_tester_reputation()
	await _tester_carte_de_jeu()
	await _ouvrir("essai")
	_tester_personnages()
	_tester_places()
	await _tester_cartes()
	await _tester_a_pied_et_clic()
	await _tester_vendre_et_racheter()
	await _tester_eteint()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	await _entrer(Cartes.CARTES[carte]["scene"])


func _entrer(chemin: String) -> void:
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene != _scene:
			break
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_boutique = _scene.get_node("Boutique")
	_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.5)


func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _marchands() -> Array:
	return get_nodes_in_group("pnj_amicaux").filter(func(p: Node) -> bool: return p.est_marchand())


func _marchand(id_pnj: String) -> Node3D:
	return _marchands().filter(func(p: Node) -> bool: return p.id_pnj == id_pnj)[0]


func _joueur_neuf(rendues := 0, niveau := 1) -> Joueur:
	var joueur := Joueur.new()
	if rendues > 0:
		joueur.quetes.enregistrer_quete(QUETE, 10).fois_rendue = rendues
	joueur.personnage.definir_niveau(niveau)
	joueur.marchand.renouveler_si_besoin(joueur.quetes, _rng, niveau)
	return joueur


func _ids(articles: Dictionary) -> Array:
	return articles.keys().map(func(cle: String) -> String: return Butin.objet_possede(cle)["id"])


# --- Sans la carte ------------------------------------------------------------

func _tester_rayons() -> void:
	print("-- Qui vend quoi --")
	var rayons: Dictionary = Catalogue.reglages_marchand()["rayons"]
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	var connus := TOUS.filter(func(id: String) -> bool: return rayons.has(id) and Catalogue.obtenir_pnj(id).get("marchand", false))
	_verifier(rayons.size() == 3 and connus.size() == 3, "trois rayons, chacun à un marchand connu")
	# Tout ce qui se vend, emplacement par emplacement, a un vendeur et un seul.
	var fautes := []
	for objet: Dictionary in Catalogue.lister_objets():
		var attendu := POTIONS
		if Sacs.est_un_sac(objet["id"]):
			attendu = Sacs.vendeur(objet["id"])  # un sac a son marchand écrit (sacs.gd)
		elif objet["type"] == "outil":
			pass  # même s'il se tient comme une arme
		elif objet["emplacement"] in ["arme", "bouclier"]:
			attendu = ARMES
		elif str(objet["emplacement"]) != "":
			attendu = ARMURES
		if Marchand.vendeur_de(Butin.cle(objet["id"], "rare", 12)) != attendu or Marchand.vendeur_de(objet["id"]) != attendu:
			fautes.append(objet["id"])
	_verifier(fautes.is_empty(), "armes et boucliers, reste de l'équipement, potions et outils : %s" % [fautes])
	var joueur := _joueur_neuf()
	var vus: Array = []
	for id: String in TOUS:
		var articles := joueur.marchand.articles_de(id)
		print("        %s : %s" % [Catalogue.obtenir_pnj(id)["nom"], ", ".join(_ids(articles))])
		_verifier(not articles.is_empty() and articles.keys().all(func(cle: String) -> bool:
			return articles[cle] == joueur.marchand.stock[cle]), "%s : %d articles du stock commun" % [id, articles.size()])
		vus += articles.keys()
	var stock: Array = joueur.marchand.stock.keys()
	_verifier(vus.size() == stock.size() and stock.all(func(cle: String) -> bool: return vus.count(cle) == 1),
		"chaque article du stock (%d) est chez un marchand et un seul" % stock.size())
	_verifier("hache_bucheron" in joueur.marchand.articles_de(POTIONS), "la hache de bûcheron reste chez Gaspard")
	_verifier(not "longue_vue" in _ids(joueur.marchand.stock), "la longue-vue, outil de MJ, n'est pas à vendre")
	joueur.free()


## Rien à écrire ailleurs que dans objets.json.
func _tester_piece_ajoutee() -> void:
	print("-- Une pièce ajoutée plus tard --")
	var objets: Array = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/objets.json"))
	for ajout: Array in [["glaive", "epee"], ["diademe", "casque"], ["bague", "anneau_vie"]]:
		var copie: Dictionary = objets.filter(func(o: Dictionary) -> bool: return o["id"] == ajout[1])[0].duplicate(true)
		copie["id"] = ajout[0]
		objets.append(copie)
	var chemin := "user://objets.json"
	FileAccess.open(chemin, FileAccess.WRITE).store_string(JSON.stringify(objets))
	Catalogue.chemin_objets = chemin
	Catalogue.recharger()
	var joueur := _joueur_neuf()
	_verifier("glaive" in _ids(joueur.marchand.articles_de(ARMES)), "un glaive : chez la marchande d'armes")
	_verifier("diademe" in _ids(joueur.marchand.articles_de(ARMURES)) and "bague" in _ids(joueur.marchand.articles_de(ARMURES)),
		"un diadème et une bague : chez le marchand d'armures")
	joueur.free()
	Catalogue.chemin_objets = Catalogue.CHEMIN_OBJETS
	Catalogue.recharger()
	DirAccess.remove_absolute(chemin)


func _tester_reputation() -> void:
	print("-- Réputation et niveau --")
	var debut := _joueur_neuf()
	var heros := _joueur_neuf(15, 60)
	# Sans hasard (test_marchand_sans_hasard.gd) : violet à la fin, bleu là où cela se gagne, jamais de légendaire.
	var sans_hasard := GainsFixes.actif()
	var fin := ":epique:60:" if sans_hasard else ":legendaire:60:"
	for id: String in [ARMES, ARMURES]:
		var avant := debut.marchand.articles_de(id)
		var apres := heros.marchand.articles_de(id)
		_verifier(avant.keys().all(func(cle: String) -> bool: return Butin.objet_possede(cle)["rarete"] in ["commun", "peu_commun"])
			and (apres.size() >= avant.size() if sans_hasard else apres.size() == avant.size())  # sans hasard, les couleurs d'avant restent en vente
			and apres.keys().all(func(cle: String) -> bool:
				return cle.contains(fin) or (sans_hasard and (cle.contains(":rare:60:") or cle.contains(":peu_commun:60:"))) or (not sans_hasard and id == ARMES and cle.contains(":epique:60:")) or Sacs.est_un_sac(cle)),
			"%s : commun ou peu commun au début, %s au plus à 10 / 10" % [id, fin])
	# Une quête rendue renouvelle les trois, quel que soit celui qu'on visite.
	debut.marchand.stock[debut.marchand.articles_de(ARMES).keys()[0]] = 0
	debut.quetes.enregistrer_quete(QUETE, 10).fois_rendue = 1
	debut.marchand.renouveler_si_besoin(debut.quetes, _rng, 1)
	_verifier(not 0 in debut.marchand.articles_de(ARMES).values(), "une quête rendue : ce qui était épuisé revient")
	debut.free()
	heros.free()


# --- Carte de jeu -------------------------------------------------------------

func _tester_carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	await _ouvrir("jeu")
	_verifier(_marchands().map(func(p: Node) -> String: return p.id_pnj) == [POTIONS]
		and _scene.find_child("Marche", true, false) == null, "Gaspard seul, aucun étal")
	_verifier(_marchand(POTIONS).donnees["nom"] == "Gaspard le marchand", "il garde son nom")
	_donnees.marchand.cycle = -1
	_donnees.marchand.renouveler_si_besoin(_donnees.quetes, _rng, 1)
	_verifier(not _donnees.marchand.stock.is_empty()
		and _donnees.marchand.articles_de(POTIONS) == _donnees.marchand.stock, "il vend tout le stock")
	var vue: Control = _scene.get_node("Carte/Panneau/Marge/Contenu/Cadre/Vue")
	# Le sien seulement : le chauffeur du train a son icône sur cette carte.
	_verifier(vue.reperes().all(func(r: Dictionary) -> bool: return r["genre"] != "marchand" or not r.has("icone")), "son repère ne change pas")


# --- Carte d'essai ------------------------------------------------------------

func _tester_personnages() -> void:
	print("-- Carte d'essai --")
	var ids: Array = _marchands().map(func(p: Node) -> String: return p.id_pnj)
	ids.sort()
	var attendus := TOUS.duplicate()
	attendus.sort()
	_verifier(ids == attendus, "trois marchands : %s" % [ids])
	_verifier(_marchand(POTIONS).global_position.is_equal_approx(Vector3(65, 0, -6)), "Gaspard n'a pas bougé")
	var modeles: Array = _marchands().map(func(p: Node) -> String: return p.chemin_modele)
	_verifier(modeles.all(func(m: String) -> bool: return modeles.count(m) == 1), "trois modèles différents")
	for pnj in _marchands():
		var boite := AABB()
		for maille: MeshInstance3D in pnj.modele_racine.find_children("*", "MeshInstance3D", true, false):
			var sienne := maille.global_transform * maille.get_aabb()
			boite = sienne if boite.size == Vector3.ZERO else boite.merge(sienne)
		_verifier(pnj.lecteur.is_playing() and pnj.lecteur.current_animation != "",
			"%s : animé (%s), %.2f m de haut" % [pnj.donnees["nom"], pnj.lecteur.current_animation, boite.size.y])
		_verifier(boite.size.y > 1.7 and boite.size.y < 2.6 and absf(boite.position.y) < 0.15, "  à la taille du héros, les pieds au sol")
	var marche: Node = _scene.get_node("Essais/Marche")
	_verifier(marche.find_children("*", "Label3D", true, false).all(func(l: Label3D) -> bool: return l.text == ""),
		"aucun texte écrit dans le décor")


## Rien dans le passage de l'entrée au donjon, ni contre la tour ou le puits.
func _tester_places() -> void:
	var marche: Node = _scene.get_node("Essais/Marche")
	var espace := _joueur.get_world_3d().direct_space_state
	var axe := DONJON - ENTREE
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = BoxShape3D.new()
	requete.shape.size = Vector3(LARGEUR_PASSAGE, 1.5, axe.length())
	requete.transform = Transform3D(Basis.looking_at(axe.normalized()), (ENTREE + DONJON) / 2.0 + Vector3.UP)
	requete.collision_mask = 1 | 2
	var genants: Array = espace.intersect_shape(requete, 32).map(func(t: Dictionary) -> Node: return t["collider"]).filter(
		func(n: Node) -> bool: return marche.is_ancestor_of(n))
	_verifier(genants.is_empty(), "le passage de l'entrée au donjon reste libre sur %d m %s" % [LARGEUR_PASSAGE, genants])
	var voisins := []
	for etal: StaticBody3D in marche.find_children("Etal*", "StaticBody3D", false, false):
		for forme: CollisionShape3D in etal.find_children("*", "CollisionShape3D", false, false):
			requete.shape = BoxShape3D.new()
			requete.shape.size = forme.shape.get_debug_mesh().get_aabb().size + Vector3(2.4, -0.4, 2.4)  # 1,2 m autour
			requete.transform = forme.global_transform.translated(Vector3.UP * 0.3)
			requete.exclude = [_joueur.get_rid()]
			for touche in espace.intersect_shape(requete, 32):
				var nom := str(touche["collider"].name)
				if not marche.is_ancestor_of(touche["collider"]) and touche["collider"] != _marchand(POTIONS) \
						and not touche["collider"].get_parent().name.contains("Terrain") and not nom in voisins:
					voisins.append(nom)
		var sol := PhysicsRayQueryParameters3D.create(etal.global_position + Vector3(0, 0.4, 2.2),
			etal.global_position + Vector3(0, -2, 2.2), 1)
		var pied := espace.intersect_ray(sol)
		_verifier(not pied.is_empty() and absf(pied["position"].y - etal.global_position.y) < 0.12,
			"%s : posé sur le sol" % etal.name)
	_verifier(voisins.is_empty(), "plus d'un mètre autour des étals %s" % [voisins])


func _tester_cartes() -> void:
	for cas: Array in [["la minimap", _scene.get_node("Minimap/ZoneMinimap/Cadre/Bord/Vue")],
			["la grande carte", _scene.get_node("Carte/Panneau/Marge/Contenu/Cadre/Vue")]]:
		_joueur.global_position = Vector3(75, 0.1, -9)
		await _attendre(0.2)
		var vue: Control = cas[1]
		if vue.size.x < 1.0:
			vue.size = Vector2(600, 600)
		# Le maître d'armes, tout près, a son icône aussi.
		var dessines: Array = vue.reperes().filter(func(r: Dictionary) -> bool: return r.has("icone"))
		var reperes: Array = dessines.filter(func(r: Dictionary) -> bool: return r["genre"] == "marchand")
		var icones: Array = reperes.map(func(r: Dictionary) -> String: return r.get("icone", ""))
		_verifier(reperes.size() == 3 and icones.all(func(i: String) -> bool: return ResourceLoader.exists(i) and icones.count(i) == 1),
			"%s : trois icônes différentes" % cas[0])
		var serres := false
		for i in dessines.size():
			for j in i:
				serres = serres or dessines[i]["ecran"].distance_to(dessines[j]["ecran"]) < 2.0 * vue.RAYON_ICONE - 0.1
		_verifier(not serres, "%s : elles ne se couvrent pas %s" % [cas[0],
			dessines.map(func(r: Dictionary) -> Vector2: return r["ecran"].round())])
		# Une image chargée sans être gardée s'affiche en carré plein.
		if vue.is_visible_in_tree():
			_verifier(icones.all(func(i: String) -> bool: return vue._icones.get(i) != null)
				and vue._icones.values().all(func(i: Texture2D) -> bool: return i != null),
				"%s : les trois images restent chargées" % cas[0])


# Le journal de partie, comme avec --debug.
func _ouvrir_le_journal() -> Node:
	var journal: Node = load("res://scripts/debug_log.gd").new()
	journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	return journal


func _fermer_le_journal(journal: Node) -> String:
	var chemin: String = journal._chemin_fichier
	root.get_node("Debug")._modules.erase("log")
	journal.free()
	var texte := FileAccess.get_file_as_string(chemin)
	DirAccess.remove_absolute(chemin)
	return texte


## Depuis l'entrée, tout droit jusqu'à chaque marchand, puis un vrai clic droit.
func _tester_a_pied_et_clic() -> void:
	print("-- À pied, puis clic droit --")
	var journal := _ouvrir_le_journal()
	for id: String in TOUS:
		var pnj := _marchand(id)
		_joueur.global_position = Vector3(63.0, 0.05, -10.0)
		_joueur.velocity = Vector3.ZERO
		await _attendre(0.3)
		var but := pnj.global_position + (Vector3(-2.5, 0, 0) if id == POTIONS else Vector3(0, 0, 2.6))
		var images := 0
		Input.action_press("avancer")
		while _plat(but - _joueur.global_position).length() > 0.4 and images < ARRIVEE_MAX_S * 60:
			var vers := _plat(but - _joueur.global_position)
			_joueur.cap = atan2(vers.x, vers.y)
			await physics_frame
			images += 1
		Input.action_release("avancer")
		await _attendre(0.3)
		_verifier(_plat(but - _joueur.global_position).length() < 1.5, "%s : atteint à pied en %.1f s" % [
			pnj.donnees["nom"], images / 60.0])
		await _clic_droit_sur(pnj)
		_verifier(_boutique.est_ouvert() and _boutique.titre.text == pnj.donnees["nom"], "  clic droit : « %s »" % _boutique.titre.text)
		var montres := _articles_montres()
		var attendus: Array = _donnees.marchand.articles_de(id).keys()
		attendus.sort()
		_verifier(not montres.is_empty() and montres == attendus, "  la fenêtre montre ses %d articles, pas ceux des autres" % montres.size())
		if "rayon" in _boutique:
			var barre: VScrollBar = _boutique.rayon.get_v_scroll_bar()
			_verifier(barre.max_value <= barre.page, "  tout se voit sans défiler")
			_verifier(_textes_trop_longs().is_empty(), "  aucun texte ne passe sous son prix %s" % [_textes_trop_longs()])
		_boutique.fermer()
	# De loin, l'invite le dit et rien ne s'ouvre.
	var loin := _marchand(ARMES)
	_joueur.global_position = loin.global_position + Vector3(0, 0.05, 7.0)
	await _clic_droit_sur(loin)
	_verifier(not _boutique.est_ouvert(), "à 7 m : trop loin")
	var dialogue: CanvasLayer = _scene.get_node("Dialogue")
	_joueur.global_position = loin.global_position + Vector3(0, 0.05, 2.6)
	await _attendre(2.0)
	dialogue._souris = root.get_camera_3d().unproject_position(loin.global_position + Vector3.UP * 1.6)
	await process_frame
	await process_frame
	_verifier(dialogue.invite.text.contains("Clic droit") and dialogue.invite.text.contains(loin.donnees["nom"])
		and not dialogue.invite.text.contains("F :"), "à l'écran : « %s »" % dialogue.invite.text)
	var texte := _fermer_le_journal(journal)
	for id: String in TOUS:
		_verifier(RegEx.create_from_string("\\[clic_droit\\] %s en .* : utilisé" % id).search(texte) != null,
			"journal : %s, utilisé" % id)
	_verifier(RegEx.create_from_string("\\[clic_droit\\] %s en .* : trop loin" % ARMES).search(texte) != null, "journal : trop loin")


# Ce que montre la fenêtre, à onglets ("rayon") ou non.
func _articles_montres() -> Array:
	var lignes: Array = _boutique.rayon.boutons if "rayon" in _boutique else _boutique.liste_stock.get_children()
	var cles := lignes.map(func(l: Node) -> String: return l.get_meta("cle", ""))
	cles.sort()
	return cles


func _textes_trop_longs() -> Array:
	return _boutique.rayon.boutons.filter(func(b: Button) -> bool:
		var texte := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size"))
		var icone := b.get_theme_constant("icon_max_width") + b.get_theme_constant("h_separation")
		return texte.x + icone > b.size.x - b.get_node("Prix").get_combined_minimum_size().x
	).map(func(b: Button) -> String: return b.text)


func _plat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


# Caméra derrière le héros, face au personnage ; un appui et un relâchement.
func _clic_droit_sur(pnj: Node3D) -> void:
	var rig: Node3D = _joueur.get_node("CameraPivot")
	var vers := _plat(pnj.global_position - _joueur.global_position)
	rig.rotation.y = atan2(-vers.x, -vers.y)
	rig.aligner_le_heros()
	await _attendre(0.6)
	var point := root.get_camera_3d().unproject_position(pnj.global_position + Vector3.UP * 1.6)
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_RIGHT
		clic.pressed = appuye
		clic.position = root.get_final_transform() * point
		Input.parse_input_event(clic)
	await process_frame
	await process_frame


func _tester_vendre_et_racheter() -> void:
	print("-- Vendre chez l'un, racheter chez l'autre --")
	var journal := _ouvrir_le_journal()
	_donnees.reinitialiser()
	var sac: Inventaire = _donnees.inventaire
	# Chacun achète ce qu'il ne vend pas.
	var ventes := {ARMURES: "epee:rare", POTIONS: "cuirasse", ARMES: "potion_vie"}
	for id: String in ventes:
		var cle: String = ventes[id]
		sac.ramasser(cle)
		var avant := sac.compter(cle)
		var bourse := sac.pieces
		var prix := Marchand.prix_rachat(cle)
		_boutique.ouvrir(_marchand(id))
		_boutique._vendre(cle)
		_verifier(sac.compter(cle) == avant - 1 and sac.pieces == bourse + prix, "%s achète %s" % [id, cle])
		var suivant: String = TOUS[(TOUS.find(id) + 1) % 3]
		_boutique.ouvrir(_marchand(suivant))
		_verifier(_donnees.marchand.rachats.size() == 1 and _donnees.marchand.rachats[0]["cle"] == cle
			and _boutique.liste_rachat.get_child_count() == 1, "  il est à racheter chez %s" % suivant)
		_boutique._reprendre(cle, 0)
		_verifier(sac.compter(cle) == avant and sac.pieces == bourse and _donnees.marchand.rachats.is_empty(),
			"  repris au prix reçu")
	# Acheter chez l'un ne touche pas au stock des autres.
	sac.gagner_pieces(1000000)
	_boutique.ouvrir(_marchand(ARMES))
	var arme: String = _donnees.marchand.articles_de(ARMES).keys()[0]
	var autres := [_donnees.marchand.articles_de(ARMURES), _donnees.marchand.articles_de(POTIONS)]
	_boutique._acheter(arme)
	_verifier(sac.compter(arme) == 1 and _donnees.marchand.articles_de(ARMES)[arme] == 0
		and autres == [_donnees.marchand.articles_de(ARMURES), _donnees.marchand.articles_de(POTIONS)],
		"acheter %s : épuisé chez elle, rien d'autre ne change" % arme)
	_boutique.fermer()
	var texte := _fermer_le_journal(journal)
	_verifier(texte.contains("[marchand] acheté : %s" % arme) and texte.contains("chez %s" % ARMES)
		and texte.contains("[marchand] vendu : epee:rare") and texte.contains("chez %s" % ARMURES)
		and texte.contains("[marchand] racheté : epee:rare"), "journal : acheté, vendu et racheté, avec le nom du marchand")


## Le système éteint (F1), on retrouve Gaspard seul, qui vend tout.
func _tester_eteint() -> void:
	print("-- Système éteint --")
	Catalogue.forcer_systeme(Marchand.SYSTEME_TROIS, false)
	reload_current_scene()
	await _entrer(Cartes.CARTES["essai"]["scene"])
	_verifier(_marchands().map(func(p: Node) -> String: return p.id_pnj) == [POTIONS]
		and _scene.get_node("Essais/Marche").get_child_count() == 0, "Gaspard seul, aucun étal")
	_verifier(_donnees.marchand.articles_de(POTIONS) == _donnees.marchand.stock, "il vend tout le stock")
	Catalogue.revenir_aux_differences()
