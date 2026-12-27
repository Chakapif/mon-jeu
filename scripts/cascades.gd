extends RefCounted
## =============================================================================
## cascades.gd — Cascades qui tombent des îles volantes jusqu'à l'eau
## =============================================================================
## Appelé par iles_volantes.gd. Par île : un maillage d'eau (bassin, ruisseau,
## chutes) posé SOUS le maillage de l'île, et son écume. Ils suivent donc l'île
## qui sort de l'eau. Tout se passe dans la matière : rien n'est dessiné sous
## la surface, et l'écume reste à sa hauteur. La brume et le bruit viennent
## quand les îles sont en place. Aucune collision.

const TRONCONS := 14
const RUISSEAU := 3.5          # longueur entre le bassin et le bord (m)
const COTES_BASSIN := 10
const DISTANCE_BRUME := 160.0
const GOUTTES := 12            # bouffées de brume par cascade

## L'eau : des filets qui défilent ; plus blanche et plus légère vers le bas.
const EAU := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float niveau = -0.6;
varying float hauteur;
void vertex() {
	hauteur = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - niveau;
}
void fragment() {
	if (hauteur < 0.0) {
		discard;
	}
	float fil = sin(UV.x * 23.0) * 0.5 + 0.5;
	float onde = sin((UV.y - TIME * 9.0) * 0.9 + sin(UV.x * 11.0) * 2.5) * 0.5 + 0.5;
	float blanc = smoothstep(0.55, 1.0, onde * 0.7 + fil * 0.3);
	float brume = 1.0 - smoothstep(0.0, 9.0, hauteur);
	ALBEDO = mix(vec3(0.3, 0.64, 0.84), vec3(0.95, 0.98, 1.0), max(blanc, brume * 0.8));
	ALPHA = (0.65 + 0.3 * blanc) * smoothstep(0.0, 0.14, min(UV.x, 1.0 - UV.x))
			* (1.0 - 0.4 * brume);
}"

## L'écume : des rides rondes, à la surface tant que l'île est hors de l'eau.
const ECUME := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform float niveau = -0.6;
varying float sortie;
void vertex() {
	sortie = MODEL_MATRIX[3].y + UV2.x - niveau;
	VERTEX.y += niveau + 0.15 - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}
void fragment() {
	if (sortie < 0.0) {
		discard;
	}
	float r = distance(UV, vec2(0.5)) * 2.0;
	float ride = sin(r * 18.0 - TIME * 6.0) * 0.5 + 0.5;
	ALBEDO = vec3(0.93, 0.97, 1.0);
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * (0.45 + 0.45 * ride);
}"

static var _matieres := {}


## Le ruisseau d'une cascade : [bassin, bord]. "iles" est le nœud
## iles_volantes.gd ; "c" : (île, angle en degrés, largeur, avancée).
static func ruisseau(iles: Node3D, c: Vector4) -> Array[Vector3]:
	var direction := _direction(c)
	var bord: Vector3 = iles.bord(int(c.x), direction)
	return [bord - direction * RUISSEAU, bord]


## Où l'eau touche la surface.
static func arrivee(iles: Node3D, c: Vector4, niveau: float) -> Vector3:
	var p: Vector3 = ruisseau(iles, c)[1] + _direction(c) * c.w
	p.y = niveau
	return p


static func _direction(c: Vector4) -> Vector3:
	return Vector3(cos(deg_to_rad(c.y)), 0.0, sin(deg_to_rad(c.y)))


## Affiche des témoins minuscules : les matières se compilent au chargement.
static func temoins(parent: Node3D) -> void:
	for nom: String in ["eau", "ecume", "brume"]:
		var noeud := MeshInstance3D.new()
		noeud.mesh = QuadMesh.new()
		noeud.material_override = _matiere(nom)
		noeud.scale = Vector3.ONE * 0.001
		parent.add_child(noeud)
	var nuee := _brume(PackedVector3Array([Vector3.ZERO]))
	nuee.scale = Vector3.ONE * 0.001
	parent.add_child(nuee)


## Pose les cascades de "liste" sur les maillages « Ile%d » déjà construits.
static func construire(iles: Node3D, liste: Array[Vector4], niveau: float) -> void:
	var par_ile := {}
	for c in liste:
		par_ile.get_or_add(int(c.x), []).append(c)
	for i: int in par_ile:
		var ile := iles.get_node("Ile%d" % (i + 1))
		var eau := SurfaceTool.new()
		eau.begin(Mesh.PRIMITIVE_TRIANGLES)
		var ecume := SurfaceTool.new()
		ecume.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c: Vector4 in par_ile[i]:
			_une_chute(eau, iles, c, niveau)
			var p := arrivee(iles, c, niveau)
			var r := c.z * 1.2
			var haut: float = iles.bord(i, _direction(c)).y
			_quad(ecume, [p + Vector3(-r, 0, -r), p + Vector3(r, 0, -r), p + Vector3(r, 0, r), p + Vector3(-r, 0, r)],
				[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], haut)
		_ajouter(ile, "Eau", eau, _matiere("eau"))
		_ajouter(ile, "Ecume", ecume, _matiere("ecume"))


