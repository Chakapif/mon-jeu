extends StaticBody3D
## =============================================================================
## autel.gd — L'autel de la foudre : un clic (ou F) tout près, et l'étincelle passe
## =============================================================================
## L'énergie de l'Élémentaire n'est pas perdue : elle brûle sur l'autel, puis dans
## le joueur, qui crépite à chaque pas jusqu'à ce qu'on appelle retirer().

signal touche(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Calques := preload("res://scripts/calques.gd")
const ETINCELLE := "EtincelleDeFoudre"

var joueurs: Array = []
var _pris := false
var _etincelle: Node3D


func _ready() -> void:
	collision_layer = Calques.DECOR
	collision_mask = 0
	var forme := CylinderShape3D.new()
	forme.radius = 0.9
	forme.height = 1.2
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = 0.6
	add_child(collision)
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.3, 0.33, 0.45)
	pierre.metallic = 0.4
	for etage: Array in [[1.5, 0.3, 0.15], [0.7, 0.9, 0.75], [1.0, 0.2, 1.2]]:
		var bloc := CylinderMesh.new()
		bloc.top_radius = etage[0]
		bloc.bottom_radius = etage[0]
		bloc.height = etage[1]
		bloc.radial_segments = 8
		var maille := Formes.maille(bloc, pierre)
		maille.position.y = etage[2]
		add_child(maille)
	_etincelle = Node3D.new()
	_etincelle.position.y = 1.8
	add_child(_etincelle)
	var grain := SphereMesh.new()
	grain.radius = 0.2
	grain.height = 0.4
	_etincelle.add_child(Formes.maille(grain, Formes.lumineuse(Formes.couleur("case"))))
	var lampe := OmniLight3D.new()
	lampe.light_color = Formes.couleur("case")
	lampe.omni_range = 9.0
	_etincelle.add_child(lampe)


func a_portee(joueur: Node3D) -> bool:
	return is_instance_valid(joueur) and joueur.get_node("CombatJoueur").est_vivant() \
		and joueur.global_position.distance_to(global_position) <= float(Formes.reglages()["mort"]["autel_portee_m"])


func toucher(joueur: Node3D) -> void:
	if _pris or not a_portee(joueur):
		return
	_pris = true
	Formes.eclair(self, _etincelle.global_position, joueur.global_position + Vector3.UP)
	Formes.son(self, "change", joueur.global_position)
	_etincelle.hide()
	donner(joueur)
	touche.emit(joueur)


## Le joueur porte l'étincelle : quelques éclats sous ses pas.
static func donner(joueur: Node3D) -> void:
	if joueur.has_node(ETINCELLE):
		return
	var grain := BoxMesh.new()
	grain.size = Vector3.ONE * 0.07
	grain.material = Formes.lumineuse(Formes.couleur("case"))
	var eclats := CPUParticles3D.new()
	eclats.name = ETINCELLE
	eclats.mesh = grain
	eclats.amount = 10
	eclats.lifetime = 0.5
	eclats.local_coords = false
	eclats.spread = 70.0
	eclats.direction = Vector3.UP
	eclats.initial_velocity_min = 1.0
	eclats.initial_velocity_max = 2.5
	eclats.position.y = 0.1
	joueur.add_child(eclats)


static func retirer(joueur: Node3D) -> void:
	if joueur.has_node(ETINCELLE):
		joueur.get_node(ETINCELLE).queue_free()


func _unhandled_input(evenement: InputEvent) -> void:
	if _pris:
		return
	var clic := evenement as InputEventMouseButton
	if evenement.is_action_pressed("fouiller") or clic != null and clic.pressed and _sous_la_souris(clic.position):
		for joueur: Node3D in joueurs:
			if a_portee(joueur):
				toucher(joueur)
				return


func _sous_la_souris(point: Vector2) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	var depuis := camera.project_ray_origin(point)
	var trouve := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		depuis, depuis + camera.project_ray_normal(point) * 60.0, collision_layer))
	return not trouve.is_empty() and trouve["collider"] == self
