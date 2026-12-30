extends Node3D
## =============================================================================
## signes_de_vague.gd — Ce qui se voit là d'où une vague va venir
## =============================================================================
## Des oiseaux s'envolent et tournent, la terre se soulève en une longue traînée, une lueur
## de feu rougeoie bas derrière la troupe, et ses éclaireurs portent une torche. Aucun mot,
## aucune flèche. Un seul objet dessiné pour toute la volée, dont le mouvement est dans
## oiseaux.gdshader ; la poussière est celle des murs qui tombent.
## Les feux d'alarme sont des points hauts sous une colonne de fumée ; ici, c'est large et bas.
## Le nœud regarde le château : son +Z y va, la traînée s'étire sur ses côtés.

const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const Torche := preload("res://scripts/lieux/feux/torche.gd")
const OISEAUX := 34
const ENVERGURE_M := 2.2
const ENVOL_S := 5.0
const BRAISE := Color(1.0, 0.36, 0.08)
const GRAINS := 120
const TRAINEE_M := 26.0       # la moitié de sa longueur
const TRAINEE_HAUT_M := 12.0   # là où le vent l'emporte
const LUEUR_DERRIERE_M := 26.0
const MAINS_LIBRES := ["handslot.l", "hand.l"]

var _volee: MultiMeshInstance3D
var _terre: CPUParticles3D
var _lueur: OmniLight3D
var _halo: MeshInstance3D


func _ready() -> void:
	name = "SignesDeVague"
	_lacher_les_oiseaux()
	_lever_la_poussiere()
	_lueur = OmniLight3D.new()
	_lueur.light_color = BRAISE
	_lueur.omni_range = 26.0
	_lueur.light_energy = 0.0
	_lueur.shadow_enabled = false
	_lueur.position.y = 3.0
	add_child(_lueur)
	_poser_le_halo()
	var monte := create_tween().set_parallel()
	monte.tween_property(_lueur, "light_energy", 2.2, 12.0)
	monte.tween_method(_eclairer, 0.0, 1.0, 12.0)
	monte.tween_method(_envoler, 0.0, 1.0, ENVOL_S)


## La troupe est partie de là : tout retombe.
func s_en_aller() -> void:
	_terre.emitting = false
	var baisse := create_tween().set_parallel()
	baisse.tween_property(_lueur, "light_energy", 0.0, 6.0)
	baisse.tween_method(_eclairer, 1.0, 0.0, 6.0)
	baisse.tween_property(_volee, "position", Vector3(0.0, 70.0, 0.0), 14.0).set_ease(Tween.EASE_IN)
	baisse.chain().tween_callback(queue_free)


## Une torche dans la main gauche de cet éclaireur. Elle reste droite, et meurt avec lui.
static func donner_une_torche(ennemi: Node3D) -> void:
	var torche := Torche.new()
	torche.name = "Torche"
	ennemi.add_child(torche)
	torche.position = Vector3(0.45, 1.3, 0.3)  # sans main connue : à son côté
	for squelette: Skeleton3D in ennemi.find_children("*", "Skeleton3D", true, false):
		var os := MAINS_LIBRES.filter(func(nom: String) -> bool: return squelette.find_bone(nom) >= 0)
		if os.is_empty():
			continue
		var main := BoneAttachment3D.new()
		main.bone_name = os[0]
		squelette.add_child(main)
		var suit := RemoteTransform3D.new()
		suit.update_rotation = false
		suit.update_scale = false
		main.add_child(suit)
		suit.remote_path = suit.get_path_to(torche)
		break
	ennemi.mort.connect(func() -> void:
		torche.montrer(false)
		torche.create_tween().tween_callback(torche.queue_free).set_delay(0.4), CONNECT_ONE_SHOT)


func _envoler(part: float) -> void:
	(_volee.material_override as ShaderMaterial).set_shader_parameter("envol", part)


func _eclairer(part: float) -> void:
	(_halo.material_override as ShaderMaterial).set_shader_parameter("force", part)


