extends SceneTree
## =============================================================================
## test_sauter_les_zones.gd — Sauter évite les zones au sol des dragons
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_sauter_les_zones.gd
## Sur Jeanzantest, une zone dessinée au sol ne touche plus au-dessus de
## « hauteur_des_zones_m » (styles.json), et le mur de feu du dragon vert ne brûle que
## jusqu'à « mur_de_feu_hauteur_m » (reglages.json) : un double saut le franchit. La
## Carte d'essai garde ses hauteurs.
## Le héros garde son bouclier levé : un coup mortel y est arrêté, le jeu le note, et
## l'évènement du dragon n'est pas remis à zéro par sa mort.

const Cartes := preload("res://scripts/cartes.gd")
const PLAINE := Vector3(-110.0, 0.2, 60.0)


## Reçoit ce que le jeu note de chaque coup, à la place du journal de combat (debug.gd).
class Carnet extends Node:
	var arretes := 0

	func suivre(_ennemi: Node) -> void:  # debug_ennemis.gd le lui demande pour chaque ennemi
		pass

	func annoncer_attaque(_qui: Variant, _nom: String) -> void:
		pass

	func annoncer_soin(_personnage: Personnage, _par: String) -> void:
		pass

	func noter_coup_recu(_brut: int) -> void:
		pass

	func noter_parade() -> void:
		arretes += 1


var _echecs := 0
## Coups mortels arrêtés par le bouclier. L'étincelle, elle, change avec les effets.
var _coups: int:
	get:
		return _carnet.arretes + _brules
var _brules := 0  # par le mur de feu, que le bouclier n'arrête pas
var _carnet := Carnet.new()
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
	Catalogue.forcer_systeme("coups_plafonnes", false)  # ici, qui est touché ; ce que ça coûte : test_dragons_un_coup.gd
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


# Une bande de feu allumée et solide, à [param devant] mètres du sol de la zone.
func _allumer_le_mur(devant: float, demi := 2.0) -> void:
	var arc: Node3D = _attaques.arcs[0]
	arc.bloquant = true
	var points := PackedVector3Array()
	var bords := PackedVector3Array()
	var heures := PackedFloat32Array()
	var fumee := PackedByteArray()
	for i in 13:
		var ici := _attaques._sol(_sol + Vector3(-12.0 + i * 2.0, 5.0, devant)) as Vector3
		points.append(ici)
		bords.append(ici + Vector3(0.0, 0.0, -demi))
		bords.append(ici + Vector3(0.0, 0.0, demi))
		heures.append(_attaques._horloge - 1.0)
		fumee.append(0)
	arc.poser(points, bords, heures, {}, fumee)


# Le mur tue malgré le bouclier levé : le héros est protégé pendant l'essai.
func _mur_brule(avant: Vector3) -> bool:
	var combat := _joueur.get_node("CombatJoueur")
	combat.derniere_attaque = ""
	_donnees.personnage.protege = true
	_attaques._faire_vivre_le_feu(1.0 / 60.0, avant, _joueur.global_position)
	_donnees.personnage.protege = false
	return combat.derniere_attaque != ""


func _mur() -> void:
	_allumer_le_mur(0.0)
	_brules += int(_mur_brule(_joueur.global_position))
	_attaques.arcs[0].retirer()


func _touche(attaque: Callable, hauteur: float) -> bool:
	await _placer(hauteur)
	if _attaques.duel != null:
		_attaques.duel.coups.tout_oublier()  # un feu ne fait payer qu'une fois par passage : chaque essai en est un
	var avant := _coups
	attaque.call()
	await _images(2)
	return _coups > avant


