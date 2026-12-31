extends Node3D
## =============================================================================
## captif.gd — Un habitant du Nord qui sort de la cale et se sauve
## =============================================================================
## Il monte par l'écoutille, court au bastingage, saute à la mer et regagne la côte. Son
## chemin est dans les données : d'abord dans le repère du navire, puis sur la terre.
## Ni ennemi, ni à qui parler : le corps et les gestes sont ceux des habitants.

signal sauve

const HABITANT := preload("res://scenes/pnj_amical.tscn")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const SAUT_M := 0.5      # au-dessus de la ligne droite, à mi-chemin ; plus la moitié du dénivelé
const ELOIGNE_M := 30.0  # du héros, pour s'effacer sans qu'on le voie

var a_bord := true

var _fiche: Dictionary
var _pont: Node3D
var _corps: Node3D
var _chemin: Array[Vector3] = []
var _saut := -1.0          # 0 à 1 pendant le saut
var _de := Vector3.ZERO


## Enfant du navire tant qu'il est à bord.
func _init(fiche: Dictionary, pont: Node3D) -> void:
	name = "Captif"
	_fiche = fiche
	_pont = pont


func _ready() -> void:
	_corps = HABITANT.instantiate()
	_corps.id_pnj = _fiche["pnj"]
	add_child(_corps)
	_corps.remove_from_group("pnj_amicaux")
	(_corps as CollisionObject3D).collision_layer = 0
	_corps.get_node("ZoneClic").queue_free()
	_corps.set_physics_process(false)
	_corps._apprendre_a_courir(_corps.modele_racine.get_child(0))
	for point: Array in _fiche["chemin"]:
		_chemin.append(Vector3(point[0], point[1], point[2]))
	position = _chemin.pop_front()
	_corps.courir(true, _fiche["vitesse"])


func _physics_process(delta: float) -> void:
	if _saut >= 0.0:
		_sauter(delta)
	elif _chemin.is_empty():
		_arriver()
	elif not a_bord:
		_avancer(delta, _au_sol(_chemin[0]))
	elif _chemin.size() == 1:  # le dernier point du navire est dans l'eau
		_de = position
		_saut = 0.0
	else:
		_avancer(delta, _chemin[0])


func _avancer(delta: float, but: Vector3) -> void:
	_regarder(but - position)
	var pas := float(_fiche["vitesse"]) * delta
	if position.distance_to(but) <= pas:
		position = but
		_chemin.pop_front()
		return
	position = position.move_toward(but, pas)
	if not a_bord:
		position = _au_sol(position)


func _sauter(delta: float) -> void:
	var but := _chemin[0]
	_saut = minf(_saut + delta / float(_fiche["saut_s"]), 1.0)
	_regarder(but - _de)
	position = _de.lerp(but, _saut)
	position.y += 4.0 * _saut * (1.0 - _saut) * (SAUT_M + absf(but.y - _de.y) / 2.0)
	if _saut < 1.0:
		return
	# À l'eau : le navire continue sans lui.
	_saut = -1.0
	a_bord = false
	_chemin.clear()
	for point: Array in _fiche["terre"]:
		_chemin.append(Vector3(point[0], 0.0, point[1]))
	reparent(_pont.get_parent())
	position = _au_sol(position)
	sauve.emit()


# Loin des yeux, il s'efface ; il attend sur place tant que le héros est là.
func _arriver() -> void:
	_corps.courir(false)
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null or heros.global_position.distance_to(global_position) > ELOIGNE_M:
		queue_free()


# Le navire et son parent ne tournent pas : à terre, son repère est celui du monde.
func _au_sol(point: Vector3) -> Vector3:
	var y: Variant = PlaceDeCombat.terrain(self, Vector3(point.x, 60.0, point.z))
	return Vector3(point.x, y if y != null else point.y, point.z)


func _regarder(sens: Vector3) -> void:
	if Vector2(sens.x, sens.z).length() > 0.05:
		_corps.modele_racine.global_rotation.y = lerp_angle(_corps.modele_racine.global_rotation.y,
			atan2(sens.x, sens.z) + _corps.decalage_orientation, 0.25)
