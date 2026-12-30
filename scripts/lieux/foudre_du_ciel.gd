extends MeshInstance3D
## =============================================================================
## foudre_du_ciel.gd — La vraie foudre : un tronc brisé, des branches, le sol qui fume
## =============================================================================
##     FoudreDuCiel.tomber(carte, haut, bas, couleur)
##     FoudreDuCiel.arc(carte, de, a, couleur)     un petit arc, sur un corps
## L'éclair des sorts (effets_sorts.gd) est fait pour partir d'une main ; celui-ci tombe d'un
## nuage et se voit de cent mètres. Il clignote, s'éteint en une demi-seconde, et laisse au
## sol une brûlure qui fume. Commun à tous les lieux.

const TRAIT := preload("res://scripts/lieux/foudre_du_ciel.gdshader")
const BRULURE := preload("res://scripts/lieux/brulure.gdshader")
const DOUCE := preload("res://scripts/particule_douce.gdshader")
const FUMEE := preload("res://assets/effets/particules/smoke_04.png")
const CLIGNOTE := [[0.0, 1.0], [0.06, 0.35], [0.1, 1.0], [0.17, 0.25], [0.22, 0.8], [0.5, 0.0]]
const TRONC_M := 0.75       # demi-largeur du halo
const BRULURE_S := 14.0
const LUEUR_M := 55.0


static func tomber(carte: Node3D, haut: Vector3, bas: Vector3, couleur := Color(0.62, 0.74, 1.0), marque_le_sol := true) -> void:
	var foudre: MeshInstance3D = (load("res://scripts/lieux/foudre_du_ciel.gd") as GDScript).new()
	carte.add_child(foudre)
	foudre.top_level = true
	foudre.global_transform = Transform3D(Basis.IDENTITY, bas)
	foudre._tracer(haut - bas, couleur)
	if marque_le_sol:
		_bruler(carte, bas, couleur)


## Un petit arc entre deux points, le temps d'un battement : la foudre qui court sur un corps.
static func arc(carte: Node3D, de: Vector3, a: Vector3, couleur: Color, large_m := 0.14) -> void:
	var trait_ := MeshInstance3D.new()
	trait_.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var forme := SurfaceTool.new()
	forme.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ruban(forme, _briser(Vector3.ZERO, a - de, 0.16, 4), large_m, 1.0, 0.5)
	var matiere := ShaderMaterial.new()
	matiere.shader = TRAIT
	matiere.set_shader_parameter("teinte", couleur)
	forme.set_material(matiere)
	trait_.mesh = forme.commit()
	trait_.top_level = true
	carte.add_child(trait_)
	trait_.global_position = de
	var vie := trait_.create_tween()
	vie.tween_method(func(force: float) -> void: matiere.set_shader_parameter("force", force), 1.0, 0.0, 0.16)
	vie.tween_callback(trait_.queue_free)


func _tracer(haut: Vector3, couleur: Color) -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var forme := SurfaceTool.new()
	forme.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tronc := _briser(haut, Vector3.ZERO, 0.085, 6)
	_ruban(forme, tronc, TRONC_M, 1.0, 0.75)
	for i in 7:
		var rang := randi_range(6, tronc.size() - 14)
		var reste := tronc[rang].length() * randf_range(0.2, 0.5)
		var sens := (tronc[rang + 1] - tronc[rang]).normalized().rotated(Vector3.UP, randf() * TAU)
		sens = (sens + Vector3(randf_range(-1, 1), -0.15, randf_range(-1, 1)) * 0.9).normalized()
		_ruban(forme, _briser(tronc[rang], tronc[rang] + sens * reste, 0.11, 4), TRONC_M * 0.45, 0.6, 0.0)
	var matiere := ShaderMaterial.new()
	matiere.shader = TRAIT
	matiere.set_shader_parameter("teinte", couleur)
	forme.set_material(matiere)
	mesh = forme.commit()
	extra_cull_margin = 4.0
	var lueur := OmniLight3D.new()
	lueur.light_color = couleur.lerp(Color.WHITE, 0.3)
	lueur.omni_range = LUEUR_M
	lueur.position = Vector3.UP * 5.0
	add_child(lueur)
	var vie := create_tween()
	vie.tween_method(func(t: float) -> void:
		var force := _force(t)
		matiere.set_shader_parameter("force", force)
		lueur.light_energy = 9.0 * force, 0.0, CLIGNOTE[-1][0], CLIGNOTE[-1][0])
	vie.tween_callback(queue_free)


