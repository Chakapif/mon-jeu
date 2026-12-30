extends SceneTree
## =============================================================================
## test_maelle_rejoint.gd — Maëlle rejoint le joueur, et l'objet au choix
## =============================================================================
##   godot --headless --path . -s res://scripts/test_maelle_rejoint.gd
## Carte d'essai, l'histoire éteinte (elle fait taire cette quête) : trois squelettes tués, elle vient ; on choisit un objet légendaire
## à la souris ; elle rentre quand on accepte ou refuse la suite. Carte de jeu :
## elle ne bouge pas.

const Butin := preload("res://scripts/butin.gd")
const QUETE := "quete_squelettes"
const SQUELETTES := 3
const ACCELERATION := 4
## Un terrain dégagé, à l'ouest, là où sont les squelettes.
const CHAMP := Vector3(-30.0, 0.0, 0.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _pivot: Node3D
var _camera: Camera3D
var _donnees: Node
var _maelle: CharacterBody3D
var _suite: Node
var _dialogue: CanvasLayer
var _place: Vector3
var _debut: Dictionary  # une partie toute neuve


## Les vrais chemins, mais celui qui va vers le joueur s'arrête à 3,2 m de lui.
class CheminsCourts extends Node:
	var vrais: Node
	var joueur: Node3D

	func _init(navigation: Node, corps: Node3D) -> void:
		vrais = navigation
		joueur = corps

	func chemin(depart: Vector3, arrivee: Vector3) -> PackedVector3Array:
		if arrivee != joueur.global_position:
			return vrais.chemin(depart, arrivee)
		var recul := depart - arrivee
		recul.y = 0.0
		return vrais.chemin(depart, arrivee + recul.normalized() * minf(3.2, recul.length()))


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Engine.physics_ticks_per_second = 60 * ACCELERATION
	Engine.max_physics_steps_per_frame = 8 * ACCELERATION
	Engine.time_scale = ACCELERATION
	_donnees = root.get_node("Joueur")
	# L'ancienne quête de Maëlle (quete_squelettes) : l'histoire la fait taire sur la carte d'essai
	# (« taire_ses_quetes »). Elle sert encore sans l'histoire : on la joue l'histoire éteinte.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("histoire", false)
	_donnees.relire_donnees()
	_debut = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	await _ouvrir("res://scenes/essai.tscn")
	await _elle_rejoint()
	await _elle_suit()
	await _en_combat()
	await _trop_loin()
	await _choisir_un_objet()
	await _elle_rentre()
	await _refuser()
	await _recharger()
	await _joueur_perche()
	await _hors_des_chemins()
	await _tout_perdre()
	await _carte_de_jeu()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir(chemin: String) -> void:
	if _scene != null:
		_scene.free()
	_scene = load(chemin).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	_joueur = _scene.get_node("Player")
	_pivot = _joueur.get_node("CameraPivot")
	_camera = _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")
	_maelle = _scene.get_node("Pnjs/Maelle")
	_suite = _maelle.get_node_or_null("Accompagnement")
	_dialogue = _scene.get_node("Dialogue")
	_place = _maelle.global_position
	# Les ennemis ne gênent pas le test, ni les gardes des feux d'alarme : le combat est simulé.
	for nom in ["Ennemis", "BulleEnnemis", "Feux"]:
		var noeud := _scene.get_node_or_null(nom)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED


func _bouton(id: String) -> Button:
	return _dialogue.choix.boutons.filter(func(b: Button) -> bool:
		return Butin.objet_possede(b.get_meta("cle"))["id"] == id)[0]


func _quete_faite(squelettes := SQUELETTES) -> void:
	_donnees.quetes.accepter(QUETE)
	for i in squelettes:
		_donnees.quetes.noter_mort("squelette")


# --- Les étapes ---------------------------------------------------------------

func _elle_rejoint() -> void:
	print("-- Elle rejoint --")
	await _chemins_prets()
	await _poser(CHAMP)
	_donnees.quetes.accepter(QUETE)
	await _attendre(1.0)
	_verifier(_ecart(_maelle.global_position, _place) < 0.1, "quête en cours : elle reste à sa place")
	for i in SQUELETTES:
		_donnees.quetes.noter_mort("squelette")
	await _attendre(0.5)
	_verifier(_maelle.lecteur.current_animation == "course/Running_A", "troisième squelette : elle court")
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 12.0), "arrivée à %.1f m du joueur" % _loin())
	await _attendre(1.0)
	_verifier(_loin() > 2.0 and _loin() < 3.0 and _maelle.velocity.length() < 0.5
		and _maelle.lecteur.current_animation == "pnj/" + _maelle.donnees["animations"]["repos"], "arrêtée à %.1f m, au repos" % _loin())
	var devant: Vector3 = _maelle.modele_racine.global_basis.z
	_verifier(devant.dot((_joueur.global_position - _maelle.global_position).normalized()) > 0.9, "tournée vers lui")
	_verifier(_maelle.get_node("Marque").text == "?" and _maelle.is_in_group("pnj_amicaux")
		and _ecart(_maelle.get_node("Marque").global_position, _maelle.global_position) < 0.1,
		"« ? » au-dessus d'elle ; les cartes la montrent où elle est")
	_verifier(not _maelle.is_in_group("ennemis") and not _maelle.has_method("subir_degats"), "on ne peut pas l'attaquer")


