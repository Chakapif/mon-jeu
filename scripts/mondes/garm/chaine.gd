extends MultiMeshInstance3D
## =============================================================================
## chaine.gd — La chaîne de Garm, telle qu'on la voit
## =============================================================================
## Des maillons forgés (ceux de Gnipa) posés le long du tracé de la ficelle, un à plat, le
## suivant debout. Ce qui n'est pas tendu reste dans le puits de l'anneau, au milieu : elle en
## sort et y rentre. Le nœud se pose sur l'anneau.
##     chaine.suivre(ficelle, delta, collier)   à chaque image
##     chaine.tendre(true)             elle se raidit et se soulève
##     chaine.chauffer(0.7)            la partie libre rougit : elle va faucher

const FER := Color(0.21, 0.2, 0.2)
const BRAISE := Color("d8561c")
const TOUR_M := 0.24        # m : chaque tour se pose plus haut que le précédent
const MODELE := "res://assets/lieux/gnipa/maillon.glb"
const LONG_DU_MODELE := 3.23   # m, dans le sens de la chaîne
const MONTE_M := 5.0         # les derniers mètres montent au collier
const SERRE := 0.61         # d'un maillon à l'autre, en part de sa longueur

var maillon_m := 0.55       # sa longueur
var haut_m := 0.55
var long_m := 24.0

var _raide := 0.0
var _tendue := false
var _chaleur := 0.0
var _poussiere: CPUParticles3D


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var scene := (load(MODELE) as PackedScene).instantiate()
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color.WHITE
	fer.vertex_color_use_as_albedo = true
	fer.metallic = 0.75
	fer.roughness = 0.5
	material_override = fer
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	scene.free()
	multimesh.instance_count = ceili(long_m / (maillon_m * SERRE)) + 40
	multimesh.visible_instance_count = 0
	# La chaîne traverse toute l'arène : jamais coupée parce que son milieu est hors de vue.
	custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	_poussiere = _soulever_la_poussiere()


func tendre(oui: bool) -> void:
	_tendue = oui
	if not oui:
		_chaleur = 0.0


func chauffer(part: float) -> void:
	_chaleur = part


## [param collier] : où elle s'accroche à lui, dans le monde.
func suivre(ficelle: RefCounted, delta: float, collier: Vector3) -> void:
	_raide = move_toward(_raide, 1.0 if _tendue else 0.0, delta * 4.0)
	var pas := maillon_m * SERRE
	var taille := maillon_m / LONG_DU_MODELE
	var points: Array[Vector3] = ficelle.trace(pas)
	var enroulee: float = ficelle.enroulee()
	var nombre := mini(points.size(), multimesh.instance_count)
	var fini: float = float(nombre) * pas
	var ecart := collier - global_position - Vector3(ficelle.bout.x - global_position.x, 0.0, ficelle.bout.y - global_position.z)
	var places := PackedVector3Array()
	for i in nombre:
		var ici := points[i]
		var loin := i * pas
		var libre := clampf((loin - enroulee) / maxf(fini - enroulee, 0.1), 0.0, 1.0)
		# Molle, elle traîne au sol entre deux appuis ; raide, elle est à hauteur de genou.
		var creux := 1.0 - absf(libre * 2.0 - 1.0) if loin > enroulee else 0.0
		var y := lerpf(haut_m * (1.0 - 0.85 * creux), haut_m, _raide) + ici.y * TOUR_M
		if loin < 0.8 and enroulee > 0.0:
			y *= loin / 0.8  # elle sort du puits
		# Les derniers mètres montent jusqu'à son collier.
		var monte := smoothstep(minf(MONTE_M, fini - enroulee), 0.0, fini - pas - loin) if loin > enroulee else 0.0
		places.append(Vector3(ici.x - global_position.x + ecart.x * monte, lerpf(y, ecart.y, monte),
			ici.z - global_position.z + ecart.z * monte))
	multimesh.visible_instance_count = nombre
	for i in nombre:
		var sens := places[mini(i + 1, nombre - 1)] - places[maxi(i - 1, 0)]
		sens = Vector3.FORWARD if sens.length() < 0.01 else sens.normalized()
		var cote := sens.cross(Vector3.UP)
		cote = Vector3.RIGHT if cote.length() < 0.01 else cote.normalized()
		# Le maillon est long en X et mince en Y.
		var repere := Basis(sens, cote.cross(sens), cote)
		repere = repere * Basis(Vector3.RIGHT, PI / 2.0 if i % 2 == 0 else 0.0) * Basis.from_scale(Vector3.ONE * taille)
		multimesh.set_instance_transform(i, Transform3D(repere, places[i]))
		multimesh.set_instance_color(i, FER.lerp(BRAISE, _chaleur * 0.8) if i * pas > enroulee else FER)
	_poussiere.emitting = _chaleur > 0.05
	if _poussiere.emitting:
		var de: Vector2 = ficelle.depart()
		var bout: Vector2 = ficelle.bout
		_poussiere.global_position = Vector3((de.x + bout.x) / 2.0, global_position.y + 0.1, (de.y + bout.y) / 2.0)
		_poussiere.rotation.y = -(bout - de).angle()
		_poussiere.emission_box_extents = Vector3(de.distance_to(bout) / 2.0, 0.05, 0.15)


# Une ligne de poussière sous la chaîne qui se tend : on voit par où elle passera.
func _soulever_la_poussiere() -> CPUParticles3D:
	var grains := CPUParticles3D.new()
	grains.emitting = false
	grains.amount = 70
	grains.lifetime = 0.8
	grains.local_coords = false
	grains.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	grains.direction = Vector3.UP
	grains.spread = 35.0
	grains.initial_velocity_min = 0.6
	grains.initial_velocity_max = 1.8
	grains.gravity = Vector3(0.0, -2.0, 0.0)
	grains.scale_amount_min = 0.5
	grains.scale_amount_max = 1.2
	var carre := QuadMesh.new()
	carre.size = Vector2(0.6, 0.6)
	var fumee := StandardMaterial3D.new()
	fumee.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fumee.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fumee.albedo_texture = preload("res://assets/effets/particules/circle_05.png")
	fumee.albedo_color = Color(0.5, 0.48, 0.52, 0.35)
	carre.material = fumee
	grains.mesh = carre
	add_child(grains)
	return grains
