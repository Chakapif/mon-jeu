extends RefCounted
## =============================================================================
## formes_ver.gd — Les morceaux du Ver
## =============================================================================
## La tête et les anneaux sont des modèles : leur chemin est dans terre.json
## (« modele_tete », « modele_anneau »). Ils font 1 m de rayon et l'anneau 1 m de
## long, centré ; l'avant vers +Z. Chemin vide : les formes simples d'ici.

## Une fumée filmée, en 8 images sur 8 (la même que les annonces, effets_zone/).
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const GOUTTE := preload("res://scripts/boss_final/terre/coup_goutte.gdshader")

const COTES := 12
const Chairs := preload("res://scripts/boss_final/terre/chairs_ver.gd")

static var _fumee: StandardMaterial3D
static var _matieres := {}
static var _habit_goutte: ShaderMaterial


static func reglages() -> Dictionary:
	return ReglagesBossFinal.lire("terre")


static func couleur(nom: String, opacite := 1.0) -> Color:
	return Color(Color(str(reglages()["couleurs"][nom])), opacite)


## Une matière par couleur, partagée par tous les morceaux.
static func matiere(teinte: Color, lueur := 0.0) -> StandardMaterial3D:
	var cle := "%s %.2f" % [teinte.to_html(), lueur]
	if not _matieres.has(cle):
		var neuve := StandardMaterial3D.new()
		neuve.albedo_color = teinte
		neuve.roughness = 0.95
		if teinte.a < 1.0:
			neuve.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if lueur > 0.0:
			neuve.emission_enabled = true
			neuve.emission = teinte
			neuve.emission_energy_multiplier = lueur
		_matieres[cle] = neuve
	return _matieres[cle]


static func maille(forme: Mesh, teinte: Material) -> MeshInstance3D:
	var noeud := MeshInstance3D.new()
	noeud.mesh = forme
	noeud.material_override = teinte
	return noeud


# Un modèle mis à la taille voulue, dans un repère qu'on peut poser et tourner.
static func _modele(chemin: String, taille: Vector3) -> Node3D:
	var racine := Node3D.new()
	var modele: Node3D = (load(chemin) as PackedScene).instantiate()
	modele.scale = taille
	Chairs.habiller(modele)
	racine.add_child(modele)
	return racine


## Un anneau du corps, l'avant vers +Z. [param dos] : celui où l'on court.
static func anneau(rayon: float, longueur: float, dos := false) -> Node3D:
	if not dos:
		return _modele(str(reglages()["ver"]["modele_anneau"]), Vector3(rayon, rayon, longueur))
	# Son dos est un sol, plat là où l'on court (dos_a) : la même peau, sur des côtés plats.
	var racine := Node3D.new()
	racine.add_child(maille(Chairs.dos(rayon, longueur), Chairs.matiere("ecailles")))
	return racine


## La tête : pas d'yeux, une gueule ronde pleine de dents, vers +Z.
## [param crane] : au bout du dos, où l'on n'en voit que l'arrière, fermé et écailleux.
static func tete(rayon: float, crane := false) -> Node3D:
	if not crane:
		return _modele(str(reglages()["ver"]["modele_tete"]), Vector3.ONE * rayon)
	var racine := Node3D.new()
	racine.add_child(maille(Chairs.crane(rayon * 1.1), Chairs.matiere("ecailles")))
	return racine


## Une pierre des ruines : le modèle de ce nom, dans ses matières.
static func ruine(chemin: String) -> Node3D:
	return _modele(chemin, Vector3.ONE)


## La queue : une pointe qui balaie.
static func queue(rayon: float, longueur: float) -> Node3D:
	var racine := Node3D.new()
	var nombre := 6
	for i in nombre:
		var part := 1.0 - float(i) / nombre
		var morceau := anneau(rayon * part, longueur / nombre)
		morceau.position.z = (i + 0.5) * longueur / nombre
		racine.add_child(morceau)
	return racine


## Un rond plat posé au sol, de rayon 1 : on l'agrandit.
static func rond(teinte: Color, lueur := 0.0) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = 1.0
	forme.bottom_radius = 1.0
	forme.height = 0.04
	forme.radial_segments = 40
	forme.rings = 0
	var noeud := maille(forme, matiere(teinte, lueur))
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return noeud


## Un nœud de racines qui barre le passage, à brûler.
static func racines(rayon: float, bras: float) -> Node3D:
	var racine := Node3D.new()
	racine.add_child(maille(Chairs.racines(rayon, bras), Chairs.matiere("ecorce")))
	return racine


