extends Node3D
## =============================================================================
## lac_de_lave.gd — La lave durcit sous les pas, et une boucle fait une île
## =============================================================================
## Un seul sol plat et solide porte tout le monde ; ce script dit qui a le droit
## d'y tenir debout. Chaque pas sur la lave pose une pierre, qui rougit puis fond
## au bout de « pierre_s ». La lave ne prend que celui qui ne bouge plus : si sa
## pierre fond sous lui, tombe est émis et le sol le laisse passer (remettre() le
## ramène).
##
## La trace des pas vit « trace_s », un peu plus que les pierres : au clavier, un
## tour complet prend presque 2,5 s. Dès qu'elle repasse à « tolerance_m »
## d'elle-même, tout l'intérieur devient une île pour « ile_s » secondes, dans un
## jet de vapeur. Polygones : Geometry2D de Godot.
##
## Une dalle ou une île ne garde pas de trace. Un saut coupe la boucle, et
## retomber fait une pierre plus large. Un nombre quelconque de joueurs : suivre().

## [param polygone] : le contour de l'île (x, z), dans le repère du lac.
signal boucle_fermee(joueur: Node3D, polygone: PackedVector2Array)
## La pierre a fondu sous ce joueur, ou il est sorti du lac.
signal tombe(joueur: Node3D)

const Calques := preload("res://scripts/calques.gd")
const PIERRES_MAX := 160
const FUMEE := preload("res://assets/effets/particules/smoke_04.png")
# L'image est grise sur fond noir : c'est sa clarté qui rend la vapeur visible. Elle
# s'efface de près, pour ne jamais cacher le héros.
const VAPEUR := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform sampler2D fumee : repeat_disable;
void vertex() {
	VERTEX *= length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	ALBEDO = vec3(0.78, 0.8, 0.84);
	ALPHA = texture(fumee, UV).r * COLOR.a * smoothstep(8.0, 20.0, -VERTEX.z);
}"
const NOIR := Color(0.07, 0.06, 0.07)
const ROUGE := Color(1.0, 0.22, 0.05)

const LAVE := "shader_type spatial;
render_mode unshaded;
varying vec3 monde;
void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = monde.xz * 0.35;
	float t = TIME * 0.25;
	p += vec2(sin(p.y * 1.7 + t), cos(p.x * 1.3 - t)) * 0.8;
	float a = sin(p.x * 1.9 + t * 1.7) * sin(p.y * 2.3 - t);
	float b = sin((p.x + p.y) * 3.1 - t * 2.0) * 0.5;
	float veine = smoothstep(0.0, 0.9, abs(a + b));
	ALBEDO = mix(vec3(1.0, 0.62, 0.12), vec3(0.72, 0.13, 0.02), veine);
}"


class Pierre:
	var centre: Vector2
	var rayon: float
	var nee: float


class Ile:
	var polygone: PackedVector2Array
	var nee: float
	var matiere: StandardMaterial3D
	var visuel: MeshInstance3D


class Trace:
	var points := PackedVector2Array()
	var dates := PackedFloat32Array()
	var pierre: Pierre
	var entree := 0.0   # depuis quand il est sur cette pierre
	var en_l_air := 0.0
	var porte := true


var reglages: Dictionary
var temps := 0.0
var dalles: Array = []         # [Vector2, rayon]
var pierres: Array[Pierre] = []
var iles: Array[Ile] = []
var plancher: StaticBody3D

## Ce qu'il restait à vivre au premier pas de la dernière boucle : à 0, trop lent.
var marge_s := 0.0
var _traces := {}              # joueur -> Trace
var _nuage: MultiMesh
var _vapeur: CPUParticles3D
var _roche: StandardMaterial3D
var _visuels_dalles: Array = []


func preparer(valeurs: Dictionary) -> void:
	reglages = valeurs
	_creer_decor()
	changer_dalles(reglages["dalles"])


## D'autres dalles à la place de celles d'avant : [[x, z, rayon], ...].
func changer_dalles(liste: Array) -> void:
	for visuel in _visuels_dalles:
		visuel.queue_free()
	_visuels_dalles.clear()
	dalles.clear()
	for d in liste:
		dalles.append([Vector2(d[0], d[1]), float(d[2])])
		_visuels_dalles.append(_disque(Vector2(d[0], d[1]), d[2], 0.03, 0.4, _roche, 10))


func suivre(joueur: Node3D) -> void:
	_traces[joueur] = Trace.new()


func oublier(joueur: Node3D) -> void:
	if is_instance_valid(joueur):
		joueur.remove_collision_exception_with(plancher)
	_traces.erase(joueur)


