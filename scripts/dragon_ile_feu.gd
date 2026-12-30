extends Node3D
## =============================================================================
## dragon_ile_feu.gd — Le feu du dragon vert posé : ce qu'on en voit et ce qu'on entend
## =============================================================================
## Créé par dragon_ile_attaques.gd, qui seul décide de ce qui blesse, où et quand. Les
## mêmes flammes et les mêmes boules que Cethiel (salve_meteores.gd).

const Effets := preload("res://scripts/effets_danger.gd")
const EffetsSorts := preload("res://scripts/effets_sorts.gd")
const BOULE := preload("res://scenes/effets/feu.tscn")
const GROUPE := "boules_dragon"
const CHUTE := 1.0      # s : elle se voit tomber, à la fin de son annonce
const MONTEE := 0.8
const D_OU := Vector3(9.0, 28.0, 0.0)  # d'où elle retombe, par rapport à son rond
const TAILLE_CRACHEE := 5.0
const TAILLE_TOMBE := 7.0

var _sons: Callable     # func(son, où)


func _init(sons: Callable) -> void:
	name = "Feu"
	top_level = true
	_sons = sons


## Les flammes, de la gueule au bout de l'éventail qui part de [param depuis], au sol.
func souffler(depuis: Vector3, gueule: Vector3, devant: Vector3, portee: float, demi_angle: float, duree: float) -> void:
	var repere := Node3D.new()
	add_child(repere)
	repere.global_position = depuis
	# Elles finissent au bout de la zone, pas au-delà (0,5 m : leur taille).
	Effets.flammes(repere, gueule, devant, portee, demi_angle, duree, portee - 0.5)
	get_tree().create_timer(duree + 1.0, false, true).timeout.connect(repere.queue_free)
	_sons.call("dragon_feu", gueule)


## Une boule part de sa gueule vers le ciel.
func cracher(gueule: Vector3, devant: Vector3) -> void:
	var boule := _boule(gueule, TAILLE_CRACHEE)
	var montee := boule.create_tween()
	montee.tween_property(boule, "global_position", gueule + Vector3.UP * 25.0 + devant * 6.0, MONTEE)
	montee.tween_callback(boule.queue_free)
	_sons.call("boule_de_feu", gueule)


## Elle retombe, et touche [param ou] dans [param en_s] secondes.
func tomber(ou: Vector3, en_s: float) -> Node3D:
	var boule := _boule(ou + D_OU, TAILLE_TOMBE)
	boule.create_tween().tween_property(boule, "global_position", ou, en_s)
	return boule


func exploser(ou: Vector3, rayon: float) -> void:
	EffetsSorts.explosion(self, ou + Vector3.UP * 0.5, rayon, BOULE.resource_path)
	_sons.call("boule_de_feu_impact", ou)


## Le coup ne partira pas : tout disparaît, en l'air comme au sol.
func eteindre() -> void:
	for reste in get_children():
		reste.queue_free()


func _boule(ou: Vector3, taille: float) -> Node3D:
	var boule: Node3D = BOULE.instantiate()
	boule.add_to_group(GROUPE)
	add_child(boule)
	boule.global_position = ou
	boule.scale = Vector3.ONE * taille
	return boule
