extends Node3D
## =============================================================================
## sceau_de_runes.gd — Le sort de la gardienne du grimoire : des pierres qui se referment
## =============================================================================
## Huit pierres gravées sortent de terre l'une après l'autre, au bord de la zone ; chacune
## allume sa rune en arrivant, et la terre se soulève entre elles. À la dernière, elles se
## penchent d'un coup vers le milieu et tiennent ceux qui sont dedans. Brisé avant, elles
## tombent en arrière. Le bord des pierres est exactement celui de la zone.
## Il ne fait que se montrer : qui est dedans et ce qu'il subit, c'est compagnie.gd.
## Les runes sont tracées ici : aucune police du jeu ne les a.

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const ROCHE := preload("res://assets/matieres/roche.webp")
const RELIEF := preload("res://assets/matieres/roche_relief.webp")
const FUMEE := preload("res://assets/effets/particules/smoke_04.png")
const OR := Color(1.0, 0.76, 0.32)
const TEINTE := Color(0.42, 0.40, 0.38)  # la roche, sombre et froide
const HAUTE := 0.42          # hauteur d'une pierre, en part du rayon
const SORT_EN := 0.32        # s : une pierre sort de terre
const MOTTES := 5            # de terre, entre deux pierres
const PENCHE := 27.0         # degrés, une fois refermé
const RUNE_ETEINTE := 0.0
const RUNE_VIVE := 3.2       # énergie de sa lumière
## Le vieux futhark, en traits droits dans une boîte d'un sur deux, l'origine en bas.
const RUNES := [
	[[0, 0, 0, 2], [0, 2, 1, 1.5], [0, 1.4, 1, 0.9]],              # ansuz
	[[0, 0, 0, 2], [0, 2, 0.8, 1.5], [0.8, 1.5, 0, 1], [0, 1, 0.9, 0]],  # raido
	[[1, 2, 0.2, 1], [0.2, 1, 1, 0]],                             # kaunan
	[[0, 0, 1, 2], [0, 2, 1, 0]],                                 # gebo
	[[0, 0, 0, 2], [1, 0, 1, 2], [0, 1.3, 1, 0.8]],               # hagalaz
	[[0.5, 0, 0.5, 2], [0.1, 1.3, 0.9, 0.8]],                     # naudiz
	[[0.5, 0, 0.5, 2], [0.5, 2, 0, 1.4], [0.5, 2, 1, 1.4]],       # tiwaz
	[[0, 0, 0, 2], [1, 0, 1, 2], [0, 2, 1, 1], [1, 2, 0, 1]],     # mannaz
]

var couleur := OR
var rayon := 3.0
var duree := 2.0

var _age := 0.0
var _fini := false
var _pierres: Array[Node3D] = []             # un pivot au ras du sol, sa pierre dessous
var _gravures: Array[StandardMaterial3D] = []
var _poussieres: Array[CPUParticles3D] = []
var _mottes: MultiMeshInstance3D
var _places: Array[Transform3D] = []         # celles des mottes, sorties de terre
var _lueur: OmniLight3D


## Le pose sur le sol, à [param ou]. Il se ferme quand on le dit : fermer().
static func poser(parent: Node3D, ou: Vector3, rayon_: float, duree_: float, couleur_ := OR) -> Node3D:
	var sceau: Node3D = (load("res://scripts/sceau_de_runes.gd") as GDScript).new()
	sceau.rayon = rayon_
	sceau.couleur = couleur_
	sceau.duree = maxf(duree_, 0.1)
	parent.add_child(sceau)
	sceau.global_position = ou
	sceau._dresser()
	return sceau


func _dresser() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 41
	var roche := _roche()
	for i in RUNES.size():
		var haute := rayon * HAUTE * hasard.randf_range(0.88, 1.12)
		var large := rayon * 0.2 * hasard.randf_range(0.9, 1.1)
		var epaisse := large * 0.42
		var pivot := Node3D.new()
		var angle := TAU * i / RUNES.size()
		pivot.position = _sur_le_sol(angle, rayon - epaisse / 2.0)
		pivot.rotation.y = angle  # +z : vers le dehors
		var pierre := MeshInstance3D.new()
		pierre.mesh = _taillee(hasard, large, haute, epaisse)
		pierre.material_override = roche
		pierre.position.y = -haute * 1.25
		pierre.rotation.z = deg_to_rad(hasard.randf_range(-5.0, 5.0))
		pivot.add_child(pierre)
		var gravure := _or_de_la_rune()
		pierre.add_child(_graver(RUNES[i], large, haute, epaisse, gravure))
		add_child(pivot)
		_pierres.append(pivot)
		_gravures.append(gravure)
		_poussieres.append(_poussiere(pivot, large))
	_semer_les_mottes(hasard, roche)
	_lueur = OmniLight3D.new()
	_lueur.light_color = couleur
	_lueur.light_energy = 0.0
	_lueur.omni_range = rayon * 2.0
	_lueur.position.y = rayon * 0.35
	add_child(_lueur)