func _elle_suit() -> void:
	print("-- Elle suit --")
	await _poser(CHAMP + Vector3(0.0, 0.0, 20.0))
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 6.0), "20 m plus loin : elle suit")
	# Il lui marche dessus : ni l'un ni l'autre n'est arrêté.
	var depart := _joueur.global_position
	var but := _maelle.global_position + (_maelle.global_position - depart).normalized() * 3.0
	_tourner_vers(but)
	Input.action_press("avancer")
	var passe := await _jusqu_a(func() -> bool: return _ecart(_joueur.global_position, depart) > 5.0, 2.0)
	Input.action_release("avancer")
	_verifier(passe, "le joueur passe à travers elle")


func _en_combat() -> void:
	print("-- En combat --")
	var combat: Node = _joueur.get_node("Regeneration")
	await _poser(CHAMP + Vector3(0.0, 0.0, -15.0))
	var plus_pres := INF
	for i in 180:
		combat.signaler_combat()
		await physics_frame
		plus_pres = minf(plus_pres, _loin())
	_verifier(plus_pres > 9.0 and _loin() < 11.0, "elle attend à %.1f m" % _loin())
	_verifier(_maelle.get_node("ZoneClic").collision_layer == 0 and _maelle.collision_layer == 0,
		"clics et tirs passent à travers elle")
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 9.0) and _maelle.get_node("ZoneClic").collision_layer != 0,
		"combat fini : elle approche et on peut lui parler")


func _trop_loin() -> void:
	print("-- Trop loin --")
	var vue := false
	var avant := _maelle.global_position  # avant : le héros accroché au sol, elle vient aussitôt
	var saut := 0.0
	await _poser(CHAMP + Vector3(70.0, 0.0, 60.0))
	for i in 60 * 6:
		if i > 0:
			await physics_frame
		var pas := _ecart(avant, _maelle.global_position)
		if pas > 5.0:
			saut = pas
			vue = _camera.is_position_in_frustum(_maelle.global_position + Vector3.UP)
			break
		avant = _maelle.global_position
	_verifier(saut > 5.0 and not vue, "réapparue hors de vue, à %.1f m" % _loin())
	_verifier(absf(_maelle.global_position.y - _joueur.global_position.y) < 3.0, "au sol")
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 6.0), "puis arrivée à %.1f m" % _loin())


