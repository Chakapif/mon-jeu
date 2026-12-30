class_name EclatsElement
extends MultiMeshInstance3D
## =============================================================================
## eclats_element.gd — Des éclats de la matière d'un esprit
## =============================================================================
## Plumes, glaçons, braises, mottes de sable, roche vitrifiée ; « neant » : la roche noire de
## la dalle. Tous différents, et peints comme ce que chaque esprit a laissé sur son arche ;
## sauf « eau_noire », des gouttes.
##     EclatsElement.flotter(parent, "eau", milieu, 5.0)      ils tournent lentement, sans fin
##     EclatsElement.jaillir(parent, "feu", centre, 3.0)      ils partent, s'arrêtent en l'air, s'effacent
##     EclatsElement.tourner(parent, "air", 1.2, 14, 1.0)     ils tournent autour du parent, sans fin
##     eclats.avaler(foyer, part)                      un point les attire, un par un
## Aucun dégât. Réglages : « eclats » de ossature.json ; couleurs : « arches » de decor.json.

const Roche := preload("res://scripts/effets_zone/roche.gd")
const DEPOT := preload("res://scripts/boss_final/decor/arche_depot.gdshader")
const BRUIT := preload("res://assets/boss_final/neant/bruit.png")
const GENRES := {"air": 0, "eau": 1, "feu": 2, "terre": 3, "foudre": 4, "neant": 4}  # comme dans arche_depot.gdshader
const SANS_FIN := INF
enum Allure { JAILLIT, TOURNE }

static var _formes := {}
static var _matieres := {}

var _allure := Allure.JAILLIT
var _vie_s := SANS_FIN
var _age := 0.0
var _places := PackedVector3Array()   # où il va
var _axes := PackedVector3Array()
var _tailles := PackedVector3Array()
var _bases: Array[Basis] = []
var _tirages := PackedFloat32Array()
var _foyer := Vector3.ZERO
var _avale := 0.0


## Ils flottent autour de [param milieu] (dans le repère du parent), à moins de [param rayon]
## m. Des particules de Godot : elles sont là tout le combat, et ne coûtent presque rien.
static func flotter(parent: Node3D, element: String, milieu: Vector3, rayon: float) -> void:
	var r: Dictionary = reglages(element)
	for forme in 2:
		var nuee := CPUParticles3D.new()
		nuee.name = "Eclats%d" % forme
		nuee.mesh = _forme(element, forme)
		nuee.material_override = matiere(element)
		nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		@warning_ignore("integer_division")
		nuee.amount = maxi(int(r["flottants"]) / 2, 1)
		nuee.lifetime = 9.0
		nuee.preprocess = 9.0
		nuee.local_coords = true  # le secteur s'ouvre en grandissant : ils le suivent
		nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		nuee.emission_sphere_radius = rayon
		nuee.direction = Vector3.UP
		nuee.spread = 180.0
		nuee.gravity = Vector3.ZERO
		nuee.initial_velocity_min = 0.1
		nuee.initial_velocity_max = 0.45
		nuee.particle_flag_rotate_y = true
		nuee.angle_max = 360.0
		nuee.angular_velocity_min = -35.0
		nuee.angular_velocity_max = 35.0
		nuee.scale_amount_min = r["taille_m"][0]
		nuee.scale_amount_max = r["taille_m"][1]
		nuee.scale_amount_curve = Curve.new()
		for point: Vector2 in [Vector2(0.0, 0.0), Vector2(0.15, 1.0), Vector2(0.85, 1.0), Vector2(1.0, 0.0)]:
			nuee.scale_amount_curve.add_point(point)
		nuee.color_initial_ramp = Gradient.new()  # rouge : son hasard, comme sur les arches
		nuee.color_initial_ramp.colors = PackedColorArray([Color(0, 1, 1), Color.WHITE])
		parent.add_child(nuee)
		nuee.position = milieu
		nuee.rotation = Vector3(0.6 - forme * 1.3, 0.0, 0.5)  # penchés chacun de leur côté


## Ils jaillissent de [param centre] (dans le monde) jusqu'à [param portee] m, du côté de
## [param vers] s'il est donné, et s'effacent au bout de [param vie_s] secondes.
static func jaillir(parent: Node3D, element: String, centre: Vector3, portee: float, vie_s := 1.1,
		nombre := 0, vers := Vector3.ZERO, taille := 1.0) -> EclatsElement:
	var r: Dictionary = reglages(element)
	var eclats := EclatsElement.new()
	eclats._vie_s = vie_s
	eclats._semer(element, nombre if nombre > 0 else int(r["jaillissants"]), Vector2(r["taille_m"][0], r["taille_m"][1]) * taille)
	for i in eclats._places.size():
		eclats._places[i] = (_au_hasard() + vers * 0.8).normalized() * portee * randf_range(0.35, 1.0)
	parent.add_child(eclats)
	eclats.global_position = centre
	return eclats


