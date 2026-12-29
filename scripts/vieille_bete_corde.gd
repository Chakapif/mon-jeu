extends Node3D
## La corde qui pend au flanc de la vieille bête : clic droit au pied, le héros grimpe jusque sur
## son dos. La touche de saut, ou un coup reçu, le fait lâcher. Créée par vieille_bete.gd.

const Calques := preload("res://scripts/calques.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
## À l'échelle 1 : où elle est nouée, où elle dépose.
const NOEUD := Vector3(1.6, 4.1, -0.5)
const ARRIVEE := Vector3(0.55, 4.95, -0.5)
const BRINS := 3
const EPAISSEUR := 0.05

var bete: Node3D
var grimpeur: CharacterBody3D

var _longueur := 0.0
var _fait := 0.0  # mètres grimpés depuis le bas
var _pv := 0
var _invite: Label3D
var _temps := 0.0


func _ready() -> void:
	name = "Corde"
	top_level = true
	add_to_group(ToucheFouiller.GROUPE)
	_longueur = NOEUD.y * bete.echelle - float(bete.reglages["corde_du_sol_m"])
	var dessin := MeshInstance3D.new()
	dessin.mesh = _tresser(_longueur)
	add_child(dessin)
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
				and heros.is_physics_processing() and heros.get_node("CombatJoueur").est_vivant():
			return heros
	return null


func _physics_process(delta: float) -> void:
	# Elle suit le flanc et se balance avec la marche.
	_temps += delta
	var balance := Basis(bete.avant(), 0.035 * sin(_temps * 2.1)) * Basis(Vector3.UP.cross(bete.avant()), 0.06 + 0.03 * sin(_temps * 1.4))
	global_transform = Transform3D(balance * Basis(Vector3.UP, bete.cap), bete.point_du_corps(NOEUD))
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
	if _fait >= _longueur:
		var arrive := grimpeur
		_lacher()
		bete.deposer(arrive, ARRIVEE)
		return
	# Du côté du vide, le ventre contre la corde.
	var dehors: Vector3 = bete.global_basis.x.normalized()
	grimpeur.global_position = global_transform * Vector3(0.0, _fait - _longueur, 0.0) + dehors * 0.35 + Vector3.DOWN * 0.4
	grimpeur.cap = atan2(-dehors.x, -dehors.z)
	grimpeur.knight.rotation.y = lerp_angle(grimpeur.knight.rotation.y, grimpeur.cap, 0.3)


func _lacher() -> void:
	grimpeur.set_physics_process(true)
	grimpeur.velocity = Vector3.ZERO
	grimpeur = null


# Trois brins qui tournent l'un autour de l'autre, du nœud (0) vers le bas.
func _tresser(longueur: float) -> ArrayMesh:
	const COTES := 5
	const PAS := 0.06
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var crans := int(longueur / PAS)
	for brin in BRINS:
		var depart := brin * (crans + 1) * COTES
		for i in crans + 1:
			var tour := i * PAS * 14.0 + brin * TAU / BRINS
			var milieu := Vector3(cos(tour), 0.0, sin(tour)) * EPAISSEUR * 0.75 + Vector3.DOWN * i * PAS
			for j in COTES:
				var a := j * TAU / COTES
				outil.set_uv(Vector2(j / float(COTES), i * 0.2))
				outil.add_vertex(milieu + Vector3(cos(a), 0.0, sin(a)) * EPAISSEUR)
		for i in crans:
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
