extends Node3D
## =============================================================================
## elephant_sauvage_vue.gd — Ce qu'on voit de l'éléphant sauvage, en plus de son corps
## =============================================================================
## Système « elephant_sauvage » (carte d'essai). Enfant d'elephant.gd, qui l'appelle à
## chaque temps de sa charge ; scène : effets/elephant_sauvage.tscn (terre, poussière,
## éclats). Affichage seulement : le couloir rouge, les délais et les coups restent ceux
## d'elephant.gd.
##
## Sonné, aucune étoile : il plie les genoux et balance la tête (geste « sonne » de son
## modèle), il souffle, et contre un mur la pierre lui retombe du crâne.

const EFFETS := preload("res://scenes/effets/elephant_sauvage.tscn")
const OS_TETE := "Tete"
const FRONT := Vector3(0.0, 0.5, 1.0)  # m, de l'os de la tête à son front, Z devant

@onready var _elephant: Node3D = get_parent()

var _effets: Node3D
var _squelette: Skeleton3D
var _os := -1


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


## Il gratte la terre avant de partir.
func gratter() -> void:
	_allumer(["Mottes"])


func courir() -> void:
	_allumer(["Mottes", "Sillage"])


## [param resultat] : comment sa course a fini, comme dans charge_finie.
func sonner(resultat: String) -> void:
	_allumer(["Souffle", "Poussiere", "Eclats"] if resultat == "mur" else ["Souffle"])


## Tout s'arrête : la charge est coupée, ou il se relève.
func arreter() -> void:
	_allumer([])


func _allumer(noms: Array) -> void:
	for source: CPUParticles3D in _effets.find_children("*", "CPUParticles3D"):
		source.emitting = String(source.name) in noms