## Ils tournent autour de [param parent], à [param rayon] m environ, et le suivent.
static func tourner(parent: Node3D, element: String, rayon: float, nombre: int, taille: float) -> void:
	var r: Dictionary = reglages(element)
	var eclats := EclatsElement.new()
	eclats._allure = Allure.TOURNE
	eclats._semer(element, nombre, Vector2(r["taille_m"][0], r["taille_m"][1]) * taille)
	for i in nombre:
		eclats._places[i] = _au_hasard() * rayon * randf_range(0.6, 1.3)
	parent.add_child(eclats)


## [param foyer], dans le monde, les attire ; à [param part] = 1, il n'en reste aucun.
func avaler(foyer: Vector3, part: float) -> void:
	_foyer = to_local(foyer)
	_avale = part


static func reglages(element: String) -> Dictionary:
	var tous: Dictionary = ReglagesBossFinal.lire("ossature")["eclats"]
	return (tous["commun"] as Dictionary).merged(tous.get(element, {}), true)


func _semer(element: String, nombre: int, tailles: Vector2) -> void:
	name = "Eclats_" + element
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_colors = true
	semis.mesh = _forme(element, randi() % Roche.FORMES)
	semis.instance_count = nombre
	for i in nombre:
		semis.set_instance_color(i, Color(randf(), 1.0, 1.0))  # rouge : son hasard, comme sur les arches
		semis.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
		_axes.append(_au_hasard())
		_tirages.append(randf())
		var taille := lerpf(tailles.x, tailles.y, randf() * randf())
		_tailles.append(Vector3(randf_range(0.7, 1.3), 1.0, randf_range(0.7, 1.3)) * taille)
		_bases.append(Basis(_au_hasard(), randf() * TAU))
	_places.resize(nombre)
	multimesh = semis
	material_override = matiere(element)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # ils bougent à chaque image, pas à chaque pas


func _process(delta: float) -> void:
	_age += delta
	if _age > _vie_s:
		queue_free()
		return
	if not is_visible_in_tree():
		return
	for i in _places.size():
		multimesh.set_instance_transform(i, _place_de(i))


func _place_de(i: int) -> Transform3D:
	var h := _tirages[i]
	var ici := _places[i]
	var tour := _bases[i]
	var taille := smoothstep(0.0, 0.12, _age)
	match _allure:
		Allure.JAILLIT:
			var loin := 1.0 - exp(-_age * lerpf(2.5, 4.5, h))
			ici *= loin
			tour = tour.rotated(_axes[i], loin * lerpf(3.0, 9.0, h) + _age * 0.4)
			if _vie_s < SANS_FIN:
				taille *= 1.0 - smoothstep(0.55, 1.0, _age / _vie_s)
		Allure.TOURNE:
			ici = ici.rotated(Vector3.UP, _age * lerpf(3.0, 6.0, h))
			tour = tour.rotated(_axes[i], _age * lerpf(2.0, 5.0, h))
	if _avale > 0.0:
		var pris := smoothstep(0.0, 1.0, (_avale - fposmod(h * 7.7, 1.0) * 0.6) / 0.4)
		ici = _foyer + (ici - _foyer).rotated(Vector3.UP, pris * pris * 3.5) * (1.0 - pris)
		taille *= 1.0 - smoothstep(0.7, 1.0, pris)
	return Transform3D(tour * Basis.from_scale(_tailles[i] * maxf(taille, 0.001)), ici)


static func _au_hasard() -> Vector3:
	return Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()


# --- Leur matière et leurs formes -------------------------------------------------------

## La peinture des arches (arche_depot.gdshader), aux couleurs de cet esprit.
static func matiere(element: String) -> Material:
	if element == "eau_noire":
		return _goutte()
	if not _matieres.has(element):
		var r := reglages(element)
		var arches: Dictionary = ReglagesBossFinal.lire("decor")["arches"]
		var teintes: Dictionary = arches.get(element, r)
		var peinture := ShaderMaterial.new()
		peinture.shader = DEPOT
		peinture.set_shader_parameter("genre", GENRES[element])
		peinture.set_shader_parameter("bruit", BRUIT)
		peinture.set_shader_parameter("couleur", Color(teintes["couleur"]))
		peinture.set_shader_parameter("bout", Color(teintes["bout"]))
		peinture.set_shader_parameter("veille", Color(arches["veille"]) * float(r["veille"]))
		peinture.set_shader_parameter("eveil", r["eveil"])
		_matieres[element] = peinture
	return _matieres[element]