func _lancer() -> void:
	_donnees = root.get_node("Joueur")
	root.add_child(_carnet)
	root.get_node("Debug")._modules["combat"] = _carnet
	# Pour chaque attaque : [hauteurs où elle touche], [hauteurs où elle épargne].
	for carte in ["jeanzantest", "essai"]:
		print("\n-- %s --" % carte)
		await _aller(carte)
		var attendus: Array = [["le piqué du dragon vert", _pique, [0.0, 1.6, 2.4], [2.6, 5.0]],
			["la flaque de feu", _flaque, [0.0, 1.6, 2.4], [2.6, 5.0]],
			["le mur de feu", _mur, [0.0, 1.6, 1.9], [2.1, 5.0]],
			["une météorite de Cethiel", _meteorite, [0.0, 1.6, 2.4], [2.6, 3.8]]] if carte == "jeanzantest" else \
			[["le piqué du dragon vert", _pique, [0.0, 2.6, 7.8], [8.2]],
			["la flaque de feu", _flaque, [0.0, 2.6, 7.8], [8.2]],
			["le mur de feu", _mur, [0.0, 2.1, 7.8], [8.2]],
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
			await _franchir_le_mur()
			await _mur_en_descente()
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


# Court vers le mur le plus large du jeu et saute à [param elan] mètres de la bande
# dessinée, puis encore au plus haut s'il le peut. Vrai s'il passe sans brûler.
func _franchit(elan: float, avec_le_bond := false) -> bool:
	const MUR := 14.0
	const DEMI := 2.6
	_donnees.personnage.restaurer_tout()
	_joueur.global_position = _sol + Vector3(0.0, 0.1, 0.0)
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = 0.0
	_allumer_le_mur(MUR, DEMI)
	await _images(10)
	var brule := false
	var sauts := 0
	Input.action_press("avancer")
	for i in 240:
		var avant := _joueur.global_position
		var fait := avant.z - _sol.z
		if sauts == 0 and fait >= MUR - DEMI - elan:
			sauts = 1
			if avec_le_bond:
				_joueur.get_node("CombatJoueur").lancer("bond")
			else:
				Input.action_press("sauter")
		elif sauts == 1 and not avec_le_bond and not _joueur.is_on_floor() and _joueur.velocity.y <= 0.0:
			sauts = 2
			Input.action_press("sauter")
		await physics_frame
		Input.action_release("sauter")
		brule = brule or _mur_brule(avant)
		if brule or fait > MUR + DEMI + 1.0:
			break
	Input.action_release("avancer")
	var passe := _joueur.global_position.z - _sol.z > MUR + DEMI
	_attaques.arcs[0].retirer()
	await _images(90 if avec_le_bond else 30)
	return passe and not brule


func _franchir_le_mur() -> void:
	print("\n-- Franchir le mur de feu en courant --")
	var elans := range(0, 21).map(func(i: int) -> float: return i * 0.5)
	for cas in [["un saut simple", "cuirasse", {}, false], ["le double saut de la carte", "cuirasse", {"double_saut": 1}, true],
			["le double saut de l'elfe", "cape_elfe", {}, true]]:
		_donnees.inventaire.ajouter(cas[1])
		_donnees.equiper("torse", cas[1])
		_donnees.ameliorations.charger_dictionnaire({"acquises": cas[2], "paliers_choisis": 1})
		await _images(5)
		var bons := []
		for elan: float in elans:
			if await _franchit(elan):
				bons.append(elan)
		_verifier(bons.size() >= 4 if cas[3] else bons.is_empty(), "%s, à %.1f m/s : passe en sautant à %s m du feu" % [cas[0], _joueur.vitesse, bons])
	_donnees.ameliorations.reinitialiser()
	_verifier(await _franchit(4.0, true), "le bond de géant de l'elfe passe")


# Le vrai mur tracé autour d'un héros en (54, -78), près du lac : la pente et un arbre
# l'y posaient sur la barrière invisible, à 2 m du sol, sans brûler.
func _mur_en_descente() -> void:
	const TRONCON := 8
	const ELAN := 4.4
	var navigation = load("res://scripts/navigation_ennemis.gd").pour(_attaques)
	while not navigation.est_prete():
		await physics_frame
	_donnees.equiper("torse", "cuirasse")  # sans la vitesse de la cape
	var arc: Node3D = _attaques.arcs[0]
	_joueur.set_physics_process(false)
	_joueur.global_position = _attaques._sol(Vector3(54.0, 14.0, -78.0)) + Vector3.UP * 0.05
	_attaques._vitesse = Vector3.ZERO
	_attaques.etape = 0
	arc.retirer()
	var trace: bool = _attaques._tracer_l_arc(arc, 0, _attaques._horloge, true)
	_attaques._horloge += 4.0
	arc.avancer(_attaques._horloge)
	var denivele: float = arc.points[TRONCON].y - arc.points[TRONCON - 1].y
	_verifier(trace and arc.bloquant and denivele < -0.3, "près du lac : un vrai mur, en descente de %.2f m" % -denivele)
	var dedans: Vector3 = arc._bords[2 * TRONCON - 2].lerp(arc._bords[2 * TRONCON], 0.05)
	var dehors: Vector3 = arc._bords[2 * TRONCON - 1].lerp(arc._bords[2 * TRONCON + 1], 0.05)
	var sens := Vector3(dehors.x - dedans.x, 0.0, dehors.z - dedans.z).normalized()
	_joueur.global_position = _attaques._sol(dedans - sens * (ELAN + 3.0) + Vector3.UP * 6.0) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = atan2(sens.x, sens.z)
	_joueur.set_physics_process(true)
	_donnees.personnage.restaurer_tout()
	await _images(12)
	var depart := _joueur.global_position
	var saute := false
	var brule := false
	Input.action_press("avancer")
	for i in 200:
		var avant := _joueur.global_position
		if not saute and (avant - depart).dot(sens) >= 3.0:
			saute = true
			Input.action_press("sauter")
		await physics_frame
		Input.action_release("sauter")
		if _mur_brule(avant):
			brule = true
			break
	Input.action_release("avancer")
	var haut := _joueur.global_position.y - (_attaques._sol(_joueur.global_position + Vector3.UP * 0.5) as Vector3).y
	_verifier(saute and brule, "en descente, retombé sur le mur invisible, il brûle (pieds à %.2f m du sol, posé : %s)" % [haut, _joueur.is_on_floor()])
	arc.retirer()
