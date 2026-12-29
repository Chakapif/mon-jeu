extends Node3D
## =============================================================================
## bloc_qui_tombe.gd — Un bloc de glace, décroché des hauteurs par le hurlement de Garm
## =============================================================================
## D'abord un filet de neige, une ombre qui se resserre et le liseré de braise de sa zone. Puis
## le bloc, qui éclate au sol. « qui » apprend où il est tombé : bloc_tombe(ou, sur_le_heros).

const Signes := preload("res://scripts/lieux/signes_duel.gd")
const Calques := preload("res://scripts/calques.gd")
const GRAIN := preload("res://assets/effets/particules/circle_05.png")
const MODELE := "res://assets/lieux/gnipa/bloc.glb"
const GROUPE := &"blocs_de_garm"
const DE_HAUT_M := 24.0
const CHUTE_S := 0.4       # s : la fin, quand on le voit arriver
const GLACE := Color(0.66, 0.78, 0.9)

var _fiche: Dictionary
var _qui: Node
var _temps := 0.0
var _bloc: Node3D
var _ombre: StandardMaterial3D
var _filet: CPUParticles3D
var _signe: Node3D


func preparer(fiche: Dictionary, qui: Node) -> void:
	_fiche = fiche
	_qui = qui


## Le sol sous le héros : c'est là qu'il tombera.
static func sol_sous(heros: CharacterBody3D) -> Vector3:
	var de := heros.global_position
	var vue := PhysicsRayQueryParameters3D.create(de + Vector3.UP, de + Vector3.DOWN * 12.0, Calques.DECOR, [heros.get_rid()])
	var sol := heros.get_world_3d().direct_space_state.intersect_ray(vue)
	return de if sol.is_empty() else sol["position"]


func rayon() -> float:
	return float(_fiche["rayon_m"])


## Le temps qu'il reste pour en sortir.
func restant() -> float:
	return float(_fiche["chute_s"]) - _temps


func _ready() -> void:
	add_to_group(GROUPE)
	_bloc = (load(MODELE) as PackedScene).instantiate()
	_bloc.scale = Vector3.ONE * rayon()
	_bloc.visible = false
	add_child(_bloc)
	for maille: MeshInstance3D in _bloc.find_children("*", "MeshInstance3D", true, false):
		var glace := StandardMaterial3D.new()
		glace.albedo_color = GLACE
		glace.albedo_texture = (maille.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture
		glace.roughness = 0.22
		glace.rim_enabled = true
		glace.rim = 0.6
		maille.material_override = glace
	_ombre = _matiere(Color(0.0, 0.005, 0.02, 0.0), false)
	var carre := QuadMesh.new()
	carre.orientation = PlaneMesh.FACE_Y
	carre.size = Vector2.ONE * rayon() * 2.6
	carre.material = _ombre
	var plat := MeshInstance3D.new()
	plat.mesh = carre
	plat.position.y = 0.06
	plat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plat)
	_filet = _neige(46, 0.7, 0.32)
	_filet.position.y = 9.0
	_filet.emission_sphere_radius = 0.6
	_filet.direction = Vector3.DOWN
	_filet.spread = 5.0
	_filet.initial_velocity_min = 4.0
	_filet.initial_velocity_max = 7.0
	_filet.gravity = Vector3(0.0, -14.0, 0.0)
	_filet.emitting = true


func _physics_process(delta: float) -> void:
	if _signe == null:
		_signe = Signes.esquiver(get_parent(), {"forme": "rond", "portee_m": rayon()}, global_position, Vector3.FORWARD)
	_temps += delta
	var part := clampf(_temps / float(_fiche["chute_s"]), 0.0, 1.0)
	_signe.suivre(part)
	_ombre.albedo_color.a = 0.75 * part * part
	_bloc.visible = restant() < CHUTE_S
	_bloc.position.y = DE_HAUT_M * pow(clampf(restant() / CHUTE_S, 0.0, 1.0), 0.8)
	_bloc.rotation = Vector3(_temps * 2.0, _temps, 0.0)
	if restant() > 0.0:
		return
	set_physics_process(false)
	remove_from_group(GROUPE)
	_signe.lacher(get_parent(), true)
	var dessous := false
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ecart := (heros.global_position - global_position)
		dessous = dessous or Vector2(ecart.x, ecart.z).length() < rayon() and absf(ecart.y) < 2.5
	_qui.bloc_tombe(global_position, dessous)
	_eclater()


func _exit_tree() -> void:
	if is_instance_valid(_signe) and is_physics_processing():
		_signe.queue_free()


func _eclater() -> void:
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	_bloc.hide()
	_filet.emitting = false
	create_tween().tween_property(_ombre, "albedo_color:a", 0.0, 0.5)
	var gerbe := _neige(70, 0.9, 0.7)
	gerbe.one_shot = true
	gerbe.explosiveness = 0.95
	gerbe.emission_sphere_radius = rayon() * 0.6
	gerbe.direction = Vector3.UP
	gerbe.spread = 75.0
	gerbe.initial_velocity_min = 2.0
	gerbe.initial_velocity_max = 7.0
	gerbe.gravity = Vector3(0.0, -9.0, 0.0)
	gerbe.emitting = true
	# Des éclats du bloc lui-même, qui roulent.
	var eclats := CPUParticles3D.new()
	eclats.mesh = (_bloc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	eclats.material_override = (_bloc.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_override
	eclats.amount = 14
	eclats.lifetime = 0.9
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = 0.6
	eclats.direction = Vector3.UP
	eclats.spread = 65.0
	eclats.initial_velocity_min = 3.0
	eclats.initial_velocity_max = 7.5
	eclats.gravity = Vector3(0.0, -16.0, 0.0)
	eclats.angle_max = 360.0
	eclats.scale_amount_min = 0.12
	eclats.scale_amount_max = 0.4
	add_child(eclats)
	eclats.emitting = true
	get_tree().create_timer(1.4, false).timeout.connect(queue_free)


static func _matiere(couleur: Color, de_face: bool) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX if de_face else BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_texture = GRAIN
	matiere.albedo_color = couleur
	if de_face:
		matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	return matiere


func _neige(nombre: int, vie: float, taille: float) -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.emitting = false
	grains.amount = nombre
	grains.lifetime = vie
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille
	carre.material = _matiere(Color(0.82, 0.88, 0.96, 0.55), true)
	grains.mesh = carre
	grains.scale_amount_min = 0.4
	grains.scale_amount_max = 1.0
	add_child(grains)
	return grains