func _lacher_les_oiseaux() -> void:
	var tirage := RandomNumberGenerator.new()
	tirage.randomize()
	var volee := MultiMesh.new()
	volee.transform_format = MultiMesh.TRANSFORM_3D
	volee.use_custom_data = true
	volee.mesh = _un_oiseau()
	volee.instance_count = OISEAUX
	for i in OISEAUX:
		volee.set_instance_transform(i, Transform3D.IDENTITY)
		volee.set_instance_custom_data(i, Color(tirage.randf(), tirage.randf(), tirage.randf(), tirage.randf()))
	_volee = MultiMeshInstance3D.new()
	_volee.name = "Oiseaux"
	_volee.multimesh = volee
	_volee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_volee.custom_aabb = AABB(Vector3(-24.0, -1.0, -24.0), Vector3(48.0, 44.0, 48.0))
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/oiseaux.gdshader")
	_volee.material_override = matiere
	add_child(_volee)


# Un corps effilé, une queue en éventail et deux ailes coudées, l'avant vers +Z.
static func _un_oiseau() -> ArrayMesh:
	var demi := ENVERGURE_M / 2.0
	var trace := SurfaceTool.new()
	trace.begin(Mesh.PRIMITIVE_TRIANGLES)
	trace.set_normal(Vector3.UP)
	var points := [
		Vector3(0.0, 0.02, 0.34), Vector3(0.06, 0.0, 0.05), Vector3(-0.06, 0.0, 0.05),
		Vector3(0.06, 0.0, 0.05), Vector3(0.0, 0.0, -0.22), Vector3(-0.06, 0.0, 0.05),
		Vector3(0.0, 0.0, -0.16), Vector3(0.09, 0.0, -0.42), Vector3(-0.09, 0.0, -0.42)]
	for cote: float in [-1.0, 1.0]:
		var epaule := Vector3(cote * 0.04, 0.0, 0.14)
		var aisselle := Vector3(cote * 0.04, 0.0, -0.12)
		var coude := Vector3(cote * demi * 0.5, 0.0, 0.2)
		var creux := Vector3(cote * demi * 0.5, 0.0, -0.14)
		var bout := Vector3(cote * demi, 0.0, -0.06)
		points += [epaule, coude, aisselle, coude, creux, aisselle, coude, bout, creux]
	for point: Vector3 in points:
		trace.add_vertex(point)
	return trace.commit()


# Longue et basse d'un côté, haute de l'autre, où le vent l'emporte. Ses bouffées s'effacent
# en touchant le sol : sinon il les couperait d'un trait droit.
func _lever_la_poussiere() -> void:
	_terre = Poussiere.preparer(Vector3.ONE, GRAINS, 7.5, Vector3.RIGHT * 1.6, 7.0, Poussiere.TERRE)
	_terre.one_shot = false
	_terre.explosiveness = 0.0
	var places := PackedVector3Array()
	for i in 256:
		var le_long := (randf() + randf()) / 2.0  # serrée au milieu, elle se perd aux deux bouts
		places.append(Vector3(lerpf(-TRAINEE_M, TRAINEE_M, le_long),
			0.8 + randf() * lerpf(1.0, TRAINEE_HAUT_M, le_long), randf_range(-3.0, 3.0)))
	_terre.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_terre.emission_points = places
	var image := _terre.mesh.duplicate() as QuadMesh
	var matiere := image.material.duplicate() as StandardMaterial3D
	matiere.proximity_fade_enabled = true
	matiere.proximity_fade_distance = 3.0
	image.material = matiere
	_terre.mesh = image
	add_child(_terre)
	_terre.emitting = true


# Des torches qu'on ne voit pas encore : une lueur de feu large et basse, derrière la troupe.
func _poser_le_halo() -> void:
	var forme := QuadMesh.new()
	forme.size = Vector2(130.0, 34.0)
	forme.center_offset = Vector3(0.0, 14.0, 0.0)
	_halo = MeshInstance3D.new()
	_halo.mesh = forme
	_halo.position.z = -LUEUR_DERRIERE_M
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.custom_aabb = AABB(Vector3(-65.0, -3.0, -65.0), Vector3(130.0, 34.0, 130.0))
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/lueur_lointaine.gdshader")
	matiere.set_shader_parameter("teinte", BRAISE)
	_halo.material_override = matiere
	add_child(_halo)