func _sur_le_sol(angle: float, loin: float) -> Vector3:
	var ici := global_position + Vector3(sin(angle), 0.0, cos(angle)) * loin
	return EffetsDanger._au_sol(self, ici) - global_position + Vector3.DOWN * EffetsDanger.HAUTEUR_AU_SOL


func _roche() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = ROCHE
	matiere.albedo_color = TEINTE
	matiere.normal_enabled = true
	matiere.normal_texture = RELIEF
	matiere.normal_scale = 1.3
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE * 0.8
	matiere.roughness = 0.95
	return matiere


func _or_de_la_rune() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.05, 0.045, 0.04)  # éteinte : un creux noir dans la pierre
	matiere.emission_enabled = true
	matiere.emission = couleur
	matiere.emission_energy_multiplier = RUNE_ETEINTE
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	return matiere


# Une dalle dressée, brute : plus étroite en haut, le sommet cassé de travers, les faces
# planes pour y graver. Son pied descend sous le sol.
func _taillee(hasard: RandomNumberGenerator, large: float, haute: float, epaisse: float) -> ArrayMesh:
	var tour := PackedVector2Array([
		Vector2(-0.52, -0.3), Vector2(0.52, -0.3),
		Vector2(0.5 + hasard.randf_range(-0.05, 0.05), 0.3), Vector2(0.44 + hasard.randf_range(-0.06, 0.04), 0.72),
		Vector2(hasard.randf_range(0.2, 0.34), hasard.randf_range(0.88, 1.0)), Vector2(hasard.randf_range(-0.12, 0.1), 1.0),
		Vector2(hasard.randf_range(-0.4, -0.3), hasard.randf_range(0.8, 0.93)), Vector2(-0.5 + hasard.randf_range(-0.04, 0.05), 0.4)])
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)  # des arêtes nettes
	var devant := PackedVector3Array()
	var derriere := PackedVector3Array()
	var arete := PackedVector3Array()
	for p in tour:
		var ici := Vector3(p.x * large, p.y * haute, 0.0)
		var rentre := Vector3(p.x * large * 0.88, (p.y - signf(p.y - 0.3) * 0.03) * haute, 0.0)
		devant.append(rentre + Vector3.BACK * epaisse / 2.0)
		derriere.append(rentre + Vector3.FORWARD * epaisse / 2.0)
		arete.append(ici + Vector3.BACK * epaisse * hasard.randf_range(-0.16, 0.16))
	for i in tour.size():
		var j := (i + 1) % tour.size()
		if i >= 1 and i < tour.size() - 1:
			_face(outil, [devant[0], devant[i], devant[i + 1]])
			_face(outil, [derriere[0], derriere[i + 1], derriere[i]])
		_face(outil, [devant[i], arete[i], arete[j]])
		_face(outil, [devant[i], arete[j], devant[j]])
		_face(outil, [arete[i], derriere[i], derriere[j]])
		_face(outil, [arete[i], derriere[j], arete[j]])
	outil.generate_normals()
	return outil.commit()


# Godot veut les sommets dans le sens des aiguilles, vus de dehors.
func _face(outil: SurfaceTool, coins: Array) -> void:
	for i: int in [0, 2, 1]:
		outil.add_vertex(coins[i])


# Le même signe des deux côtés : on le lit de dehors comme de dedans.
func _graver(rune: Array, large: float, haute: float, epaisse: float, gravure: StandardMaterial3D) -> MeshInstance3D:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trait_m := large * 0.1
	for cote: float in [-1.0, 1.0]:
		var z := cote * (epaisse / 2.0 + 0.006)
		for t: Array in rune:
			var a := Vector3((t[0] - 0.5) * cote * large * 0.46, haute * (0.3 + t[1] * 0.24), z)
			var b := Vector3((t[2] - 0.5) * cote * large * 0.46, haute * (0.3 + t[3] * 0.24), z)
			var long := (b - a).normalized() * trait_m / 2.0
			var travers := long.cross(Vector3.BACK)
			a -= long
			b += long
			for sommet: Vector3 in [a - travers, a + travers, b + travers, a - travers, b + travers, b - travers]:
				outil.set_normal(Vector3.BACK * cote)
				outil.add_vertex(sommet)
	var vue := MeshInstance3D.new()
	vue.mesh = outil.commit()
	vue.material_override = gravure
	vue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return vue


# La terre se soulève en suivant le bord : des mottes de roche, toutes différentes.
func _semer_les_mottes(hasard: RandomNumberGenerator, roche: Material) -> void:
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.mesh = _taillee(hasard, 1.0, 1.0, 0.8)
	lot.instance_count = RUNES.size() * MOTTES
	for i in lot.instance_count:
		var angle := TAU * (i + 0.5 + hasard.randf_range(-0.3, 0.3)) / lot.instance_count
		var taille := rayon * hasard.randf_range(0.045, 0.1)
		var penche := Basis.from_euler(Vector3(hasard.randf_range(-0.9, 0.9), hasard.randf() * TAU, hasard.randf_range(-0.9, 0.9)))
		_places.append(Transform3D(penche.scaled(Vector3.ONE * taille), _sur_le_sol(angle, rayon - taille * 0.6)))
		lot.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _places[i].origin))
	_mottes = MultiMeshInstance3D.new()
	_mottes.multimesh = lot
	_mottes.material_override = roche
	add_child(_mottes)