func _choisir_un_objet() -> void:
	print("-- L'objet au choix --")
	var recus: Array = []
	_dialogue.objet_recu.connect(func(cle: String) -> void: recus.append(cle))
	_donnees.personnage.definir_niveau(12)
	await _parler()
	_verifier(_dialogue.est_ouvert() and _dialogue.bouton_rendre.visible, "« %s »" % _dialogue.texte.text)
	await _cliquer(_dialogue.bouton_rendre)
	var boutons: Array = _dialogue.choix.boutons
	# Une ligne de plus : l'argent à la place d'un objet.
	_verifier(boutons.size() == Catalogue.lister_equipements().size() + 1 and _dialogue.choix.is_visible_in_tree()
		and _dialogue.bouton_prendre.disabled, "%d objets, « Prendre » attend un choix" % (boutons.size() - 1))
	_verifier(_donnees.quetes.situation(QUETE) == "a_rendre", "rien n'est encore rendu")
	for taille in [Vector2i(1152, 648), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await process_frame
		await process_frame
		_verifier(root.get_visible_rect().encloses(_dialogue.panneau.get_global_rect()),
			"la fenêtre tient dans %s" % taille)
	print("     ", boutons.map(func(b: Button) -> String: return b.text))
	await _touche(KEY_ESCAPE)
	_verifier(not _dialogue.est_ouvert() and _donnees.quetes.situation(QUETE) == "a_rendre", "Échap : rien de perdu")
	await _parler()
	await _cliquer(_dialogue.bouton_rendre)
	_donnees.inventaire.ajouter("dague", 24)
	await _cliquer(_bouton("dague"))
	await _cliquer(_dialogue.bouton_prendre)
	_verifier(_dialogue.texte.text == _dialogue.SAC_PLEIN and _donnees.quetes.situation(QUETE) == "a_rendre" and recus.is_empty(),
		"sac plein : « %s », et la récompense attend" % _dialogue.texte.text)
	_donnees.inventaire.retirer("dague", 24)
	await _cliquer(_bouton("hache"))
	_verifier(not _dialogue.bouton_prendre.disabled and _dialogue.choix.choisi() == _bouton("hache").get_meta("cle"),
		"un seul choisi, le dernier cliqué")
	var niveau: int = _donnees.personnage.obtenir_niveau()
	var hache: String = Butin.au_niveau(_donnees, "hache", "legendaire")
	_verifier(hache == "hache:legendaire:12:force"
		and _dialogue.choix.choisi() == hache and _bouton("hache").text.begins_with("Hache — Dégâts +")
		and _bouton("hache").tooltip_text.contains(Butin.nom(hache) + "\n"),
		"au niveau du joueur (%d) : « %s », et « %s » dans l'info-bulle" % [niveau, _bouton("hache").text, Butin.nom(hache)])
	await _cliquer(_dialogue.bouton_prendre)
	_verifier(recus == [hache] and _donnees.inventaire.compter(hache) == 1
		and _donnees.personnage.obtenir_niveau() == niveau + 1, "reçu : %s, et 1 niveau" % [recus])
	var messages: Array = _scene.get_node("ButinJoueur")._messages.get_children().map(func(l: Label) -> String: return l.text)
	_verifier("Reçu : Hache, niveau 12 (Légendaire)" in messages, "écrit à l'écran : %s" % [messages])
	_verifier(_dialogue.bouton_accepter.visible and not _dialogue.choix.visible,
		"elle propose la suite : « %s »" % _dialogue.texte.text)


func _elle_rentre() -> void:
	print("-- Elle rentre --")
	await _touche(KEY_ESCAPE)
	await _poser(_joueur.global_position + Vector3(12.0, 0.0, 0.0))
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 6.0), "sans réponse, elle suit encore")
	await _parler()
	await _cliquer(_dialogue.bouton_accepter)
	var ici := _maelle.global_position
	await _attendre(1.0)
	_verifier(_ecart(ici, _maelle.global_position) < 0.5, "fenêtre ouverte : elle ne part pas")
	await _touche(KEY_ESCAPE)
	await _attendre(1.0)
	_verifier(_ecart(_maelle.global_position, _place) < _ecart(ici, _place) - 3.0, "quête acceptée : elle repart")
	await _rentree()


# Sa place est à près de 200 m de CHAMP depuis que l'on part du sud : elle ne fait
# pas la course, elle s'arrête et attend qu'on ne la voie plus. On se détourne.
func _rentree() -> void:
	var rentree := func() -> bool: return _suite.etat == _suite.Etat.A_SA_PLACE
	if not await _jusqu_a(rentree, 15.0):
		print("  (elle attend à %.1f m du joueur, %s : on se détourne)"
			% [_loin(), _maelle.global_position.snappedf(0.1)])
		var ici := _joueur.global_position
		_tourner_vers(ici + _a_plat(ici - _maelle.global_position).normalized()
			+ _a_plat(ici - _place).normalized())
	_verifier(await _jusqu_a(rentree, 10.0)
		and _ecart(_maelle.global_position, _place) < 0.1, "revenue à sa place (%s, à %.1f m, en %s)"
		% [_suite.Etat.keys()[_suite.etat], _ecart(_maelle.global_position, _place), _maelle.global_position.snappedf(0.1)])
	_verifier(_maelle.collision_layer != 0 and _maelle.lecteur.current_animation == "pnj/" + _maelle.donnees["animations"]["repos"],
		"elle y reprend corps et son repos")


