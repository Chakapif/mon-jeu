extends Node3D
## =============================================================================
## donjon_abime.gd — Le donjon fume, puis brûle, quand le château perd sa vie
## =============================================================================
## Posé par vagues_chateau.gd. Rien ne casse : on voit de loin où en est le château, et tout
## redevient propre dès qu'il est réparé. Sans lampe, pour ne rien coûter.
## Réglages : assauts.json, clé « abime » (points en mètres, autour de « centre »).

const Assaut := preload("res://scripts/assaut.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const SUIE := Color(0.8, 0.77, 0.74)
const NOIRE := Color(0.45, 0.42, 0.4)  # la fumée d'un vrai feu
const VENT := Vector3(0.35, 1.0, 0.15)

var fumees: Array[CPUParticles3D] = []
var flammes: Array[Node3D] = []

var _assaut: Assaut
var _fiche: Dictionary
var _fume := false
var _brule := false


static func poser(vagues: Node, assaut: Assaut) -> void:
	if Assaut.reglages().get("abime", {}).get("actif", false):
		vagues.add_child((load("res://scripts/donjon_abime.gd") as GDScript).new(assaut))


func _init(assaut: Assaut) -> void:
	name = "DonjonAbime"
	_assaut = assaut
	_fiche = Assaut.reglages()["abime"]


func _ready() -> void:
	global_position = Vector3(_fiche["centre"][0], 0.0, _fiche["centre"][1])
	for point: Array in _fiche["fumees"]:
		fumees.append(_fumee(Vector3(point[0], point[1], point[2]), float(point[3])))
	for point: Array in _fiche["flammes"]:
		var flamme := Flamme.poser(self, Vector3(point[0], point[1], point[2]), float(point[3]), 0.0)
		flamme.eteindre(0.0)
		flammes.append(flamme)


# Regardée à chaque image, et pas au signal : une partie rouverte change sa vie sans prévenir.
func _process(_delta: float) -> void:
	var fume := _assaut.vie < float(_fiche["fume_sous"])
	var brule := _assaut.vie < float(_fiche["brule_sous"])
	if fume != _fume or brule != _brule:
		for fumee in fumees:
			fumee.emitting = fume
			fumee.color = NOIRE if brule else Color.WHITE
	if brule != _brule:
		for flamme in flammes:
			if brule:
				flamme.allumer()
			else:
				flamme.eteindre()
	_fume = fume
	_brule = brule


# Les bouffées de la poussière de pierre, sans fin et poussées par le vent.
func _fumee(ou: Vector3, taille: float) -> CPUParticles3D:
	var fumee := Poussiere.preparer(Vector3.ONE * 0.25 * taille, 14, 1.3 * taille, Vector3.ZERO, 5.0, SUIE)
	fumee.name = "Fumee"
	fumee.position = ou
	fumee.one_shot = false
	fumee.explosiveness = 0.0
	fumee.direction = VENT
	fumee.spread = 12.0
	fumee.gravity = VENT * 0.2
	fumee.initial_velocity_min = 1.4 + 0.3 * taille
	fumee.initial_velocity_max = 2.0 + 0.5 * taille
	fumee.damping_min = 0.0
	fumee.damping_max = 0.15
	add_child(fumee)
	return fumee
