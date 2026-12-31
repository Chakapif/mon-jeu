extends SceneTree
## =============================================================================
## allure.gd — La façon de bouger du héros et d'un ennemi, écrite image par image
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/allure.gd -- sortie.json
## Un parcours dans le ciel de la carte d'essai : sauts, pentes, marches, murs de biais, passages étroits, chute, sol
## bosselé. Les vraies touches pour le héros ; pour l'ennemi, son vrai pas. On le lance avec deux moteurs de physique
## (ou deux versions), puis comparer_allure.py dit ce qui a changé. Aucun résultat n'est bon ou mauvais en soi.

const CIEL := Vector3(0, 300, 0)
const IMAGES := 100
const VITESSE_ENNEMI := 7.0
const LARGE := 8.0
const A_L_ECART := Vector3(-200, 60, 0)  # celui qui ne court pas ne gêne pas l'autre

var _heros: CharacterBody3D
var _ennemi: CharacterBody3D
var _couloirs := {}  # nom -> x du couloir


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file("res://scenes/essai.tscn")
	for i in 200:
		await physics_frame
	for e in get_nodes_in_group("ennemis"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Joueur").personnage.immortel = true
	_heros = current_scene.get_node("Player")
	_ennemi = load("res://scenes/ennemi.tscn").instantiate()
	_ennemi.id_pnj = "squelette_guerrier"
	current_scene.add_child(_ennemi)
	_ennemi.set_physics_process(false)
	_construire()
	for i in 5:
		await physics_frame
	var suites := {"moteur": str(ProjectSettings.get_setting("physics/3d/physics_engine")), "heros": {}, "ennemi": {}}
	for nom: String in _couloirs:
		suites["heros"][nom] = await _faire_courir(nom)
		suites["ennemi"][nom] = _faire_marcher(nom)
	var mots := OS.get_cmdline_user_args()
	var sortie := FileAccess.open(mots[0] if not mots.is_empty() else "allure.json", FileAccess.WRITE)
	sortie.store_string(JSON.stringify(suites))
	print("ALLURE %s : %d couloirs, héros et ennemi" % [suites["moteur"], _couloirs.size()])
	quit()


# Chaque couloir part de z = 0 et avance vers z positif ; l'obstacle commence à z = 4.
func _construire() -> void:
	for nom in ["plat", "saut sur place", "saut en courant", "chute de 25 m"]:
		_couloir(nom)
	for angle: int in [10, 20, 30, 38, 44, 46, 50]:
		var x := _couloir("montée %d°" % angle)
		var a := deg_to_rad(angle)
		_bloc(Vector3(x, 6.0 * sin(a) - 0.5 * cos(a), 4.0 + 6.0 * cos(a) + 0.5 * sin(a)), Vector3(LARGE, 1, 12), Vector3(-a, 0, 0))
	for angle: int in [20, 38, 44]:
		var x := _couloir("descente %d°" % angle, 4.0)
		var a := deg_to_rad(angle)
		_bloc(Vector3(x, -20.0 * sin(a) - 0.5 * cos(a), 4.0 + 20.0 * cos(a) - 0.5 * sin(a)), Vector3(LARGE, 1, 40), Vector3(a, 0, 0))
	for haut: float in [0.05, 0.1, 0.2, 0.3, 0.4]:
		var x := _couloir("marches de %.2f m" % haut)
		for i in 8:
			_bloc(Vector3(x, haut * (i + 1) / 2.0, 4.0 + 0.35 * i + 5.0), Vector3(LARGE, haut * (i + 1), 10))
	for angle: int in [0, 10, 14, 16, 30, 60]:
		var x := _couloir("mur de biais %d°" % angle)
		_bloc(Vector3(x, 2, 6), Vector3(20, 4, 0.5), Vector3(0, deg_to_rad(angle), 0))
	for trou: float in [0.65, 0.75, 0.85, 1.0]:
		var x := _couloir("passage de %.2f m" % trou)
		for cote: int in [-1, 1]:
			_bloc(Vector3(x + cote * (trou / 2.0 + 1.5), 2, 6), Vector3(3, 4, 2))
	var x_coin := _couloir("coin rentrant")
	_bloc(Vector3(x_coin - 1.5, 2, 6), Vector3(4, 4, 0.5), Vector3(0, deg_to_rad(40), 0))
	_bloc(Vector3(x_coin + 1.5, 2, 6), Vector3(4, 4, 0.5), Vector3(0, deg_to_rad(-40), 0))
	_bosses(_couloir("sol bosselé", 4.0))


# Son sol va de z = -4 à [param bout].
func _couloir(nom: String, bout := 60.0) -> float:
	var x := _couloirs.size() * 24.0
	_couloirs[nom] = x
	_bloc(Vector3(x, -0.5, (bout - 4.0) / 2.0), Vector3(20, 1, bout + 4.0))
	return x


func _bloc(milieu: Vector3, taille: Vector3, tourne := Vector3.ZERO) -> void:
	var boite := BoxShape3D.new()
	boite.size = taille
	_corps(boite, milieu, tourne)


func _corps(forme: Shape3D, milieu: Vector3, tourne := Vector3.ZERO) -> void:
	var corps := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	corps.position = CIEL + milieu
	corps.rotation = tourne
	current_scene.add_child(corps)


# Comme les sols des mondes : une hauteur par mètre.
func _bosses(x: float) -> void:
	var sol := HeightMapShape3D.new()
	sol.map_width = 17
	sol.map_depth = 65
	var hauteurs := PackedFloat32Array()
	for z in 65:
		for i in 17:
			hauteurs.append(0.45 * sin(z * 0.9) * cos(i * 0.7) - 0.45)
	sol.map_data = hauteurs
	_corps(sol, Vector3(x, 0, 36))


func _depart(nom: String) -> Vector3:
	return CIEL + Vector3(_couloirs[nom], 25.0 if nom.begins_with("chute") else 0.05, 0)


func _faire_courir(nom: String) -> Array:
	var suite := []
	_ennemi.global_position = CIEL + A_L_ECART
	_heros.global_position = _depart(nom)
	_heros.velocity = Vector3.ZERO
	_heros.cap = 0.0
	_heros.get_node("CameraPivot").rotation.y = PI
	if not nom.begins_with("chute"):
		for i in 40:
			await physics_frame
	if not nom.begins_with("chute") and nom != "saut sur place":
		Input.action_press("avancer")
	for i in IMAGES + (60 if nom.begins_with("chute") else 0):
		if nom.begins_with("saut") and i == 10:
			Input.action_press("sauter")
		elif i == 14:
			Input.action_release("sauter")
		await physics_frame
		suite.append(_point(_heros, nom))
	Input.action_release("avancer")
	return suite


func _faire_marcher(nom: String) -> Array:
	var suite := []
	_heros.global_position = CIEL + A_L_ECART
	_ennemi.global_position = _depart(nom)
	_ennemi.velocity = Vector3.ZERO
	for i in IMAGES + (60 if nom.begins_with("chute") else 0):
		var chute := 0.0 if _ennemi.is_on_floor() else _ennemi.velocity.y - 9.8 / 60.0
		_ennemi.velocity = Vector3(0, chute, 0.0 if nom.begins_with("chute") or nom == "saut sur place" else VITESSE_ENNEMI)
		_ennemi._faire_son_pas()
		suite.append(_point(_ennemi, nom))
	return suite


# x, y, z depuis le début du couloir, puis 1 s'il est au sol.
func _point(corps: CharacterBody3D, nom: String) -> Array:
	var p := corps.global_position - CIEL - Vector3(_couloirs[nom], 0, 0)
	return [snappedf(p.x, 0.001), snappedf(p.y, 0.001), snappedf(p.z, 0.001), int(corps.is_on_floor())]