func _refuser() -> void:
	print("-- Refuser --")
	for i in SQUELETTES:
		_donnees.quetes.noter_mort("squelette")
	await _poser(_place + Vector3(0.0, 0.0, 8.0))  # plus loin, un pin serait entre la caméra et elle
	await _jusqu_a(func() -> bool: return _loin() < 3.0, 9.0)
	_donnees.quetes.rendre(QUETE, _donnees.personnage, _donnees.inventaire, "arc:legendaire")
	await _parler()
	_verifier(_dialogue.est_ouvert(), "elle attend la réponse")
	await _cliquer(_dialogue.bouton_refuser)
	_verifier(not _dialogue.est_ouvert() and _maelle.get_node("Marque").text == "!", "refusée : toujours proposée")
	await _rentree()


## La partie est relue pendant qu'elle attend une réponse.
func _recharger() -> void:
	print("-- Recharger --")
	_quete_faite()
	var partie: Dictionary = JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire()))
	_donnees.charger_dictionnaire(partie)
	await _ouvrir("res://scenes/essai.tscn")
	await _chemins_prets()
	await _poser(CHAMP + Vector3(-15.0, 0.0, 0.0))
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 15.0),
		"partie relue loin d'elle : elle est là, à %.1f m" % _loin())
	_donnees.quetes.rendre(QUETE, _donnees.personnage, _donnees.inventaire, "arc:legendaire")
	_donnees.quetes.accepter(QUETE)
	_donnees.charger_dictionnaire(JSON.parse_string(JSON.stringify(_donnees.vers_dictionnaire())))
	await _ouvrir("res://scenes/essai.tscn")
	await _chemins_prets()
	await _attendre(2.0)
	_verifier(_ecart(_maelle.global_position, _place) < 0.1, "relue quête en cours : elle est à sa place")
	# Machine chargée : sans chemins, elle ne pourrait pas rejoindre dans la suite.
	await _chemins_prets()


func _joueur_perche() -> void:
	print("-- Joueur perché --")
	for i in SQUELETTES:
		_donnees.quetes.noter_mort("squelette")
	var socle := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(4.0, 1.0, 4.0)
	socle.add_child(forme)
	_scene.add_child(socle)
	socle.global_position = CHAMP + Vector3(-40.0, 30.0, 0.0)
	await _poser(socle.global_position + Vector3.UP * 0.5)
	await _attendre(8.0)
	_verifier(_maelle.global_position.y < 5.0, "elle reste au sol (%.1f m)" % _maelle.global_position.y)
	socle.free()
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0 and _joueur.is_on_floor(), 15.0),
		"redescendu : elle arrive")


## Le joueur est là où aucun chemin ne mène : elle s'arrête au plus près, sans
## disparaître et réapparaître sans fin.
func _hors_des_chemins() -> void:
	print("-- Hors des chemins --")
	await _poser(CHAMP)
	await _jusqu_a(func() -> bool: return _loin() < 3.0, 9.0)
	var vraie: Node = _suite._navigation
	_suite._navigation = CheminsCourts.new(vraie, _joueur)
	await _poser(CHAMP + Vector3(0.0, 0.0, 12.0))
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 4.0, 6.0), "arrêtée au plus près, à %.1f m" % _loin())
	var avant := _maelle.global_position
	var saut := 0.0
	for i in 60 * 6:
		await physics_frame
		saut = maxf(saut, _ecart(avant, _maelle.global_position))
		avant = _maelle.global_position
	_verifier(saut < 1.0 and _loin() < 4.0, "elle y reste, sans réapparaître (%.1f m)" % _loin())
	_suite._navigation.free()
	_suite._navigation = vraie