## Après une chute ou un déplacement : le sol le porte à nouveau, trace vide. Sur
## la lave, il repart sur une pierre toute neuve.
func remettre(joueur: Node3D) -> void:
	oublier(joueur)
	suivre(joueur)
	var ici := a_plat(joueur)
	if not est_solide(ici):
		_marcher_sur(_traces[joueur], poser_pierre(ici, float(reglages["pierre_large_m"]) / 2.0))


func a_plat(noeud: Node3D) -> Vector2:
	var p := to_local(noeud.global_position)
	return Vector2(p.x, p.z)


## Vrai sur une dalle, sur la rive ou sur une île.
func est_solide(ici: Vector2) -> bool:
	if ici.length() >= float(reglages["rayon_m"]):
		return true
	for d in dalles:
		if ici.distance_to(d[0]) <= d[1]:
			return true
	return ile_sous(ici) != null


func ile_sous(ici: Vector2) -> Ile:
	for ile in iles:
		if Geometry2D.is_point_in_polygon(ici, ile.polygone):
			return ile
	return null


## La pierre la plus neuve sous ce point, ou null.
func pierre_sous(ici: Vector2) -> Pierre:
	for i in range(pierres.size() - 1, -1, -1):
		if ici.distance_to(pierres[i].centre) <= pierres[i].rayon:
			return pierres[i]
	return null


func poser_pierre(ici: Vector2, rayon: float) -> Pierre:
	var p := Pierre.new()
	p.centre = ici
	p.rayon = rayon
	p.nee = temps
	pierres.append(p)
	if pierres.size() > PIERRES_MAX:
		pierres.pop_front()
	return p


## Les derniers pas de ce joueur, ceux qui peuvent encore fermer une boucle.
func trace(joueur: Node3D) -> PackedVector2Array:
	return _traces[joueur].points if _traces.has(joueur) else PackedVector2Array()


func avancer(delta: float) -> void:
	temps += delta
	var duree := float(reglages["pierre_s"])
	while not pierres.is_empty() and temps - pierres[0].nee >= duree:
		pierres.pop_front()
	for ile in iles.duplicate():
		if temps - ile.nee >= float(reglages["ile_s"]):
			ile.visuel.queue_free()
			iles.erase(ile)
	for joueur in _traces.keys():
		if is_instance_valid(joueur):
			_suivre_les_pas(joueur, _traces[joueur], delta)
		else:
			_traces.erase(joueur)


func _suivre_les_pas(joueur: Node3D, t: Trace, delta: float) -> void:
	if not t.porte:
		return
	var ici := a_plat(joueur)
	if to_local(joueur.global_position).y < -2.0:
		_laisser_tomber(joueur, t)
		return
	_vieillir(t)
	if not joueur.is_on_floor():
		t.en_l_air += delta
		return
	var retombe := t.en_l_air > float(reglages["saut_min_s"])
	t.en_l_air = 0.0
	if est_solide(ici):
		t.pierre = null
		_couper(t)
		return
	var dessous := pierre_sous(ici)
	if retombe:
		dessous = poser_pierre(ici, float(reglages["pierre_large_m"]) / 2.0)
	elif dessous == null:
		# Sa pierre vient-elle de fondre sous lui, ou a-t-il avancé ?
		if t.pierre != null and ici.distance_to(t.pierre.centre) <= t.pierre.rayon \
				and temps - t.entree >= float(reglages["repos_mortel_s"]):
			_laisser_tomber(joueur, t)
			return
		dessous = poser_pierre(ici, float(reglages["pierre_m"]) / 2.0)
	if dessous != t.pierre:
		_marcher_sur(t, dessous)
	_tracer(joueur, t, ici)


func _marcher_sur(t: Trace, pierre: Pierre) -> void:
	t.pierre = pierre
	t.entree = temps


func _laisser_tomber(joueur: Node3D, t: Trace) -> void:
	t.porte = false
	_couper(t)
	joueur.add_collision_exception_with(plancher)
	tombe.emit(joueur)


# --- La boucle ----------------------------------------------------------------

func _couper(t: Trace) -> void:
	t.points.clear()
	t.dates.clear()


func _vieillir(t: Trace) -> void:
	var perdus := 0
	while perdus < t.dates.size() and temps - t.dates[perdus] >= float(reglages["trace_s"]):
		perdus += 1
	if perdus > 0:
		t.points = t.points.slice(perdus)
		t.dates = t.dates.slice(perdus)