# De l'eau noire et lisse : seul son bord prend la lumière.
static func _goutte() -> Material:
	if not _matieres.has("eau_noire"):
		var r := reglages("eau_noire")
		var eau := StandardMaterial3D.new()
		eau.albedo_color = Color(r["couleur"])
		eau.roughness = 0.06
		eau.metallic_specular = 0.9
		eau.rim_enabled = true
		eau.rim_tint = 0.0
		eau.emission_enabled = true
		eau.emission = Color(r["bout"]) * float(r["veille"])
		_matieres["eau_noire"] = eau
	return _matieres["eau_noire"]


# Longue de 1 le long de +Y, centrée. Vert : 0 au pied, 1 au bout.
static func _forme(element: String, graine: int) -> ArrayMesh:
	var cle := "%s %d" % [element, graine]
	if not _formes.has(cle):
		match element:
			"air":
				_formes[cle] = _plume()
			"eau":
				_formes[cle] = _peindre(Roche.pic(graine, 0), Vector3(1.6, 1.0, 1.6), 0.3)
			"eau_noire":
				_formes[cle] = _perle()
			"foudre":
				_formes[cle] = _peindre(Roche.pic(graine, 1), Vector3(1.9, 1.0, 1.3), 0.3)
			"feu":
				_formes[cle] = _peindre(Roche.bloc(graine), Vector3(1.0, 0.9, 1.0), 0.0)
			"terre":
				_formes[cle] = _peindre(Roche.bloc(graine), Vector3(1.0, 0.6, 0.8), 0.0)
			_:
				_formes[cle] = _peindre(Roche.bloc(graine), Vector3(0.9, 1.1, 0.35), 0.0)
	return _formes[cle]


static func _peindre(modele: ArrayMesh, etire: Vector3, milieu: float) -> ArrayMesh:
	var maille := modele.surface_get_arrays(0)
	var points: PackedVector3Array = maille[Mesh.ARRAY_VERTEX]
	var boite := modele.get_aabb()
	var couleurs := PackedColorArray()
	for i in points.size():
		couleurs.append(Color(1.0, clampf((points[i].y - boite.position.y) / boite.size.y, 0.0, 1.0), 0.0))
		points[i] = (points[i] - Vector3.UP * milieu) * etire
	maille[Mesh.ARRAY_VERTEX] = points
	maille[Mesh.ARRAY_COLOR] = couleurs
	maille[Mesh.ARRAY_CUSTOM0] = null
	var peinte := ArrayMesh.new()
	peinte.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, maille)
	return peinte


# Une goutte étirée.
static func _perle() -> ArrayMesh:
	var boule := SphereMesh.new()
	boule.radius = 0.27
	boule.height = 1.0
	boule.radial_segments = 10
	boule.rings = 6
	var perle := ArrayMesh.new()
	perle.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, boule.get_mesh_arrays())
	return perle


# Une plume courbe, comme celles de l'arche du vent (outils/neant/depots.py).
static func _plume() -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	const TRANCHES := 9
	for i in TRANCHES + 1:
		var t := float(i) / TRANCHES
		var demi := 0.012 if t < 0.12 else 0.12 * minf(1.0, (t - 0.08) * 3.4) * (1.0 - pow(maxf(0.0, t - 0.55), 2.0) * 4.6)
		for cote in 3:
			var k := cote - 1.0
			outil.set_color(Color(1.0, t, 0.0))
			outil.set_uv(Vector2(cote * 0.5, t))
			outil.set_normal(Vector3(0.0, -0.3, 1.0).normalized())
			outil.add_vertex(Vector3(k * maxf(demi, 0.006) * (1.0 if k < 0.0 else 0.72) + 0.16 * t * t, t - 0.5, 0.1 * t * t - absf(k) * 0.12 * demi))
	for i in TRANCHES:
		for k in 2:
			var a := i * 3 + k
			for rang: int in [a, a + 1, a + 4, a, a + 4, a + 3]:
				outil.add_index(rang)
	return outil.commit()
