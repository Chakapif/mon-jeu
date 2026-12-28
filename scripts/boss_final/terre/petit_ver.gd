extends "res://scripts/boss_final/terre/cible_ver.gd"
## =============================================================================
## petit_ver.gd — Un petit du Ver, sorti entre deux anneaux de son dos
## =============================================================================
## Il barre la route ; qui le laisse vivant l'a derrière lui. Il ne marche pas : sa
## place est comptée le long du dos (« distance ») et en travers (« ecart »), donc il
## en suit tous les mouvements et n'en tombe jamais. petits_vers.gd le conduit.

const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const RAYON := 0.55
const SORTIE_S := 0.4

var distance := 0.0
var ecart := 0.0
var poursuit := false
var recharge := 0.0
## Secondes depuis qu'un héros est à portée de ses crocs.
var elan := 0.0

var _corps: Node3D
var _anneaux: Array = []
var _temps := randf() * TAU
var _age := 0.0


func _init(vie := 1) -> void:
	super("Petit ver", vie, RAYON)
	hauteur_visee = 1.1
	_corps = Formes.petit_ver(RAYON)
	_anneaux = _corps.get_children()
	add_child(_corps)
	touchable = true


## Sur le dos, à cet endroit : [param repere] (celui de la phase) a son +Z vers la tête
## du grand Ver.
## [param vers] : le sens où il regarde, 1 vers la tête, -1 vers la queue.
func placer(repere: Transform3D, vers: float, delta: float) -> void:
	_temps += delta * (9.0 if poursuit else 4.0)
	_age += delta
	transform = repere
	_corps.rotation.y = lerp_angle(_corps.rotation.y, 0.0 if vers > 0.0 else PI, minf(delta * 8.0, 1.0))
	_corps.position.y = -1.6 * (1.0 - minf(_age / SORTIE_S, 1.0))
	# Il ondule ; quand il guette, il se dresse.
	for i in _anneaux.size():
		_anneaux[i].position.x = sin(_temps - i * 0.9) * 0.22 * (0.3 + 0.2 * i)
		_anneaux[i].position.y = RAYON * 0.7 + (0.0 if poursuit else maxf(0.9 - i * 0.45, 0.0))


func mourir() -> void:
	if not est_vivant():
		return
	super()
	var fin := create_tween()
	fin.tween_property(_corps, "scale", Vector3(1.3, 0.05, 1.3), 0.3).set_ease(Tween.EASE_OUT)
	fin.tween_callback(queue_free)
