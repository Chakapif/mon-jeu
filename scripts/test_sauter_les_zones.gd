extends SceneTree
## =============================================================================
## test_sauter_les_zones.gd — Sauter évite les zones au sol des dragons
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sauter_les_zones.gd
## Sur Jeanzantest, une zone dessinée au sol ne touche plus au-dessus de
## « hauteur_des_zones_m » (styles.json). La Carte d'essai garde ses hauteurs.
## Le héros garde son bouclier levé : un coup mortel y laisse une étincelle, et
## l'évènement du dragon n'est pas remis à zéro par sa mort.

const Cartes := preload("res://scripts/cartes.gd")
const PLAINE := Vector3(-110.0, 0.2, 60.0)

var _echecs := 0
var _coups := 0  # coups mortels arrêtés par le bouclier
var _donnees: Node
var _joueur: CharacterBody3D
var _attaques: Node
var _salve: Node
var _sol: Vector3


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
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
	await _images(30)
	current_scene.get_node("BulleEnnemis").process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	var evenement := get_first_node_in_group("evenement_manche")
	await evenement._presenter("dragon_volant", true)
	_attaques = evenement._acteur("dragon_volant").get_node("Attaques")
	_attaques.set_physics_process(false)
	var boss := get_first_node_in_group("boss")
	boss._joueur = _joueur
	_salve = boss.get_node("SalveMeteores")
	_salve.set_physics_process(false)
	_sol = _attaques._sol(PLAINE + Vector3.UP * 5.0)


# Le héros vivant, à [param hauteur] mètres au-dessus du sol de la zone.
func _placer(hauteur: float) -> void:
	var combat := _joueur.get_node("CombatJoueur")
	combat._recharges.clear()
	_donnees.personnage.restaurer_tout()
	combat.lancer("blocage")
	combat._bouclier = 1000.0
	_joueur.global_position = _sol + Vector3(0.0, hauteur, 1.0)
	_joueur.velocity = Vector3.ZERO
	await _images(2)
	_joueur.global_position = _sol + Vector3(0.0, hauteur, 1.0)
	_joueur.velocity = Vector3.ZERO


func _pique() -> void:
	_attaques.zone_centre = _sol
	_attaques._impact()


func _flaque() -> void:
	_attaques.zone_centre = _sol
	_attaques._allumer_la_flaque()
	_attaques._horloge += 1.5
	_bruler()
	for flaque in _attaques.flaques:
		flaque.retirer()


func _bruler() -> void:
	var ici := _joueur.global_position
	_attaques._faire_vivre_le_feu(0.0, ici, ici)


func _meteorite() -> void:
	_salve.zones.assign([_sol])
	_salve._dessiner(_sol)
	_salve._meteores = [null]
	_salve._exploser(0)
	_salve.annuler()


func _touche(attaque: Callable, hauteur: float) -> bool:
	await _placer(hauteur)
	var avant := _coups
	attaque.call()
	await _images(2)
	return _coups > avant


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	node_added.connect(func(n: Node) -> void: _coups += int(String(n.name).begins_with("Etincelle")))
	# Pour chaque attaque : [hauteurs où elle touche], [hauteurs où elle épargne].
	for carte in ["jeanzantest", "essai"]:
		print("\n-- %s --" % carte)
		await _aller(carte)
		var attendus: Array = [["le piqué du dragon vert", _pique, [0.0, 1.6, 2.4], [2.6, 5.0]],
			["la flaque de feu", _flaque, [0.0, 1.6, 2.4], [2.6, 5.0]],
			["une météorite de Cethiel", _meteorite, [0.0, 1.6, 2.4], [2.6, 3.8]]] if carte == "jeanzantest" else \
			[["le piqué du dragon vert", _pique, [0.0, 2.6, 7.8], [8.2]],
			["la flaque de feu", _flaque, [0.0, 2.6, 7.8], [8.2]],
			["une météorite de Cethiel", _meteorite, [0.0, 2.6, 3.8], [4.2]]]
		for cas in attendus:
			var fautes := []
			for hauteur in cas[2]:
				if not await _touche(cas[1], hauteur):
					fautes.append("%.1f m : épargné" % hauteur)
			for hauteur in cas[3]:
				if await _touche(cas[1], hauteur):
					fautes.append("%.1f m : touché" % hauteur)
			_verifier(fautes.is_empty(), "%s : touche à %s m, épargne à %s m %s" % [cas[0], cas[2], cas[3], fautes])
		if carte == "jeanzantest":
			await _de_vrais_sauts()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _sauter() -> void:
	Input.action_press("sauter")
	await _images(2)
	Input.action_release("sauter")


func _de_vrais_sauts() -> void:
	for cas in [["cuirasse", 1], ["cape_elfe", 2]]:
		_donnees.inventaire.ajouter(cas[0])
		_donnees.equiper("torse", cas[0])
		await _images(2)
		await _placer(0.0)
		await _images(20)
		_joueur.global_position = _sol + Vector3(0.0, 0.1, 1.0)
		await _images(20)
		var avant := _coups
		await _sauter()
		await _images(22)
		if cas[1] == 2:
			await _sauter()
			await _images(20)
		var haut := _joueur.global_position.y - _sol.y
		_pique()
		await _images(2)
		_verifier((_coups > avant) == (cas[1] == 1), "%d saut(s), %.1f m : %s" % [cas[1], haut, "touché" if cas[1] == 1 else "épargné"])
	# Retombé dans une flaque encore allumée, on brûle.
	_attaques.zone_centre = _sol
	_attaques._allumer_la_flaque()
	_attaques._horloge += 1.5
	_joueur.global_position = _sol + Vector3(0.0, 3.0, 1.0)
	_joueur.velocity = Vector3.ZERO
	await _images(2)
	var avant := _coups
	_bruler()
	var en_l_air := _coups == avant
	for i in 60:
		await physics_frame
		_bruler()
		if _coups > avant:
			break
	_verifier(en_l_air and _coups > avant, "retomber dans une flaque allumée brûle")
	for flaque in _attaques.flaques:
		flaque.retirer()
