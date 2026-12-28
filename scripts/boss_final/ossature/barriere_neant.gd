extends Node3D
## barriere_neant.gd — La bulle noire et violette autour du Sorcier pendant son
## sort. Elle devient jaune une seconde (parer !), puis éclate. Toujours pareil.

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const JAUNE := Color(1.0, 0.85, 0.1)

var _matiere: StandardMaterial3D
var _maille: MeshInstance3D


func _init() -> void:
	name = "Barriere"
	visible = false


func _ready() -> void:
	var bulle := SphereMesh.new()
	bulle.radius = 1.0
	bulle.height = 2.0
	_matiere = Dalle._lueur(Dalle.VIOLET, 0.35)
	bulle.material = _matiere
	_maille = Dalle._maille(self, bulle, Vector3.ZERO)


## Se dresse autour d'un corps de [param hauteur] mètres.
func dresser(hauteur: float) -> void:
	visible = true
	_matiere.albedo_color = Color(Dalle.VIOLET, 0.35)
	_maille.position.y = hauteur / 2.0
	_maille.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_maille, "scale", Vector3.ONE * hauteur * 0.75, 0.5) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_jouer("portail_grave_ouverture")


## Le signal de la parade.
func jaunir(duree: float) -> void:
	_matiere.albedo_color = Color(JAUNE, 0.6)
	create_tween().tween_property(_maille, "scale", _maille.scale * 1.15, duree)
	_jouer("barriere_boucle")


func eclater(rayon: float) -> void:
	visible = false
	EffetsSorts.explosion(get_parent(), global_position + _maille.position, rayon)
	_jouer("foudre_echo")


## Retirée sans éclat.
func effacer() -> void:
	visible = false


func _jouer(son: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, global_position)
