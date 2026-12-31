extends Node3D
## =============================================================================
## hache_lancee.gd — La hache de Benkei traverse le pont, puis se plante
## =============================================================================
## Elle suit la bande annoncée et fauche les sabres du pont sur son passage. « passe » donne ses
## deux places à chaque pas ; benkei.gd décide qui elle blesse. Plantée, il doit aller la chercher.

signal passe(de: Vector2, vers: Vector2)
signal plantee(ou: Vector2)

var ou: Vector2

var _monde: Node3D
var _sens: Vector2
var _reste: float
var _vitesse: float
var _bout: float
var _vue: Node3D


func _init(monde: Node3D, vue: Node3D, de: Vector2, sens: Vector2, loin: float, vitesse: float, bout: float) -> void:
	name = "HacheLancee"
	_monde = monde
	_vue = vue
	ou = de
	_sens = sens
	_reste = loin
	_vitesse = vitesse
	_bout = bout
	add_child(vue)
	_poser(1.2)


func _physics_process(delta: float) -> void:
	var pas := minf(_vitesse * delta, _reste)
	var avant := ou
	ou += _sens * pas
	_reste -= pas
	passe.emit(avant, ou)
	_vue.rotation.x += 22.0 * delta
	_poser(1.2)
	if _reste <= 0.0 or absf(ou.x) > _bout or absf(ou.y) > 2.0:
		ou = Vector2(clampf(ou.x, -_bout, _bout), clampf(ou.y, -1.6, 1.6))
		set_physics_process(false)
		_vue.rotation = Vector3(2.6, 0.0, 0.0)
		_poser(0.55)
		_monde.lames.son("coup_annonce_impact", global_position)
		plantee.emit(ou)


func _poser(haut: float) -> void:
	position = Vector3(ou.x, _monde.hauteur(ou.x, clampf(ou.y, -2.4, 2.4)) + haut, ou.y)
	rotation.y = atan2(_sens.x, _sens.y)
