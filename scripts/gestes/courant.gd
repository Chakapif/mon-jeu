extends Node3D
## =============================================================================
## courant.gd — Geste à essayer : conduire sous l'eau, dans les courants
## =============================================================================
## Une grande boule d'eau dans le ciel, un réseau de courants, trois oursins à
## pousser au dash dans l'anneau vert. À un carrefour sur deux, un courant est
## dévié vers l'extérieur : y rester éjecte de la boule, on revient au départ.
##
## C'est l'essai du geste du Kraken. La conduite elle-même est dans
## boss_final/eau (reseau_courants.gd, conduite.gd, oursins.gd) : la régler ici
## la règle aussi pour le combat. Tous les nombres : data/gestes/courant.json.
##
## On ne perd rien : pendant l'essai le joueur est invincible et la sauvegarde
## automatique est arrêtée ; arreter() lui rend tout ce qu'il avait.

signal fini(reussi: bool)

const Reseau := preload("res://scripts/boss_final/eau/reseau_courants.gd")
const Conduite := preload("res://scripts/boss_final/eau/conduite.gd")
const Oursins := preload("res://scripts/boss_final/eau/oursins.gd")
const BouleDEau := preload("res://scripts/boss_final/eau/boule_d_eau.gd")
const CHEMIN_REGLAGES := "res://scripts/bdd/data/gestes/courant.json"

var reglages: Dictionary
var reseau: Node3D
var conduite: Node3D
var oursins: Node3D
## Oursins déjà passés dans l'anneau.
var reussis := 0
## Nombre de fois où le joueur a été éjecté de la boule.
var ejections := 0

var _joueur: CharacterBody3D
var _avant := {}
var _dormeurs := {}         # dragons mis au repos : nœud -> [mode, visible]
var _carrefours := 0
var _branche_vue := -1      # branche pour laquelle on a déjà choisi
var _chute := -1.0          # secondes de chute restantes
var _fin := -1.0
var _lampes: Array[MeshInstance3D] = []
var _eau: Environment
var _phrase: CanvasLayer
var _hasard := RandomNumberGenerator.new()


func _init() -> void:
	reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN_REGLAGES))


func _ready() -> void:
	set_physics_process(false)


func _exit_tree() -> void:
	arreter()


func demarrer(joueur: Node3D) -> void:
	if _joueur != null:
		return
	_joueur = joueur
	var lieu: Array = reglages["lieu"]
	global_position = Vector3(lieu[0], lieu[1], lieu[2])
	_retenir()
	reseau = Reseau.new()
	add_child(reseau)
	reseau.construire(reglages["plan"], reglages["courants"], reglages["rayon_boule_m"])
	oursins = Oursins.new()
	add_child(oursins)
	oursins.preparer(reseau, reglages["oursins"])
	for depart in reglages["oursins"]["departs"]:
		oursins.ajouter(int(depart["branche"]), depart["distance_m"])
	oursins.au_but.connect(_sur_oursin_arrive)
	var boule := BouleDEau.new(reglages["rayon_boule_m"])
	add_child(boule)
	_eau = boule.ambiance
	_creer_anneau()
	conduite = Conduite.new()
	add_child(conduite)
	conduite.prendre(_joueur, reseau, reglages["conduite"])
	conduite.ejecte.connect(_sur_ejection)
	_au_depart()
	_montrer_phrase()
	set_physics_process(true)


## Rend au joueur sa place, sa vitesse, sa caméra, sa vie et sa mana. Peut être
## appelée plusieurs fois.
func arreter() -> void:
	if _joueur == null:
		return
	set_physics_process(false)
	conduite.rendre()
	_rendre()
	_joueur = null
	visible = false


func _physics_process(delta: float) -> void:
	reseau.avancer(delta)
	oursins.avancer(delta)
	if _chute >= 0.0:
		_tomber(delta)
	else:
		conduite.avancer(delta)
		oursins.heurter(conduite)
		_choisir_une_deviation()
	if _fin >= 0.0:
		_fin -= delta
		if _fin < 0.0:
			arreter()
			fini.emit(true)


# --- Les règles de l'essai ----------------------------------------------------

func _au_depart() -> void:
	var depart: Dictionary = reglages["depart"]
	reseau.retablir(int(depart["branche"]))
	_branche_vue = int(depart["branche"])
	conduite.placer(int(depart["branche"]), depart["distance_m"])
	conduite.montrer_bulle(true)
	_camera().environment = _eau


# À l'approche d'un carrefour, un courant qui en part est visé, une fois sur N.
func _choisir_une_deviation() -> void:
	var ici: int = conduite.branche
	if ici < 0 or ici == _branche_vue or reseau.branches[ici].est_deviee \
			or reseau.longueur(ici) - conduite.distance > float(reglages["deviation"]["vue_avant_m"]):
		return
	_branche_vue = ici
	if reseau.suivantes(ici).size() < 2:
		return  # une seule route : pas de choix à faire
	_carrefours += 1
	if _carrefours % int(reglages["deviation"]["un_carrefour_sur"]) != 0:
		return
	var choix: Array = reseau.suivantes(ici).filter(func(i: int) -> bool:
		return reseau.branches[i].sorte != "but")
	reseau.annoncer(choix[_hasard.randi() % choix.size()])


func _sur_ejection() -> void:
	if _chute >= 0.0:
		return
	ejections += 1
	_chute = float(reglages["chute_s"])
	conduite.montrer_bulle(false)
	_camera().environment = _avant["ambiance"]


func _tomber(delta: float) -> void:
	_joueur.velocity.y -= _joueur.gravite * delta
	_joueur.move_and_slide()
	_chute -= delta
	if _chute < 0.0:
		_au_depart()


