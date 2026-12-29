extends RefCounted
## =============================================================================
## nuees.gd — Des centaines de grains en un seul dessin (MultiMesh)
## =============================================================================
## Feu, fumée, étincelles, pierres, pics : on donne à chaque grain son départ, sa vitesse,
## sa naissance et sa durée ; la carte graphique fait le reste (nuee.gdshaderinc). Rien à
## déplacer ensuite, à part « temps ». grain() ne touche pas à la scène : il peut remplir
## son tableau dans un fil.

const FEU := preload("res://scripts/effets_dragons/feu.gdshader")
const FLAMMES := preload("res://scripts/effets_dragons/flammes.gdshader")
const FLAMMES_DECOUPEES := preload("res://scripts/effets_dragons/flammes_decoupees.gdshader")
const FUMEE := preload("res://scripts/effets_dragons/fumee.gdshader")
const VAPEUR := preload("res://scripts/effets_dragons/vapeur.gdshader")
const ETINCELLES := preload("res://scripts/effets_dragons/etincelles.gdshader")
const PIERRES := preload("res://scripts/effets_dragons/pierres.gdshader")
const PIQUES := preload("res://scripts/effets_dragons/piques.gdshader")
const PLANCHE_FEU := preload("res://assets/effets/unity_labs/explosion_5x5.webp")
const PLANCHE_FLAMMES := preload("res://assets/effets/unity_labs/flamme_16x4.webp")
const PLANCHE_FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const ROCHE := preload("res://assets/matieres/roche.webp")
const TERRE := preload("res://assets/matieres/terre.webp")
const EffetsDragons := preload("res://scripts/effets_dragons/effets_dragons.gd")
const PAR_GRAIN := 16
const JET := 0.07           # « etire » d'un feu craché : des traînées qui se rejoignent, pas des boules
const PLEIN_JOUR := 1.2     # le soleil des cartes, quand rien ne l'assombrit
const NUIT_NOIRE := 0.28
const TOUJOURS := 100000.0  # secondes : jusqu'à ce qu'on l'éteigne

static var _carre: QuadMesh
static var _rond: ArrayMesh
static var _flamme: ArrayMesh
static var _cailloux := {}
static var _soleil: DirectionalLight3D


## Ajoute un grain. [param z] : chute (m/s²), frein, tour (rad/s, ou angle d'un pic).
static func grain(grains: PackedFloat32Array, depart: Vector3, vitesse: Vector3, naissance: float,
		duree: float, taille: float, z := Vector3.ZERO, tirage := 0.0, gonfle := 0.0, retard := 0.0, etire := 1.0) -> void:
	grains.append_array([vitesse.x, naissance, z.x, depart.x, vitesse.y, duree, z.y, depart.y,
		vitesse.z, taille, z.z, depart.z, tirage, gonfle, retard, etire])


static func nuee(parent: Node3D, shader: Shader, forme: Mesh, grains: PackedFloat32Array, reglages := {}) -> MultiMeshInstance3D:
	if shader == FLAMMES and EffetsDragons.legeres():
		shader = FLAMMES_DECOUPEES
		var regle: Dictionary = EffetsDragons.reglages()["flammes_legeres"]
		reglages = reglages.merged({"seuil": regle["seuil"], "garde_loin": regle["garde_loin"],
			"loin_m": Vector2(regle["loin_m"][0], regle["loin_m"][1])})
	var nuage := MultiMesh.new()
	nuage.transform_format = MultiMesh.TRANSFORM_3D
	nuage.use_custom_data = true
	nuage.mesh = rond() if shader == FUMEE else flamme() if shader in [FLAMMES, FLAMMES_DECOUPEES] else forme
	nuage.instance_count = grains.size() / PAR_GRAIN
	if not grains.is_empty():
		nuage.buffer = grains
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = nuage
	noeud.material_override = matiere(shader, reglages)
	if shader == FUMEE or shader == VAPEUR:
		noeud.material_override.set_shader_parameter("jour", jour(parent))
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3(-40, -8, -40), Vector3(80, 30, 80))
	parent.add_child(noeud)
	return noeud


