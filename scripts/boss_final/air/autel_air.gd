extends Area3D
## =============================================================================
## autel_air.gd — L'autel de l'air, au milieu du Nid que gardait le Griffon
## =============================================================================
## Éteint pendant le combat. Allumé, on le touche en venant contre lui ou en
## cliquant dessus (clics brefs de dialogue.gd, comme les arbres). Il donne la
## bulle : on la voit gonfler autour du joueur.
## La pierre et la flamme sont celles de l'autel commun (ossature/autel.gd).

signal touche(joueur: Node3D)

const Autel := preload("res://scripts/boss_final/ossature/autel.gd")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const FLAMME := preload("res://scripts/boss_final/monde/feu_follet.gdshader")
const BULLE := preload("res://scripts/boss_final/monde/bulle.gdshader")
const LUEUR := Color(0.6, 0.95, 1.0)

var fiche: Dictionary   # « autel » d'air.json
var allume := false

var _pierre: ShaderMaterial
var _flamme: MeshInstance3D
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
	_pierre.set_shader_parameter("gravure", Vector3(LUEUR.r, LUEUR.g, LUEUR.b) * 2.0)
	_flamme.visible = true
	_colonne.visible = true
	for corps in get_overlapping_bodies():
		_sur_contact(corps)


## [param joueur] le touche. Faux s'il est éteint ou trop loin.
func toucher(joueur: Node3D) -> bool:
	if not allume or joueur.global_position.distance_to(global_position) > float(fiche["portee_m"]):
		return false
	allume = false
	_colonne.visible = false
	_flamme.visible = false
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
	_pierre = Autel.vieille_pierre()
	_pierre.set_shader_parameter("teinte", Vector3(1.0, 1.0, 1.04))
	var bloc := MeshInstance3D.new()
	bloc.mesh = Autel.forme("AutelAir")
	bloc.material_override = _pierre
	add_child(bloc)
	var voile := QuadMesh.new()
	voile.size = Vector2(1.4, 2.0)
	var matiere := ShaderMaterial.new()
	matiere.shader = FLAMME
	matiere.set_shader_parameter("bruit", Bruit.creer())
	matiere.set_shader_parameter("couleur", LUEUR)
	voile.material = matiere
	_flamme = MeshInstance3D.new()
	_flamme.mesh = voile
	_flamme.position.y = 2.4
	_flamme.visible = false
	_flamme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flamme)
	_colonne = Autel.dresser_une_colonne(self, 0.5, 1.7, 14.0, 1.5, Color(LUEUR.lerp(Color.WHITE, 0.5), 0.7))
	_colonne.visible = false


# Seulement pour l'œil : porter la bulle ensuite est au combat final.
func _gonfler_la_bulle(joueur: Node3D) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.3
	sphere.height = 2.6
	var peau := ShaderMaterial.new()
	peau.shader = BULLE
	peau.set_shader_parameter("bruit", Bruit.creer())
	peau.set_shader_parameter("couleur", LUEUR)
	peau.set_shader_parameter("presence", 1.0)  # Godot n'anime qu'un réglage déjà posé
	sphere.material = peau
	var bulle := MeshInstance3D.new()
	bulle.mesh = sphere
	bulle.position.y = 1.0
	bulle.scale = Vector3.ONE * 0.1
	joueur.add_child(bulle)
	var gonfle := bulle.create_tween()
	gonfle.tween_property(bulle, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	gonfle.tween_interval(1.2)
	gonfle.tween_property(peau, "shader_parameter/presence", 0.0, 0.6)
	gonfle.tween_callback(bulle.queue_free)