func _sur_oursin_arrive(_oursin: int) -> void:
	reussis += 1
	if reussis <= _lampes.size():
		(_lampes[reussis - 1].mesh.material as StandardMaterial3D).emission_energy_multiplier = 3.0
	if oursins.presents() == 0:
		_fin = float(reglages["fin_s"])


# --- Ce qu'on prend au joueur, et ce qu'on lui rend ---------------------------

func _retenir() -> void:
	var stats := _joueur.get_node("StatsVitales")
	var rig := _joueur.get_node("CameraPivot")
	var sauvegarde := get_node("/root/Sauvegarde")
	_avant = {
		"position": _joueur.global_position, "vitesse": _joueur.velocity, "cap": _joueur.cap,
		"heros": _joueur.get_node("Knight").rotation,
		"vue": rig.rotation, "bascule": rig.get_node("PitchPivot").rotation,
		"bras": rig.get_node("PitchPivot/SpringArm3D").spring_length,
		"ambiance": _camera().environment, "champ": _camera().fov,
		"invincible": stats.invincible, "pv": stats.pv_courants, "mana": stats.mana_courante,
		"sauvegarde": sauvegarde.actif,
	}
	# Écrite au sol, avant de partir ; plus rien ensuite jusqu'au retour.
	if sauvegarde.actif:
		sauvegarde._sauvegarder_partie()
		sauvegarde.actif = false
	stats.invincible = true
	for dragon in get_tree().get_nodes_in_group("dragon_combat"):
		var corps: Node3D = dragon.get_parent()  # il tournerait autour du joueur
		_dormeurs[corps] = [corps.process_mode, corps.visible]
		corps.process_mode = Node.PROCESS_MODE_DISABLED
		corps.visible = false


func _rendre() -> void:
	get_node("/root/Sauvegarde").actif = _avant["sauvegarde"]
	for corps in _dormeurs:
		if is_instance_valid(corps):
			corps.process_mode = _dormeurs[corps][0]
			corps.visible = _dormeurs[corps][1]
	_dormeurs = {}
	if not is_instance_valid(_joueur) or not _joueur.is_inside_tree():
		return
	var stats := _joueur.get_node("StatsVitales")
	stats.invincible = _avant["invincible"]
	stats.soigner(_avant["pv"] - stats.pv_courants)
	stats.restaurer_mana(_avant["mana"] - stats.mana_courante)
	var rig := _joueur.get_node("CameraPivot")
	rig.rotation = _avant["vue"]
	rig.get_node("PitchPivot").rotation = _avant["bascule"]
	rig.get_node("PitchPivot/SpringArm3D").spring_length = _avant["bras"]
	_camera().environment = _avant["ambiance"]
	_camera().fov = _avant["champ"]
	_joueur.global_position = _avant["position"]
	_joueur.velocity = _avant["vitesse"]
	_joueur.cap = _avant["cap"]
	_joueur.get_node("Knight").rotation = _avant["heros"]
	_joueur.reset_physics_interpolation()


func _camera() -> Camera3D:
	return _joueur.get_node("CameraPivot/PitchPivot/SpringArm3D/Camera3D")


# --- Le décor -----------------------------------------------------------------

# L'anneau vert, au bout de la branche « but », et ses lampes : une par oursin.
func _creer_anneau() -> void:
	var but := 0
	for i in reseau.branches.size():
		if reseau.branches[i].sorte == "but":
			but = i
	var fin: float = reseau.longueur(but)
	var anneau := Node3D.new()
	add_child(anneau)
	anneau.position = reseau.point(but, fin)
	anneau.basis = Basis.looking_at(reseau.tangente(but, fin))
	var tore := TorusMesh.new()
	tore.inner_radius = 6.5
	tore.outer_radius = 8.0
	tore.material = _lumiere(Color(0.3, 1.0, 0.5), 0.9)
	var visuel := MeshInstance3D.new()
	visuel.mesh = tore
	visuel.rotation.x = PI / 2.0
	anneau.add_child(visuel)
	var total: int = oursins.liste.size()
	for n in total:
		var ampoule := SphereMesh.new()
		ampoule.radius = 1.1
		ampoule.height = 2.2
		ampoule.material = _lumiere(Color(0.9, 1.0, 0.9), 0.0)
		var lampe := MeshInstance3D.new()
		lampe.mesh = ampoule
		var angle := PI / 2.0 + (n - (total - 1) / 2.0) * 0.6
		lampe.position = Vector3(cos(angle), sin(angle), 0.0) * 9.6
		anneau.add_child(lampe)
		_lampes.append(lampe)


func _lumiere(couleur: Color, energie: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur * 0.5
	m.emission_enabled = true
	m.emission = couleur
	m.emission_energy_multiplier = energie
	return m


func _montrer_phrase() -> void:
	_phrase = CanvasLayer.new()
	var texte := Label.new()
	texte.text = reglages["phrase"] % ["pas_gauche", "pas_droite", "sauter", "descendre"].map(_touche)
	texte.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	texte.grow_horizontal = Control.GROW_DIRECTION_BOTH
	texte.offset_top = 90.0
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.add_theme_font_size_override("font_size", 22)
	texte.add_theme_constant_override("outline_size", 8)
	texte.add_theme_color_override("font_outline_color", Color.BLACK)
	texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_phrase.add_child(texte)
	add_child(_phrase)
	get_tree().create_timer(float(reglages["phrase_s"]), false).timeout.connect(_phrase.queue_free)


# Le nom de la touche sur le clavier du joueur, quelle que soit sa disposition.
func _touche(action: String) -> String:
	for evenement in InputMap.action_get_events(action):
		if evenement is InputEventKey:
			var code: int = evenement.physical_keycode
			if DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(code)
			return "Espace" if code == KEY_SPACE else OS.get_keycode_string(code)
	return "?"
