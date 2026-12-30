extends Node3D
## =============================================================================
## annonce.gd — Le sol qui prévient d'un danger, et rien d'autre
## =============================================================================
## Un cercle de [param rayon] mètres. Celui qui l'appelle décide de la place, de la zone
## touchée et du délai, puis dit où il en est avec avancer() ; à la fin, tomber() ou annuler().
## Refaire ce dessin ne change donc aucune règle. Qui s'en sert : eclairs_du_ciel.gd (éclair,
## décharge des portes et du grand circuit) et passages/mur.gd (plongeon).
##
## Rien n'est peint à plat : c'est l'annonce commune (effets_zone/annonce.gd), avec la matière
## « foudre » d'effets_zone.json. La pierre noircit et se fend, des arcs courent dans les fentes,
## l'orage soulève des blocs ; un liseré de braise suit le bord exact de ce qui blesse.

const SOL := preload("res://scenes/effets_zone/annonce.tscn")
const EffetZone := preload("res://scripts/effets_zone/effet_zone.gd")
const TRACE_S := 1.2  # le sol reste fendu après le coup, puis se referme
## Toutes les annonces posées y sont : le courant du décor se tait autour (plateforme.gd).
const GROUPE := "annonces_de_la_foudre"

var _rayon := 3.0
var _sol: Node3D
var _placee := false


func _init(rayon := 3.0) -> void:
	_rayon = rayon
	top_level = true
	add_to_group(GROUPE)


## Sa zone : place et rayon.
func zone() -> Vector4:
	return Vector4(global_position.x, global_position.y, global_position.z, _rayon)


func _ready() -> void:
	_sol = SOL.instantiate()
	_sol.boss = "foudre"
	_sol.geste = "esquiver"
	_sol.trace_s = TRACE_S
	add_child(_sol)
	_sol.top_level = false  # le plongeon suit sa proie : le sol fendu aussi
	var rond := EffetZone.rond(_rayon)
	_sol.annoncer(global_transform, rond[0], rond[1], global_position)
	_sol.tree_exited.connect(queue_free)


## De 0 (il s'annonce) à 1 (il tombe). Le sol se fend de plus en plus ; rien ne clignote.
func avancer(part: float) -> void:
	if not _placee:  # posée après sa création : elle ne doit pas glisser jusqu'à sa place
		_placee = true
		reset_physics_interpolation()
	_sol.suivre(part)


## Le coup est là : la trace reste un moment sur place, puis tout disparaît seul.
func tomber() -> void:
	remove_from_group(GROUPE)
	_sol.frapper()


## Le coup n'aura pas lieu.
func annuler() -> void:
	queue_free()