func _tracer(joueur: Node3D, t: Trace, ici: Vector2) -> void:
	var tolerance := float(reglages["tolerance_m"])
	if not t.points.is_empty():
		var pas := ici.distance_to(t.points[-1])
		if pas < float(reglages["pas_m"]):
			return
		if pas > tolerance:  # un saut : la trace a un trou
			_couper(t)
	t.points.append(ici)
	t.dates.append(temps)
	var boucle := chercher_boucle(t.points, tolerance,
		float(reglages["tour_min_m"]), float(reglages["aire_min_m2"]))
	if boucle.is_empty():
		return
	marge_s = float(reglages["trace_s"]) - (temps - t.dates[t.dates.size() - boucle.size()])
	_couper(t)
	fermer(joueur, boucle)


## La boucle que le dernier point de [param points] vient de fermer, ou un
## tableau vide. Elle ferme si elle repasse à [param tolerance] d'un ancien pas.
static func chercher_boucle(points: PackedVector2Array, tolerance: float,
		tour_min: float, aire_min: float) -> PackedVector2Array:
	var fin := points.size() - 1
	var chemin := 0.0
	var debut := -1
	for i in range(fin - 1, -1, -1):
		chemin += points[i].distance_to(points[i + 1])
		if chemin >= tour_min and points[i].distance_to(points[fin]) <= tolerance:
			debut = i  # on garde la plus ancienne : la plus grande boucle
	if debut < 0:
		return PackedVector2Array()
	var boucle := points.slice(debut)
	return boucle if aire(boucle) >= aire_min else PackedVector2Array()


static func aire(polygone: PackedVector2Array) -> float:
	var somme := 0.0
	for i in polygone.size():
		somme += polygone[i].cross(polygone[(i + 1) % polygone.size()])
	return absf(somme) / 2.0


## Durcit l'intérieur de [param boucle], pierres du bord comprises.
func fermer(joueur: Node3D, boucle: PackedVector2Array) -> void:
	var meilleur := PackedVector2Array()
	# Geometry2D compte pour un trou un contour qui tourne dans l'autre sens.
	if Geometry2D.is_polygon_clockwise(boucle):
		boucle = boucle.duplicate()
		boucle.reverse()
	# Élargir d'une demi-pierre répare aussi une boucle qui se croise.
	for polygone in Geometry2D.offset_polygon(boucle, float(reglages["pierre_m"]) / 2.0,
			Geometry2D.JOIN_ROUND):
		if not Geometry2D.is_polygon_clockwise(polygone) and aire(polygone) > aire(meilleur):
			meilleur = polygone
	if meilleur.is_empty():
		return
	var ile := Ile.new()
	ile.polygone = meilleur
	ile.nee = temps
	_dessiner_ile(ile)
	iles.append(ile)
	_cracher_la_vapeur(meilleur)
	boucle_fermee.emit(joueur, meilleur)


# --- Ce qu'on voit ------------------------------------------------------------

func _process(_delta: float) -> void:
	if _nuage == null:
		return
	var duree := float(reglages["pierre_s"])
	_nuage.visible_instance_count = pierres.size()
	for i in pierres.size():
		var p := pierres[i]
		var age := (temps - p.nee) / duree
		var enfonce := -0.12 * smoothstep(0.9, 1.0, age)
		_nuage.set_instance_transform(i, Transform3D(
			Basis.from_scale(Vector3(p.rayon, 1.0, p.rayon)).rotated(Vector3.UP, p.nee * 7.0),
			Vector3(p.centre.x, enfonce, p.centre.y)))
		_nuage.set_instance_color(i, NOIR.lerp(ROUGE, smoothstep(float(reglages["rougit_a"]), 1.0, age)))
	for ile in iles:
		var reste := float(reglages["ile_s"]) - (temps - ile.nee)
		ile.matiere.albedo_color = NOIR.lerp(ROUGE,
			1.0 - clampf(reste / float(reglages["ile_rougit_s"]), 0.0, 1.0))


func _dessiner_ile(ile: Ile) -> void:
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	for p in ile.polygone:
		sommets.append(Vector3(p.x, 0.02, p.y))
		normales.append(Vector3.UP)
	var tableau := []
	tableau.resize(Mesh.ARRAY_MAX)
	tableau[Mesh.ARRAY_VERTEX] = sommets
	tableau[Mesh.ARRAY_NORMAL] = normales
	tableau[Mesh.ARRAY_INDEX] = Geometry2D.triangulate_polygon(ile.polygone)
	var maillage := ArrayMesh.new()
	if not tableau[Mesh.ARRAY_INDEX].is_empty():
		maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableau)
	ile.matiere = StandardMaterial3D.new()
	ile.matiere.albedo_color = NOIR
	ile.matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	ile.visuel = MeshInstance3D.new()
	ile.visuel.mesh = maillage
	ile.visuel.material_override = ile.matiere
	add_child(ile.visuel)