## Un petit ver qui rampe vers +Z : le grand en miniature, la tête d'abord.
static func petit_ver(rayon: float) -> Node3D:
	var racine := Node3D.new()
	racine.add_child(_modele(str(reglages()["ver"]["modele_petite_tete"]), Vector3.ONE * rayon))
	for i in 5:
		racine.add_child(anneau(rayon * lerpf(0.95, 0.4, i / 4.0), rayon))
	return racine


## Une grosse goutte d'acide de rayon [param rayon], étirée vers le haut.
static func goutte(rayon: float) -> Node3D:
	var racine := Node3D.new()
	var boule := SphereMesh.new()
	boule.radial_segments = 28
	boule.rings = 20
	boule.radius = 1.0
	boule.height = 2.0
	if _habit_goutte == null:  # une seule pour toutes : fondu_arbres.gd garde chaque matière qu'il règle
		_habit_goutte = ShaderMaterial.new()
		_habit_goutte.shader = GOUTTE
		_habit_goutte.set_shader_parameter("bruit", BRUIT)
		_habit_goutte.set_shader_parameter("teinte", couleur("acide"))
	var une := maille(boule, _habit_goutte)
	une.scale = Vector3.ONE * rayon
	une.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(une)
	return racine


## La griffe du mur : une lame d'os couchée au sol, la pointe à l'origine et la racine
## à [param longueur] mètres vers +Z, hérissée de crochets qui raclent la chair.
static func griffe(longueur: float, hauteur: float) -> Node3D:
	var racine := Node3D.new()
	var os := Chairs.a_plat("os", true)
	var rayon := hauteur / 2.0
	var bosses := func(z: float, a: float) -> float:
		return 1.0 + 0.16 * sin(z * 2.3 + 2.0 * sin(a)) + 0.07 * sin(z * 6.1 + a * 3.0)
	var lame := func(part: float, a: float) -> Vector3:
		var z := part * longueur
		var gros: float = rayon * lerpf(0.4, 1.05, sqrt(part)) * smoothstep(0.0, 0.05, part + 0.004) * bosses.call(z, a)
		# Une arête vive dessus, le flanc plat : une lame, pas un tuyau.
		return Vector3(cos(a) * gros * 0.75, rayon + sin(a) * gros * (1.15 if sin(a) > 0.0 else 0.95), z)
	racine.add_child(maille(_tube(lame, 48, 12), os))
	var nombre := int(longueur / 0.95)
	for i in nombre:
		var part := (i + 0.6) / nombre
		var long := hauteur * lerpf(0.7, 1.3, part) * (0.8 + 0.4 * absf(sin(i * 2.4)))
		var cote := 1.0 if i % 2 == 0 else -1.0
		var crochet := func(p: float, a: float) -> Vector3:
			var gros := 0.17 * lerpf(0.8, 1.5, part) * pow(1.0 - p, 0.8)
			var axe := Vector3(cote * (0.25 * sin(p * 1.5) + 0.12) * long, long * 0.72 * sin(p * 2.1), -long * 0.55 * p * p)
			return axe + Vector3(cos(a) * gros, 0.0, sin(a) * gros * 1.4)
		var dent := maille(_tube(crochet, 7, 7), os)
		dent.position = Vector3(cote * rayon * 0.35, rayon * 0.9, part * longueur)
		racine.add_child(dent)
	return racine


## Ce que la griffe arrache tout du long, sur [param longueur] mètres vers +Z : une brume
## d'acide au ras du sol, et des gouttes. Éteint.
static func raclures(longueur: float) -> Array[CPUParticles3D]:
	var toutes: Array[CPUParticles3D] = []
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * 1.7
	bouffee.material = _de_fumee()
	for sorte: Array in [[bouffee, 70, 0.8, 0.8, 0.0], [grain(0.13, couleur("acide").darkened(0.55)), 120, 0.6, 4.5, 12.0]]:
		var nuee := CPUParticles3D.new()
		nuee.mesh = sorte[0]
		nuee.amount = sorte[1]
		nuee.lifetime = sorte[2]
		nuee.initial_velocity_min = float(sorte[3]) * 0.4
		nuee.initial_velocity_max = sorte[3]
		nuee.gravity = Vector3.DOWN * float(sorte[4])
		nuee.emitting = false
		nuee.local_coords = false
		nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		nuee.emission_box_extents = Vector3(0.3, 0.1, longueur / 2.0)
		nuee.position = Vector3(0.0, 0.2, longueur / 2.0)
		nuee.direction = Vector3.UP
		nuee.spread = 50.0
		nuee.angle_max = 360.0
		nuee.anim_offset_max = 1.0
		nuee.scale_amount_min = 0.5
		var voile := Gradient.new()
		voile.colors = [Color("6f7a45", 0.0), Color("6f7a45", 0.4), Color("6f7a45", 0.0)]
		voile.offsets = [0.0, 0.2, 1.0]
		if sorte[0] == bouffee:
			nuee.color_ramp = voile
		toutes.append(nuee)
	return toutes