func _poussiere(pivot: Node3D, large: float) -> CPUParticles3D:
	var nuage := CPUParticles3D.new()
	nuage.emitting = false
	nuage.one_shot = true
	nuage.amount = 7
	nuage.lifetime = 0.9
	nuage.explosiveness = 0.85
	nuage.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	nuage.emission_sphere_radius = large * 0.6
	nuage.direction = Vector3.UP
	nuage.spread = 70.0
	nuage.initial_velocity_min = 0.4
	nuage.initial_velocity_max = 1.3
	nuage.gravity = Vector3(0.0, -0.6, 0.0)
	nuage.angle_max = 360.0
	nuage.scale_amount_min = large * 0.9
	nuage.scale_amount_max = large * 2.0
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fondu.colors = PackedColorArray([Color(0.36, 0.33, 0.3, 0.0), Color(0.36, 0.33, 0.3, 0.4), Color(0.36, 0.33, 0.3, 0.0)])
	nuage.color_ramp = fondu
	var image := QuadMesh.new()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = FUMEE
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.roughness = 1.0
	image.material = matiere
	nuage.mesh = image
	nuage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(nuage)
	return nuage


func allumees() -> int:
	return clampi(floori(_age / duree * RUNES.size()), 0, RUNES.size())


func _process(delta: float) -> void:
	if _fini or _age > duree + SORT_EN:
		return
	_age += delta
	for i in RUNES.size():
		# Elle finit de sortir quand sa rune compte pour allumée.
		var sortie := _sortie((i + 1.0) / RUNES.size() * duree)
		if sortie > 0.0 and not _poussieres[i].emitting and sortie < 1.0:
			_poussieres[i].emitting = true
		var pierre: Node3D = _pierres[i].get_child(0)
		pierre.position.y = -rayon * HAUTE * 1.4 * (1.0 - sortie)
		_gravures[i].emission_energy_multiplier = RUNE_VIVE * smoothstep(0.75, 1.0, sortie)
	for i in _places.size():
		var leve := _sortie((i + 1.0) / _places.size() * duree)
		if leve > 0.0:
			_mottes.multimesh.set_instance_transform(i, Transform3D(_places[i].basis.scaled(Vector3.ONE * leve), _places[i].origin))
	_lueur.light_energy = 1.6 * allumees() / RUNES.size()


# De 0 (sous terre) à 1 (dehors), pour ce qui doit être sorti à [param quand].
func _sortie(quand: float) -> float:
	return ease(clampf(1.0 - (quand - _age) / minf(minf(SORT_EN, duree / RUNES.size()), quand), 0.0, 1.0), 0.35)


## Les pierres se penchent d'un coup sur ceux qui sont dedans, les tiennent
## [param tient_s] secondes, puis rentrent sous terre.
func fermer(tient_s := 1.0) -> void:
	if _fini:
		return
	_age = duree
	_process(0.0)
	_fini = true
	var fin := create_tween().set_parallel()
	for i in _pierres.size():
		_pierres[i].get_child(0).position.y = 0.0
		_poussieres[i].restart()
		fin.tween_property(_pierres[i], "rotation:x", -deg_to_rad(PENCHE), 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUART)
		_gravures[i].emission_energy_multiplier = RUNE_VIVE * 2.5
		fin.tween_property(_gravures[i], "emission_energy_multiplier", RUNE_VIVE * 0.6, maxf(tient_s, 0.2))
	_lueur.light_energy = 5.0
	fin.tween_property(_lueur, "light_energy", 0.8, maxf(tient_s, 0.2)).set_ease(Tween.EASE_OUT)
	_rentrer(maxf(tient_s, 0.2), 0.6)


## On l'a frappée pendant qu'elle traçait : les pierres tombent en arrière, éteintes.
func briser() -> void:
	if _fini:
		return
	_fini = true
	var chute := create_tween().set_parallel()
	for i in _pierres.size():
		_gravures[i].emission_energy_multiplier = RUNE_ETEINTE
		chute.tween_property(_pierres[i], "rotation:x", deg_to_rad(74.0), 0.3).set_ease(Tween.EASE_IN)
	_lueur.light_energy = 0.0
	_rentrer(0.35, 0.35)


func _rentrer(apres: float, en: float) -> void:
	var fin := create_tween().set_parallel()
	for i in _pierres.size():
		fin.tween_property(_pierres[i], "position:y", _pierres[i].position.y - rayon * HAUTE * 1.4, en).set_delay(apres).set_ease(Tween.EASE_IN)
		fin.tween_property(_gravures[i], "emission_energy_multiplier", RUNE_ETEINTE, en).set_delay(apres)
	fin.tween_property(_mottes, "position:y", -rayon * 0.12, en).set_delay(apres)
	fin.tween_property(_lueur, "light_energy", 0.0, en).set_delay(apres)
	fin.chain().tween_callback(queue_free)
