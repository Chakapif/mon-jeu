extends Area3D
## =============================================================================
## autel_eau.gd — L'autel de l'eau, là où était la gueule du Kraken
## =============================================================================
## Une vasque de pierre et une colonne d'eau claire. On le touche en cliquant
## dessus, ou en venant contre lui. Porter le manteau d'eau ensuite est au combat
## final.

signal touche(joueur: Node3D)

const Calques := preload("res://scripts/calques.gd")

var fiche: Dictionary

var _donne := false


func _ready() -> void:
	name = "Autel"
	collision_layer = Calques.CLIC_PNJ  # la souris le trouve, rien ne s'y cogne
	collision_mask = Calques.DECOR      # le joueur est sur ce calque
	var forme := CollisionShape3D.new()
	var boule := SphereShape3D.new()
	boule.radius = float(fiche["contact_m"])
	forme.shape = boule
	forme.position.y = 1.0
	add_child(forme)
	_batir()
	body_entered.connect(_donner)
	input_event.connect(_sur_clic)


func _sur_clic(_camera: Node, evenement: InputEvent, _point: Vector3, _normale: Vector3, _forme: int) -> void:
	if not (evenement is InputEventMouseButton and evenement.pressed):
		return
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		if joueur.global_position.distance_to(global_position) <= float(fiche["portee_m"]):
			_donner(joueur)


func _donner(corps: Node3D) -> void:
	if _donne or not corps.is_in_group("joueur"):
		return
	_donne = true
	touche.emit(corps)


func _batir() -> void:
	var pierre := StandardMaterial3D.new()
	pierre.albedo_color = Color(0.55, 0.62, 0.66)
	var eau := StandardMaterial3D.new()
	eau.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eau.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	eau.albedo_color = Color(0.5, 0.95, 1.0, 0.45)
	# rayon du bas, rayon du haut, hauteur, place, matière
	for etage: Array in [[1.4, 1.2, 0.3, 0.15, pierre], [0.5, 0.5, 1.0, 0.8, pierre],
			[0.6, 1.3, 0.5, 1.55, pierre], [1.1, 1.1, 0.1, 1.8, eau], [0.35, 1.0, 16.0, 9.8, eau]]:
		var forme := CylinderMesh.new()
		forme.bottom_radius = etage[0]
		forme.top_radius = etage[1]
		forme.height = etage[2]
		forme.radial_segments = 12
		forme.material = etage[4]
		var bloc := MeshInstance3D.new()
		bloc.mesh = forme
		bloc.position.y = etage[3]
		add_child(bloc)