static func _une_chute(st: SurfaceTool, iles: Node3D, c: Vector4, niveau: float) -> void:
	var direction := _direction(c)
	var cote := direction.cross(Vector3.UP).normalized() * c.z * 0.5
	var trajet := ruisseau(iles, c)
	var source: Vector3 = trajet[0] + Vector3.UP * 0.08
	var haut: Vector3 = trajet[1] + Vector3.UP * 0.08
	# Le bassin : bleu au milieu, fondu sur le pourtour.
	for k in COTES_BASSIN:
		var coins: Array[Vector3] = [source + Vector3.UP * 0.01]
		for s in [k, k + 1]:
			var a: float = TAU * s / COTES_BASSIN
			coins.append(coins[0] + Vector3(cos(a), 0, sin(a)) * c.z * 0.75)
		for j in 3:
			st.set_uv(Vector2(0.5 if j == 0 else 0.03, 0.0 if j == 0 else 1.5))
			st.set_uv2(Vector2(haut.y, 0))
			st.add_vertex(coins[j])
	# Le ruisseau, plus étroit que la chute, puis la chute elle-même.
	_quad(st, [source - cote * 0.6, source + cote * 0.6, haut + cote, haut - cote],
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, RUISSEAU), Vector2(0, RUISSEAU)], haut.y)
	var precedent := haut
	var demi := cote
	var parcouru := RUISSEAU
	for k in range(1, TRONCONS + 1):
		var part := float(k) / TRONCONS
		var p := haut + direction * c.w * sqrt(part)
		p.y = lerpf(haut.y, niveau - 0.5, part)
		var large := cote * (1.0 + 0.5 * part)
		var suite := parcouru + precedent.distance_to(p)
		_quad(st, [precedent - demi, precedent + demi, p + large, p - large],
			[Vector2(0, parcouru), Vector2(1, parcouru), Vector2(1, suite), Vector2(0, suite)], haut.y)
		precedent = p
		demi = large
		parcouru = suite


static func _quad(st: SurfaceTool, points: Array, uv: Array, haut: float) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.set_uv2(Vector2(haut, 0))
		st.add_vertex(points[i])


static func _ajouter(ile: Node, nom: String, st: SurfaceTool, matiere: Material) -> void:
	var noeud := MeshInstance3D.new()
	noeud.name = nom
	noeud.mesh = st.commit()
	noeud.material_override = matiere
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# L'écume est replacée par sa matière : sa boîte d'origine ne suffit pas.
	noeud.extra_cull_margin = 80.0
	ile.add_child(noeud)


## Brume (une seule nuée pour toutes les arrivées) et bruit d'eau situé.
static func animer(iles: Node3D, liste: Array[Vector4], niveau: float) -> void:
	var milieu := Vector3.ZERO
	for c in liste:
		milieu += arrivee(iles, c, niveau) / liste.size()
	var points := PackedVector3Array()
	var alea := RandomNumberGenerator.new()
	alea.seed = 3
	var sons := iles.get_node_or_null("/root/Sons")
	var sonores := {}
	for c in liste:
		var p := arrivee(iles, c, niveau)
		for k in GOUTTES:
			var ecart := Vector3(alea.randf_range(-1, 1), alea.randf_range(0, 0.5), alea.randf_range(-1, 1))
			points.append(p + ecart * c.z * 0.6 - milieu)
		# Un bruit par île, au pied de sa première chute.
		if sons != null and not sonores.has(int(c.x)):
			var repere := Node3D.new()
			repere.name = "BruitCascade%d" % (int(c.x) + 1)
			repere.position = p + Vector3.UP
			iles.add_child(repere)
			sons.attacher("cascade_boucle", repere)
			sonores[int(c.x)] = true
	var nuee := _brume(points)
	nuee.name = "BrumeCascades"
	nuee.position = milieu + Vector3.UP * 0.5
	iles.add_child(nuee)


## Des pastilles blanches aux bords fondus, toujours face à la caméra.
static func _brume(points: PackedVector3Array) -> CPUParticles3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(3, 3)
	quad.material = _matiere("brume")
	var brume := CPUParticles3D.new()
	brume.mesh = quad
	brume.amount = maxi(1, points.size() * 2 / 3)
	brume.lifetime = 2.2
	brume.preprocess = 2.2
	brume.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	brume.emission_points = points
	brume.direction = Vector3.UP
	brume.spread = 40.0
	brume.initial_velocity_min = 0.5
	brume.initial_velocity_max = 1.6
	brume.gravity = Vector3.ZERO
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1, 1, 1, 1))
	fondu.set_color(1, Color(1, 1, 1, 0))
	brume.color_ramp = fondu
	brume.visibility_range_end = DISTANCE_BRUME
	brume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return brume


static func _matiere(nom: String) -> Material:
	if _matieres.has(nom):
		return _matieres[nom]
	if nom == "brume":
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
		var pastille := StandardMaterial3D.new()
		pastille.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pastille.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pastille.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		pastille.vertex_color_use_as_albedo = true
		pastille.albedo_texture = texture
		_matieres[nom] = pastille
	else:
		var shader := Shader.new()
		shader.code = EAU if nom == "eau" else ECUME
		var matiere := ShaderMaterial.new()
		matiere.shader = shader
		_matieres[nom] = matiere
	return _matieres[nom]