# Un tuyau de [param point](part, angle), fermé là où il s'amincit.
static func _tube(point: Callable, pas: int, tour: int) -> ArrayMesh:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pas + 1:
		for k in tour + 1:
			outil.set_uv(Vector2(float(k) / tour, float(i) / pas))
			outil.set_color(Color.WHITE)
			outil.add_vertex(point.call(float(i) / pas, k % tour * TAU / tour))
	for i in pas:
		for k in tour:
			var ici := i * (tour + 1) + k
			for coin: int in [ici, ici + 1, ici + tour + 2, ici, ici + tour + 2, ici + tour + 1]:
				outil.add_index(coin)
	outil.generate_normals()
	outil.generate_tangents()
	return outil.commit()


## Un paquet de sable qui vole, et la traîne qu'il laisse.
static func paquet_de_sable(rayon: float) -> Node3D:
	var racine := Node3D.new()
	var sable := couleur("sable_leve")
	for traine: bool in [false, true]:
		racine.add_child(_mottes(rayon, traine))
		var bouffee := QuadMesh.new()
		bouffee.size = Vector2.ONE * rayon * 1.7
		bouffee.material = _de_fumee()
		var nuee := CPUParticles3D.new()
		nuee.mesh = bouffee
		nuee.amount = 34 if traine else 16
		nuee.anim_offset_max = 1.0
		nuee.anim_speed_max = 0.4
		nuee.lifetime = 0.9 if traine else 0.35
		nuee.preprocess = 0.0 if traine else 0.35
		nuee.local_coords = not traine
		nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		nuee.emission_sphere_radius = rayon * 0.45
		nuee.spread = 180.0
		nuee.initial_velocity_max = rayon * 0.5
		nuee.gravity = Vector3.DOWN * (5.0 if traine else 0.0)
		nuee.angle_max = 360.0
		nuee.scale_amount_min = 0.5 if traine else 0.7
		nuee.scale_amount_max = 1.0
		var voile := Gradient.new()
		voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.25), 0.5 if traine else 0.9), Color(sable, 0.0)]
		voile.offsets = [0.0, 0.2, 1.0]
		nuee.color_ramp = voile
		racine.add_child(nuee)
	return racine


# Les mottes serrées du paquet, ou celles qu'il sème.
static func _mottes(rayon: float, traine: bool) -> CPUParticles3D:
	var mottes := CPUParticles3D.new()
	mottes.mesh = grain(0.34, couleur("sable_leve").darkened(0.35))
	mottes.amount = 60 if traine else 46
	mottes.lifetime = 0.8 if traine else 0.4
	mottes.preprocess = 0.0 if traine else 0.4
	mottes.local_coords = not traine
	mottes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mottes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	mottes.emission_sphere_radius = rayon * (0.6 if traine else 0.5)
	mottes.spread = 180.0
	mottes.initial_velocity_max = rayon * (1.2 if traine else 0.6)
	mottes.gravity = Vector3.DOWN * (9.0 if traine else 0.0)
	mottes.scale_amount_min = 0.25
	mottes.scale_amount_max = 0.7 if traine else 1.3
	return mottes


## Un grain de sable, de la taille d'un gravier : à quelques faces, jamais un cube.
static func grain(taille: float, teinte: Color) -> SphereMesh:
	var un := SphereMesh.new()
	un.radius = taille / 2.0
	un.height = taille
	un.radial_segments = 5
	un.rings = 1
	un.material = matiere(teinte)
	return un


## La poussière qui flotte au ras du sol, sur [param rayon] mètres. Éteinte.
static func poussiere(rayon: float, bouffees: int, taille: float) -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * taille
	bouffee.material = _de_fumee()
	var nuee := CPUParticles3D.new()
	nuee.mesh = bouffee
	nuee.amount = bouffees
	nuee.anim_offset_max = 1.0
	nuee.anim_speed_max = 0.4
	nuee.lifetime = 1.2
	nuee.emitting = false
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	nuee.emission_box_extents = Vector3(rayon, 0.1, rayon)
	nuee.direction = Vector3.UP
	nuee.spread = 60.0
	nuee.initial_velocity_max = 1.2
	nuee.gravity = Vector3.ZERO
	nuee.angle_max = 360.0
	nuee.scale_amount_min = 0.6
	var sable := couleur("sable_leve")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.1), 0.32), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.3, 1.0]
	nuee.color_ramp = voile
	return nuee


