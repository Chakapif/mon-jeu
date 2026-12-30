extends Node3D
## =============================================================================
## bloc_qui_tombe.gd — Un bloc de glace, décroché des hauteurs par le hurlement de Garm
## =============================================================================
## D'abord un filet de neige, et le sol qui se soulève, bordé de braise. Puis le bloc, qui éclate au sol. « qui » apprend où il est tombé : bloc_tombe(ou, sur_le_heros, nom).
## Avec « depuis » (un point du monde) dans la fiche, c'est un morceau de ruine qu'il lance : il
## vole de là, en cloche (« haut_m »), sans filet de neige ; « glace » : false, il reste de pierre.

const Signes := preload("res://scripts/lieux/signes_duel.gd")
const Calques := preload("res://scripts/calques.gd")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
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
		if not _fiche.get("glace", true):
			break
		var glace := StandardMaterial3D.new()
		glace.albedo_color = GLACE
		glace.albedo_texture = (maille.mesh.surface_get_material(0) as BaseMaterial3D).albedo_texture
		glace.roughness = 0.22
		glace.rim_enabled = true
		glace.rim = 0.6
		maille.material_override = glace
	_filet = _neige(46, 0.7, 0.32)
	_filet.position.y = 9.0
	_filet.emission_sphere_radius = 0.6
	_filet.direction = Vector3.DOWN
	_filet.spread = 5.0
	_filet.initial_velocity_min = 4.0
	_filet.initial_velocity_max = 7.0
	_filet.gravity = Vector3(0.0, -14.0, 0.0)
	_filet.emitting = not _fiche.has("depuis")


func _physics_process(delta: float) -> void:
	if _signe == null:
		_signe = Signes.esquiver(get_parent(), {"forme": "rond", "portee_m": rayon()}, global_position, Vector3.FORWARD)
	_temps += delta
	var part := clampf(_temps / float(_fiche["chute_s"]), 0.0, 1.0)
	_signe.suivre(part)
	if _fiche.has("depuis"):
		# Lancé : de sa gueule jusqu'ici, en cloche.
		var de: Vector3 = to_local(_fiche["depuis"])
		_bloc.visible = true
		_bloc.position = de.lerp(Vector3.ZERO, part) + Vector3.UP * float(_fiche.get("haut_m", 4.0)) * 4.0 * part * (1.0 - part)
	else:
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
	_qui.bloc_tombe(global_position, dessous, String(_fiche.get("nom", "hurle")))
	_eclater()


func _exit_tree() -> void:
	if is_instance_valid(_signe) and is_physics_processing():
		_signe.queue_free()


func _eclater() -> void:
	get_node("/root/Sons").jouer("rocher_casse", global_position)
	_bloc.hide()
	_filet.emitting = false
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


func _neige(nombre: int, vie: float, taille: float) -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.emitting = false
	grains.amount = nombre
	grains.lifetime = vie
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * taille
	var douce := ShaderMaterial.new()
	douce.shader = DOUCE
	douce.set_shader_parameter("image", GRAIN)
	carre.material = douce
	grains.color = Color(0.62, 0.68, 0.78, 0.5)
	grains.mesh = carre
	grains.scale_amount_min = 0.4
	grains.scale_amount_max = 1.0
	add_child(grains)
	return grains
