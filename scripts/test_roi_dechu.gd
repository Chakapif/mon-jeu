extends SceneTree
## =============================================================================
## test_roi_dechu.gd — Le roi déchu ouvre les portails, sur la carte d'essai seulement
## =============================================================================
##   godot --headless --path . --fixed-fps 60 -s res://scripts/test_roi_dechu.gd
## Mêmes places et mêmes durées que l'ancien sorcier ; les autres cartes gardent l'ancien,
## même quand on y arrive depuis la carte d'essai.

const Sorcier := preload("res://scripts/sorcier.gd")
const Portail := preload("res://scripts/portail_foudre.gd")
const Roi := preload("res://scripts/sorcier_roi.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Heritiere := preload("res://scripts/carte_heritiere.gd")
const ANCIEN := "res://assets/quaternius/sorcier/sorcier.glb"

var _echecs := 0
var _monde: Node3D
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	await _les_cartes()
	await _ses_gestes()
	await _ses_pas()
	await _hors_de_vue()
	await _les_vraies_cartes()
	Catalogue.choisir_reglages("")
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await process_frame


func _poser(lieu := "lac") -> Node3D:
	var sorcier := Sorcier.creer(lieu)
	_monde.add_child(sorcier)
	return sorcier


# La carte d'essai entre chaque autre carte : rien ne doit en rester.
func _les_cartes() -> void:
	print("\n-- Un corps par carte --")
	var suite := []
	for carte: String in Cartes.CARTES:
		suite.append_array(["essai", carte])
	for carte: String in suite:
		var reglages: String = Cartes.CARTES[carte]["reglages"]
		var voulu := reglages == "essai" or reglages.begins_with("essai+mondes/")  # le grand siège prend ceux de la carte d'essai
		Catalogue.choisir_reglages(reglages)
		var sorcier := _poser()
		await _attendre(0.1)
		var roi := sorcier is Roi
		_verifier(roi == voulu, "%s : %s" % [carte, "le roi déchu" if roi else "l'ancien sorcier"])
		if not roi:
			var modeles := sorcier.get_children().filter(func(n: Node) -> bool: return n.scene_file_path == ANCIEN)
			_verifier(modeles.size() == 1 and is_equal_approx(sorcier.taille, 3.4), "%s : son modèle et sa taille d'avant" % carte)
		_verifier(Sorcier.chemin_modele == ANCIEN, "%s : le chemin de l'ancien modèle n'a pas changé" % carte)
		sorcier.free()
	Heritiere.preparer()
	Catalogue.choisir_reglages("essai")
	var chez_une_autre := _poser()
	_verifier(not chez_une_autre is Roi, "une carte qui reprend les réglages de l'essai garde l'ancien")
	chez_une_autre.free()
	Heritiere.ranger()


# Le portail du lac garde la hauteur de portail_foudre.gd ; gardiens_iles.gd règle la sienne.
func _haut_du_portail() -> float:
	var portail := Portail.new()
	var haut := portail.hauteur
	portail.free()
	return haut


func _ses_gestes() -> void:
	print("\n-- Ses gestes --")
	Catalogue.choisir_reglages("essai")
	var fiche: Dictionary = ReglagesBossFinal.lire("corps_sorcier")
	var levee := float(fiche["mise_en_scene"]["epee_levee_s"])
	for endroit: Array in [["lac", _haut_du_portail()], ["iles", 4.5]]:
		var sorcier: Roi = _poser(endroit[0])
		var voulue := float(fiche["mise_en_scene"]["taille_m"][endroit[0]])
		_verifier(is_equal_approx(sorcier.corps.scale.y * float(fiche["hauteur_m"]), voulue) and voulue < endroit[1],
			"%s : %.1f m, sous un portail de %.1f m" % [endroit[0], voulue, endroit[1]])
		sorcier.free()
	var roi: Roi = _poser()
	await _attendre(0.5)
	_verifier(roi.corps.fissures() == 0.0 and roi.corps.geste() == "attente", "en garde, son armure est entière")
	var garde := roi.corps.pointe().y
	_lignes.clear()
	roi.incanter()
	await _attendre(1.3)
	var haut := roi.corps.pointe().y
	_verifier(haut > garde + 1.0 and haut > roi.taille, "son épée se lève au-dessus de lui (%.1f m, puis %.1f m)" % [garde, haut])
	_verifier(_lignes.any(func(l: String) -> bool: return l.begins_with("[sorcier] le roi déchu")), "le journal le dit : %s" % [_lignes])
	roi.incanter()  # au lac, il incante sans arrêt
	await _attendre(levee - 0.3)
	_verifier(roi.corps.geste() == "incante" and absf(roi.corps.pointe().y - haut) < 0.3, "redemandé, il la garde levée")
	await _attendre(1.0)
	_verifier(roi.corps.geste() == "attente", "puis il la baisse")
	roi.tenir_le_geste()
	await _attendre(levee + 1.0)
	_verifier(roi.corps.geste() == "incante", "sur les îles, il la tient jusqu'au prochain geste")
	roi.jouer("Idle_Weapon")
	_verifier(roi.corps.geste() == "attente", "et il se remet en garde")
	roi.incanter()
	await _attendre(0.1)
	roi.free()  # la scène est coupée pendant qu'il lève son épée
	await _attendre(levee + 0.5)
	_verifier(true, "coupé en plein geste : aucune erreur")


# Les scènes attendent la fin de sa marche : elle dure autant que celle de l'ancien.
func _ses_pas() -> void:
	print("\n-- Ses pas --")
	var durees := []
	for carte: String in ["", "essai"]:
		Catalogue.choisir_reglages(carte)
		var sorcier := _poser()
		await _attendre(0.2)
		var fini := [false]
		sorcier.marcher(Vector3(3.0, 0.0, 0.0), 1.5).finished.connect(func() -> void: fini[0] = true)
		var images := 0
		while not fini[0] and images < 300:
			await process_frame
			images += 1
		durees.append(images)
		_verifier(sorcier.global_position.distance_to(Vector3(3.0, 0.0, 0.0)) < 0.01 and is_equal_approx(sorcier.rotation.y, PI / 2.0),
			"%s : il arrive au bon endroit, tourné vers là où il allait" % ("essai" if carte != "" else "jeu"))
		sorcier.free()
	_verifier(absi(durees[0] - durees[1]) <= 1, "même durée que l'ancien (images : %s)" % [durees])


# prechauffage_evenement.gd le pose minuscule, lui ôte ses lumières et l'arrête.
func _hors_de_vue() -> void:
	print("\n-- Préparé hors de vue --")
	Catalogue.choisir_reglages("essai")
	var coin := Node3D.new()
	_monde.add_child(coin)
	var sorcier := Sorcier.creer()
	coin.add_child(sorcier)
	sorcier.scale = Vector3.ONE * 0.1
	await _attendre(0.2)
	for lampe in coin.find_children("*", "OmniLight3D", true, false):
		lampe.free()
	coin.process_mode = Node.PROCESS_MODE_DISABLED
	await _attendre(0.5)
	_verifier(is_instance_valid(sorcier), "sans ses lumières et à l'arrêt : aucune erreur")
	coin.free()


# Les trois cartes ouvertes pour de vrai, l'une après l'autre dans le même jeu, en passant par
# la carte d'essai. Chacune demande son sorcier comme le font le lac et les îles.
func _les_vraies_cartes() -> void:
	print("\n-- D'une vraie carte à l'autre --")
	_monde.queue_free()
	for carte: String in ["essai", "jeanzantest", "essai", "jeu"]:
		var scene: String = Cartes.CARTES[carte]["scene"]
		change_scene_to_file(scene)
		for i in 900:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == scene and current_scene.is_node_ready():
				break
		await _attendre(0.5)
		var voulu := carte == "essai"
		var sorcier := Sorcier.creer()
		current_scene.add_child(sorcier)
		await _attendre(0.1)
		_verifier((sorcier is Roi) == voulu, "%s ouverte : %s" % [carte, "le roi déchu" if sorcier is Roi else "l'ancien sorcier"])
		if sorcier is Roi:
			sorcier.corps.foudroyer()
			_verifier(sorcier.has_node("BelEclair") and not sorcier.has_node("Eclair"),
				"son éclair est celui des beaux sorts")
		sorcier.free()
		var deja_la := current_scene.find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n is Roi)
		_verifier(voulu or deja_la.is_empty(), "%s : aucun roi déchu préparé d'avance là où il ne vient pas" % carte)
