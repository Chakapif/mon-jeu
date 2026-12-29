extends SceneTree
## =============================================================================
## test_meteorites.gd — Les météorites : annonce, choc, recul, cratère
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_meteorites.gd
## Il ouvre scenes/main.tscn (rien ne doit tomber), puis scenes/essai.tscn (nœud
## Essais/Meteorites) : sur une plate-forme en l'air, puis sur le vrai terrain.

const ARENE := Vector3(-180.0, 60.0, -180.0)
const Bousculade := preload("res://scripts/bousculade.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const RegleDegats := preload("res://scripts/regle_degats.gd")

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _perso: Personnage
var _ciel: Node3D  # le nœud qui fait tomber les météorites
var _reglages: Dictionary
var _carnet: Node  # le vrai journal de partie


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Météorites ===")
	for carte in ["jeu", "essai"]:
		var chemin: String = load("res://scripts/cartes.gd").CARTES[carte]["scene"]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(5)
		var allumees := get_nodes_in_group("meteorites").size() == 1
		_verifier(allumees == (carte == "essai") and Catalogue.systeme_actif("meteorites") == allumees,
				"carte %s : météorites %s" % [carte, "allumées" if carte == "essai" else "éteintes"])
		_verifier(("/meteorite " in " ".join(Commandes.lister())) == allumees, "carte %s : commande /meteorite" % carte)
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_perso = root.get_node("Joueur").personnage
	_ciel = _scene.get_node("Essais/Meteorites")
	_ciel.set_physics_process(false)  # aucune météorite de hasard pendant le test
	_reglages = Catalogue.reglages_meteorites()
	_plateforme()
	_ouvrir_le_journal()

	await _recul()
	await _immobile()
	await _hors_de_la_zone()
	await _derriere_un_mur()
	await _intouchable()
	await _ennemis()
	await _cratere()
	await _hasard()
	await _commande()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _recul() -> void:
	await _poser(Vector3.ZERO)
	_verifier(Bousculade.bousculer(_joueur, Vector3(1.0, 3.0, 0.0), 5.0), "bousculé : il part")
	await _images(30)
	var ecart := _joueur.global_position - ARENE
	_verifier(absf(ecart.x - 5.0) < 0.1 and absf(ecart.z) < 0.05, "de 5 m, à plat (%.2f)" % ecart.x)
	var mur := _mur(ARENE + Vector3(3.0, 2.0, 0.0))
	await _poser(Vector3.ZERO)
	Bousculade.bousculer(_joueur, Vector3.RIGHT, 5.0)
	await _images(30)
	_verifier(_joueur.global_position.x - ARENE.x < 2.6, "un mur l'arrête (%.2f)" % (_joueur.global_position.x - ARENE.x))
	mur.free()
	await _poser(Vector3.ZERO)
	_verifier(not Bousculade.bousculer(_joueur, Vector3.UP, 5.0) and not Bousculade.bousculer(_joueur, Vector3.RIGHT, 0.0),
			"sans direction ni distance : rien")


func _immobile() -> void:
	await _poser(Vector3(1.0, 0.0, 0.0))
	var pv := _perso.obtenir_pv()
	var chute: Node3D = _ciel.faire_tomber(ARENE)
	await _images(2)
	# En relief (signes_realistes), une seule annonce porte la zone et son bord ; sinon, un disque et un liseré.
	var annonces := get_nodes_in_group("annonce_sol")
	var relief: Variant = chute.get_child(0).get("_annonce")
	_verifier(annonces == [relief] if relief != null else annonces.size() == 2, "la zone et son bord sont au sol")
	var rocher: Node3D = chute.find_child("Rocher", true, false)
	_verifier(rocher.global_position.distance_to(ARENE) > 100.0, "elle arrive de loin (%.0f m)" % rocher.global_position.distance_to(ARENE))
	var images := 2
	var touches: Array = []
	chute.tombee.connect(func(t: Array) -> void: touches.append_array(t))
	while chute.etape == chute.Etape.ANNONCE and images < 400:
		await physics_frame
		images += 1
	_verifier(absf(images / 60.0 - float(_reglages["annonce_s"])) < 0.1, "choc après %.2f s d'annonce" % (images / 60.0))
	var perte := float(pv - _perso.obtenir_pv()) / _perso.obtenir_pv_max()
	# 25 % avec l'armure de référence ; ce héros-ci est nu, il perd plus.
	var voulue := RegleDegats.avant_armure(0.25, RegleDegats.rarete_de_reference("meteorite")) * (1.0 - _perso.reduction_armure())
	_verifier(touches == [_joueur] and absf(perte - voulue) < 0.02,
			"immobile : touché, %d %% de la vie perdus, %d attendus" % [roundi(perte * 100.0), roundi(voulue * 100.0)])
	await _images(30)
	var recul := _joueur.global_position.x - ARENE.x - 1.0
	_verifier(absf(recul - float(_reglages["recul_m"])) < 0.2, "et repoussé vers l'extérieur de %.1f m" % recul)
	_verifier(get_nodes_in_group("annonce_sol").is_empty(), "la zone rouge a disparu")
	_verifier("[météorites] annonce en (" in _journal() and "1 touché(s)" in _journal(), "le journal garde l'annonce et le choc")
	await _finir(chute)


func _hors_de_la_zone() -> void:
	await _poser(Vector3(float(_reglages["rayon_m"]) + 0.3, 0.0, 0.0))
	var pv := _perso.obtenir_pv()
	await _finir(_ciel.faire_tomber(ARENE))
	_verifier(_perso.obtenir_pv() >= pv and _joueur.global_position.distance_to(ARENE) < 4.6, "sorti de la zone : rien")
	# Au-dessus (un toit, un pont) : pas touché non plus.
	var chute: Node3D = _ciel.faire_tomber(ARENE)
	_verifier(not chute.dans_la_zone(ARENE + Vector3.UP * 6.0) and chute.dans_la_zone(ARENE + Vector3.UP), "6 m plus haut : hors d'atteinte")
	await _finir(chute)


func _derriere_un_mur() -> void:
	var mur := _mur(ARENE + Vector3(1.5, 2.0, 0.0))
	await _poser(Vector3(3.0, 0.0, 0.0))
	var pv := _perso.obtenir_pv()
	await _finir(_ciel.faire_tomber(ARENE))
	_verifier(_perso.obtenir_pv() >= pv, "derrière un mur : protégé")
	mur.free()


func _intouchable() -> void:
	await _poser(Vector3(1.0, 0.0, 0.0))
	_combat.ignore_des_ennemis = true
	_verifier(not Bousculade.bousculer(_joueur, Vector3.RIGHT, 5.0), "un héros que rien n'atteint ne bouge pas")
	_combat.ignore_des_ennemis = false


func _ennemis() -> void:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = ARENE + Vector3(-1.0, 0.1, 0.0)
	_scene.add_child(ennemi)
	ennemi.distance_detection = 0.0
	ennemi.vitesse = 0.0  # réveillé par le choc, il courrait : on mesure le seul recul
	await _poser(Vector3(40.0, 0.0, 0.0))
	var pv: int = ennemi.personnage.obtenir_pv()
	await _finir(_ciel.faire_tomber(ARENE))
	_verifier(ennemi.personnage.obtenir_pv() == pv, "un ennemi n'est pas blessé (réglage « blesse »)")
	ennemi.global_position = ARENE + Vector3(-1.0, 0.1, 0.0)
	var chute: Node3D = _ciel.faire_tomber(ARENE, {"blesse": ["joueur", "ennemis"], "annonce_s": 0.3})
	await _images(60)
	_verifier(ennemi.personnage.obtenir_pv() < pv, "sauf si la carte le demande")
	var recul: float = ARENE.x - 1.0 - ennemi.global_position.x
	_verifier(absf(recul - 5.0) < 0.3, "il est alors repoussé aussi, de 5 m (%.1f)" % recul)
	ennemi.rayon_corps = 2.0
	_verifier(not Bousculade.bousculer(ennemi, Vector3.RIGHT, 5.0), "un gros ne bouge pas")
	ennemi.queue_free()
	await _finir(chute)


func _cratere() -> void:
	await _poser(Vector3(20.0, 0.0, 0.0))
	var avant := _ciel.get_child_count()
	var chute: Node3D = _ciel.faire_tomber(ARENE)
	await _images(int(float(_reglages["annonce_s"]) * 60.0) + 20)
	_verifier(chute.find_child("Cratere", true, false) != null, "il y a un cratère")
	_verifier(chute.find_children("*", "CollisionObject3D", true, false).is_empty()
			and chute.find_children("*", "NavigationObstacle3D", true, false).is_empty(),
			"sans collision : ni le héros ni la carte des chemins n'en savent rien")
	# Le héros traverse le cratère d'un bord à l'autre.
	await _poser(Vector3(-6.0, 0.0, 0.0))
	_joueur.cap = PI / 2.0
	Input.action_press("avancer")
	await _images(90)
	Input.action_release("avancer")
	_verifier(_joueur.global_position.x > ARENE.x + 6.0, "le héros le traverse (%.1f m)" % (_joueur.global_position.x - ARENE.x + 6.0))
	_verifier(chute.get_child(0).get_node("Fumee").emitting, "il fume")
	await _images(int(float(_reglages["cratere_s"]) * 60.0))
	_verifier(not is_instance_valid(chute) and _ciel.get_child_count() == avant, "puis il disparaît, sans rien laisser")


func _hasard() -> void:
	# Loin de tout, sur le vrai terrain.
	var essais := 0
	var justes := true
	for depart: Vector3 in [Vector3(-120.0, 2.0, 60.0), Vector3(-130.0, 2.0, -60.0), Vector3(20.0, 2.0, 140.0)]:
		for i in 12:
			var point = _ciel.point_libre(depart, float(_reglages["distance_min_m"]), float(_reglages["distance_max_m"]))
			if point == null:
				continue
			essais += 1
			var loin := Vector2(point.x - depart.x, point.z - depart.z).length()
			justes = justes and loin >= 9.9 and loin <= 22.1 and point.y > -0.55
	_verifier(essais >= 12 and justes, "au hasard : %d points sur un sol sec, à bonne distance" % essais)
	_verifier(not _ciel.a_l_ecart(Vector3(30.0, 0.0, 0.0)) and not _ciel.a_l_ecart(Vector3(90.0, 0.0, 20.0))
			and _ciel.a_l_ecart(Vector3(-120.0, 0.0, 60.0)), "jamais près du départ ni du château")
	_joueur.global_position = Vector3(0.0, 1.0, 0.0)
	_ciel._attente = 0.0
	_ciel._physics_process(0.1)
	_verifier(_ciel.get_child_count() == 0, "le joueur est au départ : aucune ne tombe")
	_verifier(_ciel._attente == 90.0, "la suivante est dans 90 s")


func _commande() -> void:
	await _poser(Vector3.ZERO)
	var reponse := Commandes.executer("/meteorite ici")
	_verifier(reponse == "Une météorite tombe !" and _ciel.get_child_count() == 1, "/meteorite ici : %s" % reponse)
	await _finir(_ciel.get_child(0))
	_joueur.global_position = ARENE + Vector3(0.0, 300.0, 0.0)
	reponse = Commandes.executer("/meteorite")
	_verifier(reponse.begins_with("Pas de place") and "aucun sol dégagé" in _journal(), "dans le vide : refusée, et c'est dans le journal")


# --- Aides ---------------------------------------------------------------------

# Le héros sur la plate-forme, soigné, sans élan.
func _poser(ecart: Vector3) -> void:
	_perso.restaurer_tout()
	_joueur.global_position = ARENE + ecart + Vector3.UP * 0.05
	_joueur.velocity = Vector3.ZERO
	await _images(10)
	_perso.restaurer_tout()


func _ouvrir_le_journal() -> void:
	_carnet = load("res://scripts/debug_log.gd").new()
	_carnet.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_carnet.verbosite = "minimal"
	root.add_child(_carnet)
	root.get_node("Debug")._modules["log"] = _carnet


func _journal() -> String:
	return FileAccess.get_file_as_string(_carnet._chemin_fichier)


# Laisse tomber cette météorite, puis retire son cratère.
func _finir(chute: Node3D) -> void:
	while is_instance_valid(chute) and chute.etape == chute.Etape.ANNONCE:
		await physics_frame
	await _images(25)
	if is_instance_valid(chute):
		chute.free()


func _plateforme() -> void:
	_bloc(ARENE + Vector3(0.0, -0.5, 0.0), Vector3(120.0, 1.0, 120.0))


func _mur(centre: Vector3) -> StaticBody3D:
	return _bloc(centre, Vector3(0.5, 4.0, 8.0))


func _bloc(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var forme := BoxShape3D.new()
	forme.size = taille
	collision.shape = forme
	corps.add_child(collision)
	corps.position = centre
	_scene.add_child(corps)
	return corps


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
