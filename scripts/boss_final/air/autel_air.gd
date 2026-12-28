extends Area3D
## =============================================================================
## autel_air.gd — L'autel de l'air, au milieu du Nid que gardait le Griffon
## =============================================================================
## Éteint pendant le combat. Allumé, on le touche en venant contre lui ou en
## cliquant dessus (clics brefs de dialogue.gd, comme les arbres). Il donne la
## bulle : on la voit gonfler autour du joueur.

signal touche(joueur: Node3D)

const Courant := preload("res://scripts/boss_final/air/courant_air.gd")
const PIERRE := Color(0.7, 0.7, 0.76)
const LUEUR := Color(0.6, 0.95, 1.0)

var fiche: Dictionary   # « autel » d'air.json
var allume := false

var _boule: MeshInstance3D
var _matiere_boule: StandardMaterial3D
var _colonne: MeshInstance3D


func _ready() -> void:
	name = "Autel"
	collision_layer = 0
	collision_mask = 1  # le joueur est sur le calque du décor
	var contact := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = float(fiche["contact_m"])
	cylindre.height = 3.0
	contact.shape = cylindre
	contact.position.y = 1.5
	add_child(contact)
	_batir()
	body_entered.connect(_sur_contact)
	input_ray_pickable = false
	var joueur := get_tree().get_first_node_in_group("joueur")
	var dialogue := joueur.get_parent().get_node_or_null("Dialogue") if joueur != null else null
	if dialogue != null:
		dialogue.clic_dans_le_vide.connect(_sur_clic)
		dialogue.clic_gauche_bref.connect(func(_personnage: Node3D, point: Vector2) -> void: _sur_clic(point))


## Le miniboss est vaincu : l'esprit est libre.
func allumer() -> void:
	allume = true
	_matiere_boule.emission_energy_multiplier = 3.0
	_matiere_boule.albedo_color = LUEUR
	_colonne.visible = true
	for corps in get_overlapping_bodies():
		_sur_contact(corps)


## [param joueur] le touche. Faux s'il est éteint ou trop loin.
func toucher(joueur: Node3D) -> bool:
	if not allume or joueur.global_position.distance_to(global_position) > float(fiche["portee_m"]):
		return false
	allume = false
	_colonne.visible = false
	_gonfler_la_bulle(joueur)
	touche.emit(joueur)
	return true


func _sur_contact(corps: Node3D) -> void:
	if corps.is_in_group("joueur"):
		toucher(corps)


# Le rayon de la souris passe-t-il sur l'autel ?
func _sur_clic(point: Vector2) -> void:
	var camera := get_viewport().get_camera_3d()
	var milieu := global_position + Vector3.UP * 1.2
	if not allume or camera == null or camera.is_position_behind(milieu):
		return
	var depart := camera.project_ray_origin(point)
	var proche := Geometry3D.get_closest_point_to_segment(milieu, depart,
		depart + camera.project_ray_normal(point) * 100.0)
	if proche.distance_to(milieu) <= float(fiche["clic_m"]):
		toucher(get_tree().get_first_node_in_group("joueur"))


# --- Ce qu'on voit --------------------------------------------------------------

func _batir() -> void:
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = PIERRE
	for etage: Array in [[1.3, 0.3, 0.15], [0.55, 1.0, 0.8], [0.8, 0.2, 1.4]]:
		var forme := CylinderMesh.new()
		forme.bottom_radius = etage[0]
		forme.top_radius = etage[0] * 0.9
		forme.height = etage[1]
		forme.radial_segments = 10
		forme.material = pierre
		var bloc := MeshInstance3D.new()
		bloc.mesh = forme
		bloc.position.y = etage[2]
		add_child(bloc)
	_matiere_boule = StandardMaterial3D.new()
	_matiere_boule.albedo_color = Color(0.3, 0.36, 0.4)
	_matiere_boule.emission_enabled = true
	_matiere_boule.emission = LUEUR
	_matiere_boule.emission_energy_multiplier = 0.1
	var sphere := SphereMesh.new()
	sphere.radius = 0.4
	sphere.height = 0.8
	sphere.material = _matiere_boule
	_boule = MeshInstance3D.new()
	_boule.mesh = sphere
	_boule.position.y = 2.0
	add_child(_boule)
	var souffle := CylinderMesh.new()
	souffle.cap_top = false
	souffle.cap_bottom = false
	souffle.bottom_radius = 0.6
	souffle.top_radius = 1.6
	souffle.height = 14.0
	souffle.material = Courant.matiere_de_vent(0.9, 2.0)
	_colonne = MeshInstance3D.new()
	_colonne.mesh = souffle
	_colonne.position.y = 9.0
	_colonne.visible = false
	add_child(_colonne)


# Seulement pour l'œil : porter la bulle ensuite est au combat final.
func _gonfler_la_bulle(joueur: Node3D) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.3
	sphere.height = 2.6
	var peau := StandardMaterial3D.new()
	peau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	peau.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	peau.albedo_color = Color(LUEUR, 0.3)
	sphere.material = peau
	var bulle := MeshInstance3D.new()
	bulle.mesh = sphere
	bulle.position.y = 1.0
	bulle.scale = Vector3.ONE * 0.1
	joueur.add_child(bulle)
	var gonfle := bulle.create_tween()
	gonfle.tween_property(bulle, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	gonfle.tween_interval(1.2)
	gonfle.tween_property(peau, "albedo_color:a", 0.0, 0.6)
	gonfle.tween_callback(bulle.queue_free)
