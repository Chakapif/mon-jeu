extends RefCounted
## =============================================================================
## fleche.gd — La flèche des gardes : une hampe, un fer, trois plumes
## =============================================================================
## Dessinée ici : la banque n'a que des flèches de dessin animé. Sa pointe est vers -Z.

const Bucher := preload("res://scripts/lieux/feux/bucher.gd")
const LONG := 0.85


static func creer() -> Node3D:
	var fleche := Node3D.new()
	var hampe := CylinderMesh.new()
	hampe.top_radius = 0.008
	hampe.bottom_radius = 0.008
	hampe.height = LONG
	hampe.radial_segments = 6
	_ajouter(fleche, hampe, Bucher.bois(), Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO))
	var fer := CylinderMesh.new()
	fer.top_radius = 0.0
	fer.bottom_radius = 0.02
	fer.height = 0.09
	fer.radial_segments = 4
	_ajouter(fleche, fer, _uni(Color(0.2, 0.19, 0.18), 0.45, 0.9), Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0.0, 0.0, -LONG / 2.0 - 0.04)))
	var plume := QuadMesh.new()
	plume.size = Vector2(0.16, 0.035)
	var gris := _uni(Color(0.24, 0.22, 0.2), 1.0, 0.0)
	gris.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 3:
		var tour := Basis(Vector3.BACK, TAU * i / 3.0)
		_ajouter(fleche, plume, gris, Transform3D(tour * Basis(Vector3.UP, PI / 2.0), tour * Vector3(0.0, 0.024, 0.0) + Vector3(0.0, 0.0, LONG / 2.0 - 0.12)))
	return fleche


static func _ajouter(ou: Node3D, forme: Mesh, matiere: Material, place: Transform3D) -> void:
	var image := MeshInstance3D.new()
	image.mesh = forme
	image.material_override = matiere
	image.transform = place
	ou.add_child(image)


static func _uni(couleur: Color, rugueux: float, metal: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = rugueux
	matiere.metallic = metal
	return matiere
