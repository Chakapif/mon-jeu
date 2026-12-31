extends Node
## =============================================================================
## tour_des_remparts.gd — Le héros fait le tour du château par le chemin de ronde
## =============================================================================
## Posé par main.gd avec la Forteresse du Nord (carte d'essai). Au journal de partie,
## catégorie [remparts] : quand le héros monte sur le chemin de ronde, quand il en
## descend (et jusqu'où il est allé), et chaque tour complet fait sans redescendre,
## le premier d'abord. Réglages : data/remparts.json.
## Le tour se compte à l'angle autour du milieu de la cour : un tour, c'est 360°.
## Pour y aller : le bouton « Rempart ouest » du panneau F1 (rangée « Aller à »), ou /rempart.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const DONNEES := "res://scripts/bdd/data/remparts.json"
const BOUTON := "Lieu_rempart_ouest"

## Les tours complets faits depuis l'ouverture de la carte.
var tours := 0
var reglages: Dictionary

var _dessus := false
var _angle := 0.0       # rad, déjà parcourus dans ce passage sur les murs
var _dernier := 0.0     # rad, l'angle à la dernière visite
var _depuis_ms := 0
var _monte_en := Vector3.ZERO
var _avant := Vector3.ZERO  # la place à la dernière visite
var _attente := 0.0


func _ready() -> void:
	name = "TourDesRemparts"
	add_to_group("tour_des_remparts")
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	Commandes.ajouter("rempart", "pose le héros sur le rempart ouest de la Forteresse du Nord", commande)
	_poser_le_bouton()


func _exit_tree() -> void:
	Commandes.oublier("rempart")


func commande(_arguments: PackedStringArray) -> String:
	poser_sur_le_rempart("la commande /rempart")
	return "Héros posé sur le rempart ouest."


## Le héros, debout sur le chemin de ronde de l'ouest, tourné vers le nord.
func poser_sur_le_rempart(par: String) -> void:
	var heros := get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if heros == null:
		_noter("rempart ouest demandé par %s : pas de héros" % par)
		return
	var depart: Array = reglages["depart"]
	heros.global_position = Vector3(depart[0], depart[1], depart[2])
	heros.velocity = Vector3.ZERO
	_noter("héros posé sur le rempart ouest en %s, par %s" % [_lieu(heros.global_position), par])


# Dans la rangée « Aller à » du panneau F1, à côté du plus haut sommet.
func _poser_le_bouton() -> void:
	for i in 120:
		if not is_inside_tree():
			return  # la carte s'est refermée ; sans F1 (la version des joueurs), il cherche jusqu'au bout
		var panneau := get_tree().get_first_node_in_group("panneau_f1")
		var voisin: Node = null if panneau == null else panneau.find_child("Lieu_sommet", true, false)
		if voisin != null:
			if voisin.get_parent().has_node(BOUTON):
				return
			var bouton := Button.new()
			bouton.name = BOUTON
			bouton.text = "Rempart ouest"
			bouton.pressed.connect(func() -> void:
				_noter("bouton « Rempart ouest » cliqué")
				if panneau.est_ouvert():
					panneau.basculer()
				poser_sur_le_rempart("le bouton du panneau F1"))
			voisin.add_sibling(bouton)
			return
		await get_tree().process_frame


func _physics_process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = float(reglages["pas_s"])
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros != null:
		regarder(heros.global_position)


## Où est le héros : sur les murs ou non. Public pour les tests.
func regarder(ici: Vector3) -> void:
	var dessus := sur_le_chemin_de_ronde(ici)
	var angle := _angle_de(ici)
	if dessus and not _dessus:
		_angle = 0.0
		_depuis_ms = Time.get_ticks_msec()
		_monte_en = ici
		_noter("monté sur le chemin de ronde en %s" % _lieu(ici))
	elif dessus and ici.distance_to(_avant) > float(reglages["saut_m"]):
		_noter("héros déplacé d'un coup de %s à %s : le tour repart de zéro" % [_lieu(_avant), _lieu(ici)])
		_angle = 0.0
		_depuis_ms = Time.get_ticks_msec()
		_monte_en = ici
	elif dessus:
		_angle += wrapf(angle - _dernier, -PI, PI)
		if absf(_angle) >= TAU:
			tours += 1
			var sens := "sens des aiguilles d'une montre" if _angle > 0.0 else "sens inverse des aiguilles d'une montre"
			_noter("%s tour complet du château sans redescendre : %s, %.0f s depuis %s, fini en %s" % [
				"premier" if tours == 1 else "%de" % tours, sens, (Time.get_ticks_msec() - _depuis_ms) / 1000.0,
				_lieu(_monte_en), _lieu(ici)])
			_angle -= signf(_angle) * TAU
			_depuis_ms = Time.get_ticks_msec()
			_monte_en = ici
	elif _dessus:
		_noter("descendu du chemin de ronde en %s, après %.0f° de tour" % [_lieu(ici), rad_to_deg(absf(_angle))])
	_dessus = dessus
	_dernier = angle
	_avant = ici


## Sur le haut des murs de l'enceinte, ou dans le passage d'une tour à cette hauteur.
func sur_le_chemin_de_ronde(ici: Vector3) -> bool:
	if ici.y < float(reglages["bas_m"]) or ici.y > float(reglages["haut_m"]):
		return false
	var axes: Dictionary = reglages["axes_m"]
	var ouest := float(axes["ouest"])
	var est := float(axes["est"])
	var nord := float(axes["nord"])
	var sud := float(axes["sud"])
	var dehors := float(reglages["dehors_m"])
	if ici.x < ouest - dehors or ici.x > est + dehors or ici.z < nord - dehors or ici.z > sud + dehors:
		return false
	var au_bord := minf(minf(ici.x - ouest, est - ici.x), minf(ici.z - nord, sud - ici.z))
	return au_bord < float(reglages["large_m"])


func _angle_de(ici: Vector3) -> float:
	var axes: Dictionary = reglages["axes_m"]
	var milieu := Vector2((float(axes["ouest"]) + float(axes["est"])) / 2.0, (float(axes["nord"]) + float(axes["sud"])) / 2.0)
	return atan2(ici.z - milieu.y, ici.x - milieu.x)


func _lieu(ici: Vector3) -> String:
	return "(%.1f, %.1f, %.1f)" % [ici.x, ici.y, ici.z]


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("remparts", texte)
