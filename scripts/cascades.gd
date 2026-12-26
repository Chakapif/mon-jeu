extends Node3D
## =============================================================================
## cascades.gd — Cascades qui tombent des îles volantes
## =============================================================================
## Ajouté par iles_volantes.gd. Peu coûteux exprès : un seul maillage pour les
## chutes d'eau (rayures qui défilent), un seul pour l'écume, et quelques
## particules de brume à l'arrivée.

const LARGEUR := 3.0
const AVANCEE := 2.5    # l'eau s'écarte du bord en tombant (m)
const TRONCONS := 8
const DISTANCE_BRUME := 120.0

const EAU := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
void fragment() {
	float fil = sin(UV.x * 23.0) * 0.5 + 0.5;
	float onde = sin((UV.y - TIME * 9.0) * 0.9 + sin(UV.x * 11.0) * 2.5) * 0.5 + 0.5;
	float blanc = smoothstep(0.55, 1.0, onde * 0.7 + fil * 0.3);
	ALBEDO = mix(vec3(0.35, 0.68, 0.86), vec3(0.95, 0.98, 1.0), blanc);
	ALPHA = (0.6 + 0.35 * blanc) * smoothstep(0.0, 0.12, min(UV.x, 1.0 - UV.x));
}"
const ECUME := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
void fragment() {
	float r = distance(UV, vec2(0.5)) * 2.0;
	float ride = sin(r * 18.0 - TIME * 6.0) * 0.5 + 0.5;
	ALBEDO = vec3(0.93, 0.97, 1.0);
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * (0.45 + 0.45 * ride);
}"


## "iles" est le nœud iles_volantes.gd, qui connaît le bord de chaque île.
## "liste" : une cascade par ligne, (île, direction x, direction z, hauteur
## d'arrivée), par exemple -0.6 pour la surface d'un lac.
func construire(iles: Node3D, liste: Array[Vector4]) -> void:
	var eau := SurfaceTool.new()
	eau.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ecume := SurfaceTool.new()
	ecume.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brume := _maillage_brume()
	for c in liste:
		var direction := Vector3(c.y, 0, c.z).normalized()
		var haut: Vector3 = iles.bord(int(c.x), direction) + Vector3.DOWN * 0.05
		var cote := direction.cross(Vector3.UP).normalized() * LARGEUR * 0.5
		var precedent := haut
		for k in range(1, TRONCONS + 1):
			var part := float(k) / TRONCONS
			var p := haut + direction * AVANCEE * sqrt(part)
			p.y = lerpf(haut.y, c.w, part)
			var v0 := haut.y - precedent.y  # UV.y en mètres de chute
			var v1 := haut.y - p.y
			_quad(eau, [precedent - cote, precedent + cote, p + cote, p - cote],
				[Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)])
			precedent = p
		var centre := precedent + Vector3.UP * 0.12
		var r := LARGEUR * 1.1
		_quad(ecume, [centre + Vector3(-r, 0, -r), centre + Vector3(r, 0, -r),
			centre + Vector3(r, 0, r), centre + Vector3(-r, 0, r)],
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		_brume(brume, centre)
	_ajouter("Chutes", eau, EAU)
	_ajouter("Ecume", ecume, ECUME)


func _quad(st: SurfaceTool, points: Array, uv: Array) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.add_vertex(points[i])


func _ajouter(nom: String, st: SurfaceTool, code: String) -> void:
	var shader := Shader.new()
	shader.code = code
	var matiere := ShaderMaterial.new()
	matiere.shader = shader
	var noeud := MeshInstance3D.new()
	noeud.name = nom
	noeud.mesh = st.commit()
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(noeud)


## Une pastille blanche aux bords fondus, toujours face à la caméra.
func _maillage_brume() -> QuadMesh:
	var degrade := Gradient.new()
	degrade.set_color(0, Color(1, 1, 1, 0.35))
	degrade.set_color(1, Color(1, 1, 1, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = degrade
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 32
	texture.height = 32
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = texture
	var quad := QuadMesh.new()
	quad.size = Vector2(3, 3)
	quad.material = matiere
	return quad


func _brume(maillage: Mesh, position_arrivee: Vector3) -> void:
	var brume := CPUParticles3D.new()
	brume.mesh = maillage
	brume.position = position_arrivee + Vector3.UP * 0.5
	brume.amount = 8
	brume.lifetime = 2.0
	brume.preprocess = 2.0
	brume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	brume.emission_sphere_radius = LARGEUR * 0.5
	brume.direction = Vector3.UP
	brume.spread = 40.0
	brume.initial_velocity_min = 0.5
	brume.initial_velocity_max = 1.4
	brume.gravity = Vector3.ZERO
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1, 1, 1, 1))
	fondu.set_color(1, Color(1, 1, 1, 0))
	brume.color_ramp = fondu
	brume.visibility_range_end = DISTANCE_BRUME
	add_child(brume)