func _cracher_la_vapeur(polygone: PackedVector2Array) -> void:
	var boite := Rect2(polygone[0], Vector2.ZERO)
	for p in polygone:
		boite = boite.expand(p)
	var centre := boite.get_center()
	_vapeur.position = Vector3(centre.x, 0.2, centre.y)
	_vapeur.emission_box_extents = Vector3(boite.size.x * 0.35, 0.1, boite.size.y * 0.35)
	_vapeur.restart()


func _creer_decor() -> void:
	var rayon := float(reglages["rayon_m"])
	var bord := rayon + float(reglages["rive_m"])
	plancher = StaticBody3D.new()
	plancher.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = bord
	cylindre.height = 1.0
	forme.shape = cylindre
	forme.position.y = -0.5
	plancher.add_child(forme)
	add_child(plancher)

	var lave := ShaderMaterial.new()
	lave.shader = Shader.new()
	lave.shader.code = LAVE
	_disque(Vector2.ZERO, rayon + 0.5, -0.09, 0.02, lave, 64)
	_roche = StandardMaterial3D.new()
	_roche.albedo_color = Color(0.32, 0.28, 0.27)
	var rive := TorusMesh.new()
	rive.inner_radius = rayon
	rive.outer_radius = bord
	rive.rings = 48
	rive.ring_segments = 6
	rive.material = _roche
	var anneau := MeshInstance3D.new()
	anneau.mesh = rive
	anneau.scale.y = 0.1
	anneau.position.y = -0.1
	add_child(anneau)

	var pierre := CylinderMesh.new()
	pierre.top_radius = 1.0
	pierre.bottom_radius = 1.05
	pierre.height = 0.16
	pierre.radial_segments = 9
	pierre.rings = 0
	var croute := StandardMaterial3D.new()
	croute.vertex_color_use_as_albedo = true
	croute.roughness = 0.9
	pierre.material = croute
	_nuage = MultiMesh.new()
	_nuage.transform_format = MultiMesh.TRANSFORM_3D
	_nuage.use_colors = true
	_nuage.mesh = pierre
	_nuage.instance_count = PIERRES_MAX
	_nuage.visible_instance_count = 0
	var pas := MultiMeshInstance3D.new()
	pas.multimesh = _nuage
	pas.position.y = -0.08
	# Les places changent à chaque image, et la boîte englobante avec elles.
	pas.custom_aabb = AABB(Vector3(-bord, -1.0, -bord), Vector3(bord * 2.0, 2.0, bord * 2.0))
	pas.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(pas)
	_creer_vapeur()


func _disque(centre: Vector2, rayon: float, haut: float, epaisseur: float,
		matiere: Material, cotes: int) -> MeshInstance3D:
	var cylindre := CylinderMesh.new()
	cylindre.top_radius = rayon
	cylindre.bottom_radius = rayon
	cylindre.height = epaisseur
	cylindre.radial_segments = cotes
	cylindre.rings = 0
	cylindre.material = matiere
	var visuel := MeshInstance3D.new()
	visuel.mesh = cylindre
	visuel.position = Vector3(centre.x, haut - epaisseur / 2.0, centre.y)
	add_child(visuel)
	return visuel


func _creer_vapeur() -> void:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2(3.0, 3.0)
	var gris := ShaderMaterial.new()
	gris.shader = Shader.new()
	gris.shader.code = VAPEUR
	gris.set_shader_parameter("fumee", FUMEE)
	bouffee.material = gris
	_vapeur = CPUParticles3D.new()
	_vapeur.mesh = bouffee
	_vapeur.emitting = false
	_vapeur.one_shot = true
	_vapeur.amount = 45
	_vapeur.lifetime = 2.2
	_vapeur.explosiveness = 0.8
	_vapeur.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vapeur.direction = Vector3.UP
	_vapeur.spread = 9.0
	_vapeur.initial_velocity_min = 7.0
	_vapeur.initial_velocity_max = 17.0
	_vapeur.damping_min = 3.0
	_vapeur.damping_max = 6.0
	_vapeur.gravity = Vector3.ZERO
	_vapeur.scale_amount_min = 0.7
	_vapeur.scale_amount_max = 1.8
	var fondu := Gradient.new()
	fondu.set_color(0, Color(1.0, 1.0, 1.0, 0.4))
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	_vapeur.color_ramp = fondu
	_vapeur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_vapeur)
