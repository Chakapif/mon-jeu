extends Area3D
## =============================================================================
## autel_feu.gd — L'autel du feu, au milieu du cratère que gardait le Phénix
## =============================================================================
## Une vasque de pierre noire et sa flamme. On le touche en cliquant dessus, ou en
## venant contre lui. Porter la flamme ensuite est au combat final.

signal touche(joueur: Node3D)

const Calques := preload("res://scripts/calques.gd")

var fiche: Dictionary

var _donne := false


func _ready() -> void:
	name = "Autel"
	collision_layer = Calques.CLIC_PNJ  # la souris le trouve, rien ne s'y cogne
	collision_mask = Calques.DECOR      # le joueur est sur ce calque
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = float(fiche["contact_m"])
	cylindre.height = 3.0
	forme.shape = cylindre
	forme.position.y = 1.5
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
	pierre.albedo_color = Color(0.2, 0.17, 0.17)
	var flamme := StandardMaterial3D.new()
	flamme.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flamme.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flamme.albedo_color = Color(1.0, 0.6, 0.15, 0.75)
	# rayon du bas, rayon du haut, hauteur, place, matière
	for etage: Array in [[1.4, 1.2, 0.3, 0.15, pierre], [0.45, 0.45, 1.0, 0.8, pierre],
			[0.6, 1.1, 0.4, 1.5, pierre], [0.7, 0.0, 2.2, 2.7, flamme]]:
		var forme := CylinderMesh.new()
		forme.bottom_radius = etage[0]
		forme.top_radius = etage[1]
		forme.height = etage[2]
		forme.radial_segments = 10
		forme.material = etage[4]
		var bloc := MeshInstance3D.new()
		bloc.mesh = forme
		bloc.position.y = etage[3]
		add_child(bloc)