## La clarté du moment, de NUIT_NOIRE à 1. La fumée ne reçoit pas la lumière : sans cela, la
## poussière luit la nuit.
static func jour(noeud: Node) -> float:
	if not is_instance_valid(_soleil) or not _soleil.is_inside_tree():
		_soleil = null
		var carte := noeud.get_tree().current_scene if noeud.is_inside_tree() else null
		if carte != null:
			for lampe: DirectionalLight3D in carte.find_children("*", "DirectionalLight3D", true, false):
				_soleil = lampe
				break
	return 1.0 if _soleil == null else clampf(_soleil.light_energy / PLEIN_JOUR, NUIT_NOIRE, 1.0)


static func matiere(shader: Shader, reglages := {}) -> ShaderMaterial:
	var nouvelle := ShaderMaterial.new()
	nouvelle.shader = shader
	nouvelle.set_shader_parameter("bruit", BRUIT)
	match shader:
		FEU: nouvelle.set_shader_parameter("planche", PLANCHE_FEU)
		FLAMMES, FLAMMES_DECOUPEES: nouvelle.set_shader_parameter("planche", PLANCHE_FLAMMES)
		FUMEE: nouvelle.set_shader_parameter("planche", PLANCHE_FUMEE)
		PIERRES, PIQUES: nouvelle.set_shader_parameter("matiere", ROCHE)
	for nom: String in reglages:
		nouvelle.set_shader_parameter(nom, reglages[nom])
	return nouvelle


static func carre() -> QuadMesh:
	if _carre == null:
		_carre = QuadMesh.new()
	return _carre


## Le carré sans ses coins, toujours vides : la carte graphique a moins à peindre.
static func rond() -> ArrayMesh:
	if _rond == null:
		var tour := PackedVector2Array()
		for k in 8:
			tour.append(Vector2.from_angle((k + 0.5) * TAU / 8.0) * 0.5 / cos(PI / 8.0))
		_rond = _a_plat(tour)
	return _rond


## La part de la planche où une flamme passe, pour la même raison.
static func flamme() -> ArrayMesh:
	if _flamme == null:
		_flamme = _a_plat(PackedVector2Array([Vector2(-0.38, -0.47), Vector2(0.38, -0.47), Vector2(0.38, 0.4), Vector2(-0.38, 0.4)]))
	return _flamme


# Une forme pleine, posée sur l'image comme sur un carré d'un mètre.
static func _a_plat(tour: PackedVector2Array) -> ArrayMesh:
	var sommets := PackedVector3Array()
	var places := PackedVector2Array()
	for p in tour:
		sommets.append(Vector3(p.x, p.y, 0.0))
		places.append(Vector2(p.x + 0.5, 0.5 - p.y))
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_TEX_UV] = places
	tableaux[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(tour)
	var forme := ArrayMesh.new()
	forme.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	return forme


## Une pierre anguleuse de 1 m : une boîte aux coins tirés au hasard, à facettes.
static func caillou(graine := 1) -> ArrayMesh:
	if _cailloux.has(graine):
		return _cailloux[graine]
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine * 131
	var points := PackedVector3Array()
	for i in 14:
		var haut := 1.0 - 2.0 * (i + 0.5) / 14.0
		var tour := i * 2.39996 + hasard.randf() * 0.7
		var large := sqrt(1.0 - haut * haut)
		points.append(Vector3(cos(tour) * large, haut * 0.7, sin(tour) * large) * hasard.randf_range(0.36, 0.56))
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	for face in _enveloppe(points):
		for i: int in face:
			outil.add_vertex(points[i])
	outil.generate_normals()
	_cailloux[graine] = outil.commit()
	return _cailloux[graine]


# Les faces de l'enveloppe convexe : trois points dont tous les autres sont du même côté.
static func _enveloppe(points: PackedVector3Array) -> Array:
	var faces := []
	for a in points.size():
		for b in range(a + 1, points.size()):
			for c in range(b + 1, points.size()):
				var plan := Plane(points[a], points[b], points[c])
				var devant := 0
				var derriere := 0
				for i in points.size():
					if i != a and i != b and i != c:
						if plan.distance_to(points[i]) > 0.0: devant += 1
						else: derriere += 1
				if devant == 0:
					faces.append([a, b, c])
				elif derriere == 0:
					faces.append([a, c, b])
	return faces
