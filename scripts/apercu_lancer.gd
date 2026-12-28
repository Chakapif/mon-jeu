extends Node3D
## =============================================================================
## apercu_lancer.gd — L'arc et le rond d'arrivée d'un objet qu'on va lancer
## =============================================================================
## Il ne fait que montrer le chemin de objet_lance.gd. En bleu : mes zones à moi,
## le rouge est réservé au danger. Visible à travers le relief et l'herbe.

const COULEUR := Color(0.35, 0.7, 1.0)
const POINTS_MAX := 92
const EPAISSEUR := 0.18

var _points: MultiMeshInstance3D
var _rond: MeshInstance3D
var _fond: MeshInstance3D


func _ready() -> void:
	name = "ApercuLancer"
	top_level = true
	# Recalculé à chaque image : l'interpolation le ferait traîner.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var perle := SphereMesh.new()
	perle.radius = 0.09
	perle.height = 0.18
	perle.radial_segments = 8
	perle.rings = 4
	var nuee := MultiMesh.new()
	nuee.transform_format = MultiMesh.TRANSFORM_3D
	nuee.mesh = perle
	nuee.instance_count = POINTS_MAX
	_points = MultiMeshInstance3D.new()
	_points.multimesh = nuee
	_poser(_points, 0.9)
	_rond = MeshInstance3D.new()
	_rond.mesh = TorusMesh.new()
	_poser(_rond, 0.9)
	_fond = MeshInstance3D.new()
	_fond.mesh = CylinderMesh.new()
	_poser(_fond, 0.18)
	cacher()


func _poser(forme: GeometryInstance3D, opacite: float) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(COULEUR, opacite)
	matiere.no_depth_test = true
	forme.material_override = matiere
	forme.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forme)


func montrer(chemin: PackedVector3Array, rayon: float) -> void:
	var nombre := mini(chemin.size(), POINTS_MAX)
	for i in nombre:
		_points.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, chemin[i]))
	_points.multimesh.visible_instance_count = nombre
	(_rond.mesh as TorusMesh).outer_radius = rayon
	(_rond.mesh as TorusMesh).inner_radius = rayon - EPAISSEUR
	var disque := _fond.mesh as CylinderMesh
	disque.top_radius = rayon
	disque.bottom_radius = rayon
	disque.height = 0.02
	_rond.position = chemin[-1]
	_fond.position = chemin[-1]
	visible = true


func cacher() -> void:
	visible = false


## Où l'objet arriverait, et jusqu'où il agirait (tests).
func arrivee() -> Vector3:
	return _rond.position


func rayon() -> float:
	return (_rond.mesh as TorusMesh).outer_radius
