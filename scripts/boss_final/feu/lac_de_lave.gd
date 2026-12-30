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

const Formes := preload("res://scripts/boss_final/monde/formes_roche.gd")
const Bruit := preload("res://scripts/boss_final/monde/bruit_de_monde.gd")
const LAVE := preload("res://scripts/boss_final/feu/lave.gdshader")
const ROCHE := preload("res://scripts/boss_final/monde/roche.gdshader")
const DECOR := "res://assets/boss_final/monde/"
const PAROIS := preload("res://assets/boss_final/monde/parois.glb")
## Hauteur de la surface de la lave, juste sous les pieds.
const SURFACE := -0.09
const FIGE_S := 3.0


class Pierre:
	var centre: Vector2
	var rayon: float
	var nee: float


class Ile:
	var polygone: PackedVector2Array
	var nee: float
	var matiere: ShaderMaterial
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
var _roche: ShaderMaterial
var _lave: ShaderMaterial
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
		# Tout le lac d'un coup, à la fin du combat : c'est la lave elle-même qui se fige.
		if float(d[2]) >= float(reglages["rayon_m"]):
			figer(FIGE_S)
		else:
			_visuels_dalles.append(_poser_une_dalle(Vector2(d[0], d[1]), float(d[2])))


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
		# Le rouge est l'ombre des creux, le vert la chaleur (roche.gdshader).
		_nuage.set_instance_color(i, Color(1.0, smoothstep(float(reglages["rougit_a"]), 1.0, age), 0.0))
	for ile in iles:
		var reste := float(reglages["ile_s"]) - (temps - ile.nee)
		ile.matiere.set_shader_parameter("chaleur",
			1.0 - clampf(reste / float(reglages["ile_rougit_s"]), 0.0, 1.0))


func _dessiner_ile(ile: Ile) -> void:
	ile.matiere = _roche.duplicate()
	ile.visuel = MeshInstance3D.new()
	ile.visuel.mesh = Formes.ile(ile.polygone, 0.03, 0.4, int(ile.nee * 60.0))
	ile.visuel.material_override = ile.matiere
	add_child(ile.visuel)


func _poser_une_dalle(centre: Vector2, rayon: float) -> MeshInstance3D:
	var visuel := MeshInstance3D.new()
	visuel.mesh = Formes.dalle(rayon, 0.9, int(centre.x * 13.0 + centre.y * 7.0))
	visuel.material_override = _roche
	visuel.position = Vector3(centre.x, 0.03, centre.y)
	add_child(visuel)
	# En dedans du cercle : on ne brûle jamais sur une pierre qu'on voit.
	visuel.add_child(_ceindre(int(rayon * 12.0), rayon - 0.4, rayon - 0.05, [0.28, 0.62], int(centre.x * 5.0 + centre.y)))
	return visuel


# Un cordon de pierres de basalte à demi prises dans la lave. Pour l'œil seulement : elles
# ne dépassent pas de 0,2 m et n'arrêtent personne. [param tailles] : leur largeur.
func _ceindre(nombre: int, de_m: float, a_m: float, tailles: Array, graine: int) -> MultiMeshInstance3D:
	var formes := PAROIS.instantiate()
	var rang := MultiMesh.new()
	rang.transform_format = MultiMesh.TRANSFORM_3D
	rang.mesh = (formes.get_node("Caillou") as MeshInstance3D).mesh
	formes.free()
	rang.instance_count = nombre
	var large := rang.mesh.get_aabb().size.length() / sqrt(3.0)
	var hasard := RandomNumberGenerator.new()
	hasard.seed = graine
	for n in nombre:
		var angle := TAU * (n + hasard.randf_range(-0.45, 0.45)) / nombre
		var loin := hasard.randf_range(de_m, a_m)
		# Peu de grosses, beaucoup de petites.
		var taille := lerpf(tailles[0], tailles[1], pow(hasard.randf(), 2.2))
		var tour := Basis.from_euler(Vector3(hasard.randf_range(-0.35, 0.35), hasard.randf_range(0.0, TAU), hasard.randf_range(-0.35, 0.35)))
		var place := Vector3(cos(angle) * loin, 0.16 - taille * hasard.randf_range(0.36, 0.5), sin(angle) * loin)
		rang.set_instance_transform(n, Transform3D(tour * Basis.from_scale(Vector3(taille, taille * 0.75, taille) / large), place))
	var cordon := MultiMeshInstance3D.new()
	cordon.multimesh = rang
	cordon.material_override = _roche
	cordon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return cordon


