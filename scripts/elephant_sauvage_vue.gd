extends Node3D
## =============================================================================
## elephant_sauvage_vue.gd — Ce qu'on voit de l'éléphant sauvage, en plus de son corps
## =============================================================================
## Système « elephant_sauvage » (carte d'essai). Enfant d'elephant.gd, qui l'appelle à
## chaque temps de sa charge ; scène : effets/elephant_sauvage.tscn (terre, poussière,
## éclats). Affichage seulement : les délais, la zone et les coups restent ceux d'elephant.gd.
##
## Avant sa charge, la terre tremble, se fend et se soulève devant lui, avec des pierres
## et de la poussière (effets_zone/annonce.gd, matière « terre »), exactement là où il va
## passer. Elle retombe quand la course finit.
##
## Sonné, aucune étoile : il plie les genoux et balance la tête (geste « sonne » de son
## modèle), il souffle, et contre un mur la pierre lui retombe du crâne.

const EFFETS := preload("res://scenes/effets/elephant_sauvage.tscn")
const ANNONCE := preload("res://scenes/effets_zone/annonce.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const MATIERE := "terre"   # sa ligne dans effets_zone.json
const OS_TETE := "Tete"
const FRONT := Vector3(0.0, 0.5, 1.0)  # m, de l'os de la tête à son front, Z devant

@onready var _elephant: Node3D = get_parent()

var _effets: Node3D
var _squelette: Skeleton3D
var _os := -1
var _couloir: EffetZone   # la terre fendue, de l'annonce à la fin de la course
var _court := false


func _ready() -> void:
	_effets = EFFETS.instantiate()
	add_child(_effets)
	_squelette = _elephant.modele_racine.find_children("*", "Skeleton3D", true, false)[0]
	_os = _squelette.find_bone(OS_TETE)


# Les effets suivent son front, sans pencher avec lui : la poussière tombe droit.
func _process(_delta: float) -> void:
	var tourne := Basis(Vector3.UP, atan2(_elephant.avant().x, _elephant.avant().z))
	_effets.global_transform = Transform3D(tourne, _elephant.global_position)
	var tete := _squelette.global_transform * _squelette.get_bone_global_pose(_os)
	(_effets.get_node("Crane") as Node3D).global_position = tete * FRONT


## Il gratte la terre avant de partir, et elle se fend de lui jusqu'à [param longueur] m.
## [param relief] : point du monde -> hauteur du sol.
func annoncer(longueur: float, demi_largeur: float, relief: Callable) -> void:
	_allumer(["Mottes"])
	_couloir = ANNONCE.instantiate()
	_couloir.name = "CouloirDeCharge"
	_couloir.boss = MATIERE
	_couloir.geste = "esquiver"
	_couloir.relief = relief
	_couloir.add_to_group("annonce_sol")
	add_child(_couloir)
	var sol := EffetZone.bande(Vector3.ZERO, _elephant.avant(), 2.0 * demi_largeur, longueur)
	_couloir.annoncer(Transform3D(Basis.IDENTITY, _elephant.global_position), sol[0], sol[1], _elephant.global_position)


## [param part] : où en est l'annonce, de 0 à 1.
func monter(part: float) -> void:
	if _couloir != null:
		_couloir.suivre(clampf(part, 0.0, 1.0))


func courir() -> void:
	_court = true
	monter(1.0)
	_allumer(["Mottes", "Sillage"])


## [param resultat] : comment sa course a fini, comme dans charge_finie.
func sonner(resultat: String) -> void:
	_allumer(["Souffle", "Poussiere", "Eclats"] if resultat == "mur" else ["Souffle"])


## Tout s'arrête : la charge est coupée, ou il se relève.
func arreter() -> void:
	_allumer([])
	if is_instance_valid(_couloir):
		_couloir.remove_from_group("annonce_sol")
		if _court:
			_couloir.frapper()  # la terre retombe, puis il s'efface tout seul
		else:
			_couloir.annuler()
	_couloir = null
	_court = false


func _allumer(noms: Array) -> void:
	for source: CPUParticles3D in _effets.find_children("*", "CPUParticles3D"):
		source.emitting = String(source.name) in noms
