extends Node3D
## =============================================================================
## coup_gerbe.gd — Le sol arraché là où le Ver frappe : du sable, ou de l'acide
## =============================================================================
##   Gerbe.lancer(chez, point, rayon, haut_m)            # du sable
##   Gerbe.lancer(chez, point, rayon, haut_m, "acide")
## Une couronne déchirée, des mottes ou des gouttes, un nuage filmé. Rien ne sort du
## rayon, sauf la brume. Purement visuel ; elle s'efface toute seule.

const COURONNE := preload("res://scripts/boss_final/terre/coup_couronne.gdshader")
const NUEE := preload("res://scripts/boss_final/terre/coup_nuee.gdshader")
const GRAINS := preload("res://scripts/boss_final/terre/coup_grains.gdshader")
const Annonces := preload("res://scripts/boss_final/terre/annonces_ver.gd")
const Formes := preload("res://scripts/boss_final/terre/formes_ver.gd")
const POIDS := 13.0  # comme dans coup_grains.gdshader
const SORTES := {"sable": 0, "acide": 1}
const TOUR := 96
const RANGS := 14
const REPLI := 1.6   # la brume traîne après la chute, en part de sa durée

static var _grille: ArrayMesh

var rayon := 4.5
var haut_m := 5.0
var sorte := "sable"
var couronne := true

var _age := 0.0
var _hate := 1.0
var _chute_s := 1.0
var _matieres: Array[ShaderMaterial] = []
var _lampe: OmniLight3D


static func lancer(chez: Node3D, point: Vector3, combien: float, haut: float, de_quoi := "sable", avec_couronne := true) -> Node3D:
	var gerbe: Node3D = new()
	gerbe.rayon = combien
	gerbe.haut_m = haut
	gerbe.sorte = de_quoi
	gerbe.couronne = avec_couronne
	gerbe.top_level = true
	chez.add_child(gerbe)
	gerbe.global_position = point
	gerbe.reset_physics_interpolation()
	return gerbe


func _ready() -> void:
	_chute_s = 2.0 * sqrt(2.0 * haut_m / POIDS)
	if couronne:
		for i in 2:  # deux épaisseurs : entre les filets on voit d'autres filets
			var part := 1.0 - 0.3 * i
			var mur := _montrer(_lever_une_grille(), COURONNE)
			mur.material_override.set_shader_parameter("rayon", rayon * part)
			mur.material_override.set_shader_parameter("haut_m", haut_m * (1.0 + 0.25 * i))
			mur.material_override.set_shader_parameter("graine", randf())
			mur.material_override.set_shader_parameter("chute_s", _chute_s)
	var petits := clampi(int(rayon * rayon * 7.0), 40, 190)
	var goutte := SphereMesh.new()
	goutte.radius = 0.5
	goutte.height = 1.0
	goutte.radial_segments = 6
	goutte.rings = 3
	_semer(goutte, GRAINS, petits, 0.6, [0.04, 0.15] if sorte == "sable" else [0.05, 0.19])
	var nuee := _semer(QuadMesh.new(), NUEE, clampi(int(rayon * 9.0), 14, 44), 0.55, [0.0, 1.0])
	nuee.material_override.render_priority = 3
	nuee.material_override.set_shader_parameter("planche", Formes.FUMEE)
	nuee.material_override.set_shader_parameter("vie_s", _chute_s * REPLI)
	if sorte == "acide":
		nuee.material_override.set_shader_parameter("opacite", 0.4)
		nuee.material_override.set_shader_parameter("teinte", Color("7d8a4c"))
		_lampe = OmniLight3D.new()
		_lampe.light_color = Formes.couleur("acide")
		_lampe.omni_range = rayon * 3.0
		_lampe.position.y = 1.0
		add_child(_lampe)
	_avancer(0.0)


## Ce qui l'a lancée s'arrête : elle retombe aussitôt.
func couper() -> void:
	_hate = 4.0


func _process(delta: float) -> void:
	_avancer(delta * _hate)
	if _age > _chute_s * REPLI + 0.2:
		queue_free()


func _avancer(delta: float) -> void:
	_age += delta
	for habit in _matieres:
		habit.set_shader_parameter("age", _age)
	if _lampe != null:
		_lampe.light_energy = 3.0 * exp(-_age * 4.0)


func _semer(forme: Mesh, shader: Shader, nombre: int, dans: float, tailles: Array) -> MultiMeshInstance3D:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = forme
	semis.instance_count = nombre
	for i in nombre:
		var ici := Vector3(sqrt(randf()) * rayon * dans, 0.0, 0.0).rotated(Vector3.UP, randf() * TAU)
		semis.set_instance_transform(i, Transform3D(Basis.IDENTITY, ici))
		semis.set_instance_custom_data(i, Color(randf(), randf(), randf(), lerpf(tailles[0], tailles[1], pow(randf(), 2.0))))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = semis
	_habiller(noeud, shader)
	return noeud


func _montrer(forme: Mesh, shader: Shader) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	_habiller(noeud, shader)
	return noeud


func _habiller(noeud: GeometryInstance3D, shader: Shader) -> void:
	var habit := ShaderMaterial.new()
	habit.shader = shader
	habit.set_shader_parameter("bruit", Annonces.EffetZone.BRUIT)
	habit.set_shader_parameter("sorte", SORTES[sorte])
	habit.set_shader_parameter("teinte", Formes.couleur("sable_leve" if sorte == "sable" else "acide"))
	habit.set_shader_parameter("rayon", rayon)
	habit.set_shader_parameter("haut_m", haut_m)
	_matieres.append(habit)
	noeud.material_override = habit
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.UP * haut_m * 0.5, Vector3.ZERO).grow(rayon * 1.5 + haut_m)
	add_child(noeud)


# Une grille de 1 sur 1 : le shader l'enroule et la lance.
static func _lever_une_grille() -> ArrayMesh:
	if _grille == null:
		var outil := SurfaceTool.new()
		outil.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in RANGS + 1:
			for i in TOUR + 1:
				outil.set_normal(Vector3.UP)
				outil.add_vertex(Vector3(float(i) / TOUR, float(j) / RANGS, 0.0))
		for j in RANGS:
			for i in TOUR:
				var ici := j * (TOUR + 1) + i
				for coin: int in [ici, ici + 1, ici + TOUR + 2, ici, ici + TOUR + 2, ici + TOUR + 1]:
					outil.add_index(coin)
		_grille = outil.commit()
	return _grille
