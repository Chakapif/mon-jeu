extends Node
## =============================================================================
## rocher_suspendu.gd — Le Rocher de feu qui grossit au-dessus de sa cible
## =============================================================================
## Posé par pouvoirs.gd avec le système « quatre_coups ». Pendant la préparation du Rocher de
## feu, il le montre en l'air, là où il tombera, de plus en plus gros. Le regard bouge, il
## suit. Préparation coupée : il s'éteint. Affichage et bruit seulement.

const LaVue := preload("res://scripts/rocher_de_feu_vue.gd")
const Explosion := preload("res://scripts/explosion.gd")
const ROCHER := "rocher"
const SON := "rocher_de_feu_prepare"
const PETIT := 0.15   # sa taille au début, en part de la vraie
const SUIT := 10.0    # par seconde
const REGARDE_S := 0.05  # comme le rond au sol (viseur.gd)
const S_ETEINT_S := 0.25
const SOUS_LE_PLAFOND_M := 2.0

var _combat: Node
var _viseur: Node
var _rocher: Node3D
var _taille := 1.0
var _ou := Vector3.ZERO
var _depuis := 0.0
var _bruit: Node


func _ready() -> void:
	name = "Suspendu"
	_combat = get_parent().get_parent()
	_viseur = get_parent().viseur


func _exit_tree() -> void:
	if is_instance_valid(_rocher):
		_rocher.queue_free()


func _process(delta: float) -> void:
	var fiche: Dictionary = _combat.incantation()
	if fiche.get("effet", "") != ROCHER:
		if is_instance_valid(_rocher):
			_s_eteindre()
		return
	_depuis += delta
	if _depuis >= REGARDE_S or not is_instance_valid(_rocher):
		_depuis = 0.0
		_ou = _au_dessus(_viseur.viser(fiche)["point"])
	if not is_instance_valid(_rocher):
		_naitre(fiche, _ou)
	_rocher.global_position = _rocher.global_position.lerp(_ou, clampf(SUIT * delta, 0.0, 1.0))
	_rocher.scale = Vector3.ONE * _taille * lerpf(PETIT, 1.0, float(fiche["part"]))
	_rocher.get_node("Rocher").rotate(Vector3(0.6, 0.0, 0.8), 1.5 * delta)


## Le Rocher part : d'où il tombe, Vector3.INF s'il ne pendait pas.
func lacher() -> Vector3:
	if not is_instance_valid(_rocher):
		return Vector3.INF
	var ici := _rocher.global_position
	_rocher.queue_free()
	_rocher = null
	return ici


func _naitre(fiche: Dictionary, ou: Vector3) -> void:
	var vue: Node3D = LaVue.new()
	_rocher = vue.le_creer(float(fiche["rayon_explosion"]))
	vue.free()
	_rocher.name = "RocherSuspendu"
	_taille = _rocher.scale.x
	_rocher.position = ou
	_monde().add_child(_rocher, true)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		_bruit = sons.jouer(SON)


# Étourdi, mort, ou un autre sort à la place : il s'éteint, et son grondement aussi.
func _s_eteindre() -> void:
	_rocher.name = "RocherPerdu"
	var fin := _rocher.create_tween()
	fin.tween_property(_rocher, "scale", Vector3.ONE * 0.01, S_ETEINT_S)
	fin.tween_callback(_rocher.queue_free)
	_rocher = null
	if is_instance_valid(_bruit) and _bruit.playing:
		_bruit.stop()
	_bruit = null


# Sous un toit, il pend plus bas.
func _au_dessus(point: Vector3) -> Vector3:
	var plafond := Explosion.obstacle(_monde(), point + Vector3.UP * SOUS_LE_PLAFOND_M, point + Vector3.UP * (LaVue.HAUT_M + SOUS_LE_PLAFOND_M))
	return point + Vector3.UP * (LaVue.HAUT_M if plafond.is_empty() else plafond.position.y - point.y - SOUS_LE_PLAFOND_M)


func _monde() -> Node3D:
	return _combat.get_parent().get_parent()