## Des filets de sable qui retombent d'un corps, sur [param rayon] mètres autour. Éteint.
static func sable_qui_retombe(rayon: float) -> CPUParticles3D:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2(0.35, 0.9)
	bouffee.material = _de_fumee()
	var pluie := CPUParticles3D.new()
	pluie.mesh = bouffee
	pluie.amount = 46
	pluie.anim_offset_max = 1.0
	pluie.anim_speed_max = 0.4
	pluie.lifetime = 0.8
	pluie.emitting = false
	pluie.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pluie.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	pluie.emission_sphere_radius = rayon
	pluie.spread = 8.0
	pluie.direction = Vector3.DOWN
	pluie.initial_velocity_max = 0.8
	pluie.gravity = Vector3.DOWN * 7.0
	pluie.scale_amount_min = 0.5
	pluie.scale_amount_max = 1.4
	var sable := couleur("sable_leve")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.15), 0.6), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.2, 1.0]
	pluie.color_ramp = voile
	return pluie


static func _de_fumee() -> StandardMaterial3D:
	if _fumee == null:
		_fumee = StandardMaterial3D.new()
		_fumee.albedo_texture = FUMEE
		_fumee.albedo_color = Color(1.6, 1.6, 1.6)  # ses images sont grises
		_fumee.vertex_color_use_as_albedo = true
		_fumee.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fumee.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fumee.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_fumee.billboard_keep_scale = true
		_fumee.particles_anim_h_frames = 8
		_fumee.particles_anim_v_frames = 8
		_fumee.particles_anim_loop = true
	return _fumee


## Le sable soulevé : il s'écarte en rond, jusqu'à [param rayon] mètres, et retombe seul.
static func nuage(parent: Node3D, point: Vector3, rayon: float, bouffees := 26) -> void:
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2.ONE * rayon * 0.9
	bouffee.material = _de_fumee()
	var nuee := CPUParticles3D.new()
	nuee.mesh = bouffee
	nuee.amount = bouffees
	nuee.anim_offset_max = 1.0
	nuee.anim_speed_max = 0.4
	nuee.lifetime = 1.5
	nuee.one_shot = true
	nuee.explosiveness = 0.95
	nuee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuee.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	nuee.emission_ring_axis = Vector3.UP
	nuee.emission_ring_radius = rayon * 0.35
	nuee.emission_ring_inner_radius = 0.0
	nuee.emission_ring_height = 0.3
	nuee.direction = Vector3.UP
	nuee.spread = 90.0
	nuee.flatness = 0.5
	nuee.initial_velocity_min = rayon * 0.4
	nuee.initial_velocity_max = rayon * 1.1
	nuee.damping_min = rayon * 0.6
	nuee.damping_max = rayon * 0.9
	nuee.gravity = Vector3.DOWN * 0.6
	nuee.angle_max = 360.0
	nuee.angular_velocity_min = -25.0
	nuee.angular_velocity_max = 25.0
	var gonfle := Curve.new()
	gonfle.add_point(Vector2(0.0, 0.35))
	gonfle.add_point(Vector2(1.0, 1.0))
	nuee.scale_amount_curve = gonfle
	nuee.scale_amount_min = 0.7
	nuee.scale_amount_max = 1.2
	var sable := couleur("sable_leve")
	var voile := Gradient.new()
	voile.colors = [Color(sable, 0.0), Color(sable.darkened(0.1), 0.55), Color(sable, 0.0)]
	voile.offsets = [0.0, 0.12, 1.0]
	nuee.color_ramp = voile
	nuee.finished.connect(nuee.queue_free)
	parent.add_child(nuee)
	nuee.global_position = point + Vector3.UP * 0.4
	nuee.reset_physics_interpolation()
	nuee.emitting = true


## Hauteur du dos à [param x] mètres de son axe, comptée depuis l'axe du corps.
static func dos_a(x: float, rayon: float) -> float:
	var pas := TAU / COTES
	var angle := asin(clampf(x / rayon, -0.98, 0.98))
	var milieu := roundf(angle / pas) * pas  # le côté sur lequel on est
	return (rayon * cos(pas / 2.0) - x * sin(milieu)) / cos(milieu)
