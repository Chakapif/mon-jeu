extends Node3D
## La corde de la vieille bête : couchée sur son dos, puis pendue à son flanc. Clic droit au
## pied, le héros la suit jusqu'en haut. La touche de saut, ou un coup reçu, le fait lâcher.
## Créée par vieille_bete.gd.

const Calques := preload("res://scripts/calques.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
## À l'échelle 1, sur la peau : du bas du flanc, d'où elle pend, jusque de l'autre côté de la crête.
const SUR_LA_PEAU := [Vector3(1.17, 3.14, -0.5), Vector3(1.15, 3.34, -0.5), Vector3(1.08, 3.54, -0.5), Vector3(1.0, 3.74, -0.5),
	Vector3(0.93, 3.94, -0.5), Vector3(0.75, 4.16, -0.5), Vector3(0.42, 4.36, -0.5), Vector3(0.0, 4.61, -0.5), Vector3(-0.45, 4.36, -0.5)]
const ARRIVEE := Vector3(0.45, 4.59, -0.5)
const BRINS := 3
const EPAISSEUR := 0.05
const VISIBLE_M := 90.0  # au-delà, plus fine qu'un point de l'écran

var bete: Node3D
var grimpeur: CharacterBody3D

var _longueur := 0.0  # de ce qui pend
var _peau := PackedVector3Array()  # le reste, dans le repère du dos
var _fait := 0.0  # mètres grimpés depuis le bas
var _pv := 0
var _invite: Label3D
var _temps := 0.0


func _ready() -> void:
	name = "Corde"
	top_level = true
	add_to_group(ToucheFouiller.GROUPE)
	for point: Vector3 in SUR_LA_PEAU:
		_peau.append(point * bete.echelle)
	_longueur = _peau[0].y - float(bete.reglages["corde_du_sol_m"])
	var pendue := MeshInstance3D.new()
	pendue.mesh = _tresser([Vector3.ZERO, Vector3.DOWN * _longueur])
	pendue.visibility_range_end = VISIBLE_M
	add_child(pendue)
	var couchee := MeshInstance3D.new()
	couchee.mesh = _tresser(_peau)
	couchee.visibility_range_end = VISIBLE_M
	couchee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bete.dos.add_child(couchee)
	# Large : on la clique en courant.
	var zone := Area3D.new()
	zone.collision_layer = Calques.CLIC_PNJ
	zone.collision_mask = 0
	var forme := CollisionShape3D.new()
	var boite := CylinderShape3D.new()
	boite.radius = 0.9
	boite.height = _longueur
	forme.shape = boite
	forme.position.y = -_longueur * 0.5
	zone.add_child(forme)
	add_child(zone)
	_invite = Label3D.new()
	_invite.text = ToucheFouiller.invite("grimper")
	_invite.pixel_size = 0.001
	_invite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_invite.no_depth_test = true
	_invite.fixed_size = true
	_invite.font_size = 32
	_invite.outline_size = 8
	_invite.position.y = -_longueur + 1.6
	_invite.visible = false
	add_child(_invite)


func a_portee() -> bool:
	return _heros_au_pied() != null


func clic_droit() -> bool:
	grimpeur = _heros_au_pied()
	if grimpeur == null:
		return false
	grimpeur.get_node("CombatJoueur").interrompre()
	grimpeur.set_physics_process(false)
	grimpeur.velocity = Vector3.ZERO
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	_fait = clampf(grimpeur.global_position.y - bas().y, 0.0, 2.0)
	bete._noter("le héros grimpe à la corde")
	return true


func bas() -> Vector3:
	return global_transform * Vector3(0.0, -_longueur, 0.0)


func _heros_au_pied() -> CharacterBody3D:
	if grimpeur != null:
		return null
	for heros: CharacterBody3D in get_tree().get_nodes_in_group("joueur"):
		var ecart := heros.global_position - bas()
		if Vector2(ecart.x, ecart.z).length() < float(bete.reglages["corde_portee_m"]) and absf(ecart.y) < 3.0 \
				and heros.is_physics_processing() and heros.get_node("CombatJoueur").est_vivant() \
				and not Etourdissement.est_etourdi(heros):
			return heros
	return null


func _physics_process(delta: float) -> void:
	# Elle suit le flanc et se balance avec la marche.
	_temps += delta
	var balance := Basis(bete.avant(), 0.035 * sin(_temps * 2.1)) * Basis(Vector3.UP.cross(bete.avant()), 0.06 + 0.03 * sin(_temps * 1.4))
	global_transform = Transform3D(balance * Basis(Vector3.UP, bete.cap), bete.dos.global_transform * _peau[0])
	_invite.visible = a_portee()
	if grimpeur != null:
		_grimper(delta)


func _grimper(delta: float) -> void:
	var pv: int = get_node("/root/Joueur").personnage.obtenir_pv()
	if pv < _pv or Input.is_action_just_pressed("sauter") or not grimpeur.get_node("CombatJoueur").est_vivant():
		_lacher()
		return
	_pv = pv
	_fait += float(bete.reglages["corde_vitesse"]) * delta
	var sur_la_peau := _le_long_de_la_peau(_fait - _longueur)
	if sur_la_peau.x <= ARRIVEE.x * bete.echelle:
		var arrive := grimpeur
		_lacher()
		bete.deposer(arrive, ARRIVEE)
		return
	# Du côté du vide, le ventre contre la corde.
	var dehors: Vector3 = bete.global_basis.x.normalized()
	var ici: Vector3 = global_transform * Vector3(0.0, _fait - _longueur, 0.0) if _fait < _longueur else bete.dos.global_transform * sur_la_peau
	grimpeur.global_position = ici + dehors * 0.35 + Vector3.DOWN * 0.4
	grimpeur.cap = atan2(-dehors.x, -dehors.z)
	grimpeur.knight.rotation.y = lerp_angle(grimpeur.knight.rotation.y, grimpeur.cap, 0.3)


func _lacher() -> void:
	grimpeur.set_physics_process(true)
	grimpeur.velocity = Vector3.ZERO
	grimpeur = null


# Le point à cette distance du bas du flanc, dans le repère du dos.
func _le_long_de_la_peau(fait: float) -> Vector3:
	var reste := maxf(fait, 0.0)
	for i in _peau.size() - 1:
		var pas := _peau[i].distance_to(_peau[i + 1])
		if reste <= pas:
			return _peau[i].lerp(_peau[i + 1], reste / pas)
		reste -= pas
	return _peau[-1]


# Trois brins qui tournent l'un autour de l'autre, le long de ces points.
func _tresser(chemin: Array) -> ArrayMesh:
	const COTES := 4
	const PAS := 0.12
	var axe := PackedVector3Array()
	for i in chemin.size() - 1:
		var crans := ceili(chemin[i].distance_to(chemin[i + 1]) / PAS)
		for k in crans:
			axe.append(chemin[i].lerp(chemin[i + 1], k / float(crans)))
	axe.append(chemin[-1])
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for brin in BRINS:
		var depart := brin * axe.size() * COTES
		for i in axe.size():
			var sens := (axe[mini(i + 1, axe.size() - 1)] - axe[maxi(i - 1, 0)]).normalized()
			var u := Vector3.BACK  # le chemin reste dans un plan de travers : jamais le long de Z
			var v := sens.cross(u)
			var tour := i * PAS * 8.0 + brin * TAU / BRINS
			var milieu := axe[i] + (u * cos(tour) + v * sin(tour)) * EPAISSEUR * 0.75
			for j in COTES:
				var a := j * TAU / COTES
				outil.set_uv(Vector2(j / float(COTES), i * 0.4))
				outil.add_vertex(milieu + (u * cos(a) + v * sin(a)) * EPAISSEUR)
		for i in axe.size() - 1:
			for j in COTES:
				var k := (j + 1) % COTES
				var ici := depart + i * COTES
				for sommet: int in [ici + j, ici + k, ici + COTES + j, ici + k, ici + COTES + k, ici + COTES + j]:
					outil.add_index(sommet)
	outil.generate_normals()
	var chanvre := StandardMaterial3D.new()
	chanvre.albedo_color = Color(0.42, 0.33, 0.21)
	chanvre.roughness = 1.0
	chanvre.cull_mode = BaseMaterial3D.CULL_DISABLED
	outil.set_material(chanvre)
	return outil.commit()