## Le combat est fini : la lave se fige en [param duree] secondes.
func figer(duree: float) -> void:
	create_tween().tween_property(_lave, "shader_parameter/froid", 1.0, duree)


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

	var bruit := Bruit.creer()
	_lave = ShaderMaterial.new()
	_lave.shader = LAVE
	_lave.set_shader_parameter("croute", load(DECOR + "croute.webp"))
	_lave.set_shader_parameter("croute_relief", load(DECOR + "croute_relief.webp"))
	_lave.set_shader_parameter("bruit", bruit)
	_lave.set_shader_parameter("froid", 0.0)  # Godot n'anime qu'un réglage déjà posé (figer)
	# Un rond, pas un carré : ses coins dépasseraient de la rive, au-dessus du gouffre.
	var nappe := CylinderMesh.new()
	nappe.top_radius = rayon + 1.9
	nappe.bottom_radius = nappe.top_radius
	nappe.height = 0.02
	nappe.cap_bottom = false
	nappe.rings = 0
	nappe.material = _lave
	var surface := MeshInstance3D.new()
	surface.name = "Lave"
	surface.mesh = nappe
	surface.position.y = SURFACE - nappe.height / 2.0
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	_roche = ShaderMaterial.new()
	_roche.shader = ROCHE
	_roche.set_shader_parameter("roche", load(DECOR + "scories.webp"))
	_roche.set_shader_parameter("roche_relief", load(DECOR + "scories_relief.webp"))
	_roche.set_shader_parameter("bruit", bruit)
	_roche.set_shader_parameter("taille_m", 5.0)
	_roche.set_shader_parameter("teinte", Vector3(1.75, 1.6, 1.55))
	_roche.set_shader_parameter("creux", 0.5)
	_roche.set_shader_parameter("lueur", Color(1.0, 0.24, 0.03))
	_roche.set_shader_parameter("lueur_y", -0.15)
	_roche.set_shader_parameter("lueur_m", 0.14)
	add_child(_faire_la_rive(rayon, bord))
	add_child(_ceindre(230, rayon + 0.35, rayon + 1.5, [0.3, 1.0], 8))

	var croute := _roche.duplicate() as ShaderMaterial
	croute.set_shader_parameter("par_exemplaire", true)
	croute.set_shader_parameter("taille_m", 3.0)
	var pierre := Formes.dalle(1.0, 0.16, 3, 14, 0.10, 0.03)
	pierre.surface_set_material(0, croute)
	_nuage = MultiMesh.new()
	_nuage.transform_format = MultiMesh.TRANSFORM_3D
	_nuage.use_colors = true
	_nuage.mesh = pierre
	_nuage.instance_count = PIERRES_MAX
	_nuage.visible_instance_count = 0
	var pas := MultiMeshInstance3D.new()
	pas.multimesh = _nuage
	# Les places changent à chaque image, et la boîte englobante avec elles.
	pas.custom_aabb = AABB(Vector3(-bord, -1.0, -bord), Vector3(bord * 2.0, 2.0, bord * 2.0))
	pas.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(pas)
	_creer_vapeur()


# La rive : un anneau de roche rongé par la lave, dont le bord extérieur est cassé. Son
# dessus reste au niveau du plancher.
func _faire_la_rive(rayon: float, bord: float) -> MeshInstance3D:
	var relief := FastNoiseLite.new()
	relief.seed = 21
	relief.frequency = 0.16
	# [rayon, hauteur, ombre, ampleur des bosses]
	var tours := [[rayon - 0.6, -0.7, 0.5, 1.3], [rayon - 0.3, -0.02, 0.85, 1.3], [rayon + 1.6, 0.02, 1.0, 0.05],
		[rayon + 2.4, 0.03, 1.0, 0.07], [rayon + 3.4, 0.03, 1.0, 0.07], [bord - 0.3, 0.0, 1.0, 0.08],
		[bord + 0.3, -0.5, 0.75, 0.5], [bord + 1.6, -1.5, 0.7, 1.2], [bord + 2.6, -3.6, 0.55, 1.8],
		[bord + 0.6, -7.5, 0.4, 2.4], [bord - 5.0, -13.0, 0.3, 3.0]]
	const COTES := 200
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tour: Array in tours:
		for k in COTES + 1:
			var sens := Vector2.from_angle(TAU * (k % COTES) / COTES)
			var ici: Vector2 = sens * float(tour[0])
			var bosse := relief.get_noise_3d(ici.x, float(tour[1]) * 2.0, ici.y)
			var travers := bosse * float(tour[3]) if float(tour[3]) > 0.1 else 0.0
			if float(tour[0]) < rayon:
				# La lave ronge la rive, jamais l'inverse : on ne brûle pas sur de la pierre.
				travers = float(tour[3]) * (0.5 + relief.get_noise_2d(sens.x * 9.0, sens.y * 9.0)) + 0.4
			st.set_color(Color(tour[2], 1.0, 1.0))
			st.add_vertex(Vector3(ici.x + sens.x * travers, float(tour[1]) + bosse * minf(float(tour[3]), 0.6) * (1.0 if float(tour[3]) <= 0.1 else 0.4),
				ici.y + sens.y * travers))
	for t in tours.size() - 1:
		for k in COTES:
			var a := t * (COTES + 1) + k
			var c := a + COTES + 1
			for i: int in [a, c, a + 1, a + 1, c, c + 1]:
				st.add_index(i)
	st.generate_normals()
	var visuel := MeshInstance3D.new()
	visuel.name = "Rive"
	visuel.mesh = st.commit()
	# La lueur du gouffre monte le long du talus.
	var matiere := _roche.duplicate() as ShaderMaterial
	matiere.set_shader_parameter("lueur_y", -13.0)
	matiere.set_shader_parameter("lueur_m", 11.0)
	visuel.material_override = matiere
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
