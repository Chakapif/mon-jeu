extends Node3D
## =============================================================================
## eclats_de_mur.gd — Les éclats de pierre d'un mur qu'on frappe
## =============================================================================
## Toujours les mêmes émetteurs, créés au chargement : une foule entière peut frapper sans
## rien ajouter à la scène. Tous occupés : le coup part sans éclats.
##     eclats.jaillir(ou, dehors, false)

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const PIERRE := Color("#8a9296")  # celle du donjon, un peu plus claire : une cassure est fraîche
const PETITS := 20
const GROS := 4
const NUAGES := 12
const VU_M := 70.0  # au-delà, personne ne les verrait

## Combien sont partis depuis le début.
var partis := 0

var _petits: Array[CPUParticles3D] = []
var _gros: Array[CPUParticles3D] = []
var _nuages: Array[CPUParticles3D] = []


func _ready() -> void:
	name = "EclatsDeMur"
	var caillou := _caillou()
	for i in PETITS:
		_petits.append(_ranger(_pierres(caillou, 5, 1.0)))
	for i in GROS:
		_gros.append(_ranger(_pierres(caillou, 14, 2.2)))
	for i in NUAGES:
		_nuages.append(_ranger(Poussiere.preparer(Vector3.ONE * 0.12, 2, 0.6, Vector3(0, 0.2, 0.8), 0.9)))


## [param ou] : l'endroit frappé, [param dehors] : le sens du mur vers celui qui frappe.
func jaillir(ou: Vector3, dehors: Vector3, fort: bool) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and camera.global_position.distance_to(ou) > VU_M:
		return
	if _lancer(_gros if fort else _petits, ou, dehors):
		partis += 1
	_lancer(_nuages, ou, dehors)


func _lancer(reserve: Array[CPUParticles3D], ou: Vector3, dehors: Vector3) -> bool:
	for jet in reserve:
		if jet.emitting:
			continue
		jet.global_transform = Transform3D(Basis.looking_at(-dehors), ou)
		jet.reset_physics_interpolation()
		jet.restart()
		jet.emitting = true
		return true
	return false


func _ranger(jet: CPUParticles3D) -> CPUParticles3D:
	add_child(jet)
	return jet


func _pierres(caillou: Mesh, nombre: int, force: float) -> CPUParticles3D:
	var jet := CPUParticles3D.new()
	jet.emitting = false
	jet.one_shot = true
	jet.mesh = caillou
	jet.amount = nombre
	jet.lifetime = 0.8
	jet.explosiveness = 0.95
	jet.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	jet.emission_sphere_radius = 0.1 * force
	jet.direction = Vector3(0, 0.55, 1)
	jet.spread = 40.0
	jet.gravity = Vector3.DOWN * 14.0
	jet.initial_velocity_min = 1.5 * sqrt(force)
	jet.initial_velocity_max = 4.5 * sqrt(force)
	jet.angle_max = 360.0
	jet.angular_velocity_min = -400.0
	jet.angular_velocity_max = 400.0
	jet.scale_amount_min = 0.5 * force
	jet.scale_amount_max = 1.3 * force
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return jet


func _caillou() -> Mesh:
	var caillou := PrismMesh.new()
	caillou.size = Vector3(0.17, 0.12, 0.13)
	caillou.left_to_right = 0.3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = PIERRE
	matiere.roughness = 0.9
	caillou.material = matiere
	return caillou