## La mort de la carte d'essai fera repartir les quêtes de zéro et rouvrira la
## carte : dans un cas comme dans l'autre, elle est à sa place.
func _tout_perdre() -> void:
	print("-- Tout perdre --")
	_verifier(_suite.etat == _suite.Etat.REJOINT, "elle accompagne le joueur")
	_donnees.charger_dictionnaire(_debut)
	_verifier(_donnees.quetes.situation(QUETE) == "a_donner" and _suite.etat == _suite.Etat.RENTRE,
		"quêtes remises à zéro, même carte : elle repart")
	await _poser(_scene.get_node("SpawnPoint").global_position)
	await _rentree()
	_verifier(_maelle.get_node("Marque").text == "!", "sa quête est à nouveau proposée")
	_quete_faite()
	await _attendre(1.0)
	_donnees.charger_dictionnaire(_debut)
	await _ouvrir("res://scenes/essai.tscn")
	await _attendre(1.0)
	_verifier(_ecart(_maelle.global_position, _place) < 0.1 and _suite.etat == _suite.Etat.A_SA_PLACE
		and _maelle.get_node("Marque").text == "!", "carte rouverte : elle est à sa place, « ! »")
	await _chemins_prets()
	_quete_faite()
	await _poser(_place + Vector3(0.0, 0.0, 15.0))
	_verifier(await _jusqu_a(func() -> bool: return _loin() < 3.0, 9.0),
		"et elle rejoint de nouveau après trois squelettes (%.1f m)" % _loin())


func _carte_de_jeu() -> void:
	print("-- Carte de jeu --")
	_donnees.charger_dictionnaire(_debut)
	await _ouvrir("res://scenes/main.tscn")
	await _attendre(1.0)
	_quete_faite(10)
	await _attendre(3.0)
	_verifier(_suite == null and _ecart(_maelle.global_position, _place) < 0.1, "elle ne bouge pas")
	await _poser(_place + Vector3(0.0, 0.0, 2.5))
	await _parler()
	await _cliquer(_dialogue.bouton_rendre)
	_verifier(_donnees.quetes.nombre_rendues(QUETE) == 1 and not _dialogue.choix.visible,
		"rendue en un clic, sans objet au choix")


# --- Outils -------------------------------------------------------------------

# La carte des chemins se calcule en vrai temps, pendant une à deux secondes.
func _chemins_prets() -> void:
	while not _suite._navigation.est_prete():
		await physics_frame


func _attendre(secondes: float) -> void:
	for i in ceili(secondes * 60.0):
		await physics_frame


func _jusqu_a(condition: Callable, limite: float) -> bool:
	for i in ceili(limite * 60.0):
		if condition.call():
			return true
		await physics_frame
	return condition.call()


func _ecart(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _loin() -> float:
	return _ecart(_maelle.global_position, _joueur.global_position)


# Au-dessus du sol : le terrain monte et descend. [param ou] déjà haut : un perchoir.
func _poser(ou: Vector3) -> void:
	if ou.y < 20.0:
		var rayon := PhysicsRayQueryParameters3D.create(Vector3(ou.x, 60.0, ou.z), Vector3(ou.x, -20.0, ou.z),
			1, [_joueur.get_rid()])
		ou = _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)["position"]
	_joueur.global_position = ou + Vector3.UP * 0.3
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	await physics_frame


func _tourner_vers(but: Vector3) -> void:
	var vers := but - _joueur.global_position
	_pivot.rotation.y = atan2(-vers.x, -vers.z)
	_pivot.aligner_le_heros()


func _parler() -> void:
	_tourner_vers(_maelle.global_position)
	await _attendre(0.3)
	await process_frame
	var ou := _camera.unproject_position(_maelle.global_position + Vector3.UP * 1.2)
	await _clic(ou, MOUSE_BUTTON_RIGHT)


func _cliquer(cible: Control) -> void:
	await process_frame
	await _clic(cible.get_global_rect().get_center(), MOUSE_BUTTON_LEFT)


func _clic(ou: Vector2, bouton: MouseButton) -> void:
	var mouvement := InputEventMouseMotion.new()
	mouvement.position = ou
	root.push_input(mouvement, true)
	await process_frame
	await process_frame
	for enfonce in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = bouton
		clic.position = ou
		clic.pressed = enfonce
		root.push_input(clic, true)
		await process_frame
	await process_frame


func _touche(code: Key) -> void:
	for enfoncee in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = code
		touche.keycode = code
		touche.pressed = enfoncee
		Input.parse_input_event(touche)
		await process_frame
	await process_frame