static func _force(t: float) -> float:
	for i in range(1, CLIGNOTE.size()):
		if t <= CLIGNOTE[i][0]:
			return lerpf(CLIGNOTE[i - 1][1], CLIGNOTE[i][1], (t - CLIGNOTE[i - 1][0]) / (CLIGNOTE[i][0] - CLIGNOTE[i - 1][0]))
	return 0.0


# Chaque moitié se décale, puis chaque quart... : la foudre, en six passes.
static func _briser(de: Vector3, a: Vector3, ecart: float, passes: int) -> PackedVector3Array:
	var points := PackedVector3Array([de, a])
	var large := de.distance_to(a) * ecart
	for passe in passes:
		var plus := PackedVector3Array()
		for i in points.size() - 1:
			var milieu := (points[i] + points[i + 1]) / 2.0
			milieu += Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1)) * large
			plus.append(points[i])
			plus.append(milieu)
		plus.append(points[-1])
		points = plus
		large *= 0.52
	return points


# De plus en plus fin et pâle jusqu'à « fin » (part de la largeur au bout).
static func _ruban(forme: SurfaceTool, points: PackedVector3Array, large: float, force: float, fin: float) -> void:
	for i in points.size() - 1:
		var sens := (points[i + 1] - points[i]).normalized()
		for coin: Array in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var part := float(i + coin[0]) / (points.size() - 1)
			forme.set_normal(sens)
			forme.set_uv(Vector2(coin[1], part))
			forme.set_uv2(Vector2(large * lerpf(1.0, fin, part), 0.0))
			forme.set_color(Color(1, 1, 1, force * lerpf(1.0, maxf(fin, 0.2), part)))
			forme.add_vertex(points[i + coin[0]])


# Le sol noirci, encore parcouru d'un reste de lumière, et une fumée qui monte.
static func _bruler(carte: Node3D, ou: Vector3, couleur: Color) -> void:
	var trace := MeshInstance3D.new()
	var carre := PlaneMesh.new()
	carre.size = Vector2.ONE * 5.2
	carre.subdivide_width = 1
	var matiere := ShaderMaterial.new()
	matiere.shader = BRULURE
	matiere.set_shader_parameter("teinte", couleur)
	matiere.set_shader_parameter("graine", randf() * 10.0)
	carre.material = matiere
	trace.mesh = carre
	trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carte.add_child(trace)
	trace.global_position = ou + Vector3.UP * 0.05
	trace.global_rotation = Vector3(0.0, randf() * TAU, 0.0)
	var fumee := CPUParticles3D.new()
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * 1.4
	var douce := ShaderMaterial.new()
	douce.shader = DOUCE
	douce.set_shader_parameter("image", FUMEE)
	bouffee.material = douce
	fumee.mesh = bouffee
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.amount = 14
	fumee.lifetime = 3.0
	fumee.one_shot = true
	fumee.explosiveness = 0.55
	fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fumee.emission_sphere_radius = 0.8
	fumee.direction = Vector3.UP
	fumee.spread = 25.0
	fumee.gravity = Vector3(0.15, 0.3, 0.1)
	fumee.initial_velocity_min = 0.6
	fumee.initial_velocity_max = 1.8
	fumee.angle_max = 360.0
	fumee.scale_amount_min = 0.7
	fumee.scale_amount_max = 1.6
	var teintes := Gradient.new()
	teintes.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	teintes.colors = PackedColorArray([Color(0.5, 0.52, 0.58, 0.0), Color(0.3, 0.3, 0.33, 0.5), Color(0.22, 0.22, 0.24, 0.25), Color(0.2, 0.2, 0.2, 0.0)])
	fumee.color_ramp = teintes
	trace.add_child(fumee)
	fumee.emitting = true
	var vie := trace.create_tween()
	vie.tween_method(func(t: float) -> void: matiere.set_shader_parameter("temps", t), 0.0, 1.0, BRULURE_S)
	vie.tween_callback(trace.queue_free)
