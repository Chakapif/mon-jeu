extends RefCounted
## =============================================================================
## effets_sicaire.gd — Ce qu'on voit des plaies : entailles, sang, éclats d'os
## =============================================================================
## Affichage seulement. La Piqûre est discrète : quelques gouttes, ou deux éclats. Tout
## l'effet est gardé pour les plaies qui se rouvrent : une entaille par plaie, l'une après
## l'autre, courte, sombre et déchirée, posée sur le corps. D'un vivant sortent des gouttes
## fines ; d'un squelette, les éclats d'os du jeu (effets_os.gd, fragments_os.gd).
## Tout est de la matière éclairée comme le reste : ni lueur, ni carré transparent.

const EffetsOs := preload("res://scripts/effets_os.gd")
const DUREE := 1.3
const ENTRE_DEUX_ENTAILLES := 0.045
const FORMES := 4        # entailles différentes, tirées au sort
const PAS := 9           # points le long d'une entaille
const SANG := Color(0.16, 0.012, 0.01)
const CREUX := Color(0.075, 0.062, 0.05)  # une fente dans l'os
const ECLATS_MAX := 22

static var _entailles: Array[ArrayMesh] = []


static func piquer(monde: Node3D, cible: Node3D, point: Vector3, vers: Vector3, saigne: bool) -> void:
	if saigne:
		_goutter(_racine(monde, "Piqure"), point, vers, 6, 2.2)
	else:
		_racine(monde, "Piqure")
		EffetsOs.pour(cible).eclats(point, vers, 2, cible.global_position.y, 0.5)


static func rouvrir(monde: Node3D, cible: Node3D, point: Vector3, vers: Vector3, combien: int, saigne: bool) -> void:
	var racine := _racine(monde, "PlaiesRouvertes")
	var travers := vers.cross(Vector3.UP).normalized()
	for i in combien:
		# En quinconce sur le corps, chacune penchée à sa façon : jamais une étoile.
		var ici := point - vers * 0.06 + travers * (0.19 * (i - (combien - 1) / 2.0) + randf_range(-0.05, 0.05)) \
			+ Vector3.UP * ((0.2 if i % 2 == 0 else -0.12) + randf_range(-0.07, 0.07))
		_ouvrir(racine, ici, vers, deg_to_rad(randf_range(35.0, 80.0)) * (1.0 if i % 2 == 0 else -1.0),
			randf_range(0.3, 0.5), i * ENTRE_DEUX_ENTAILLES, SANG if saigne else CREUX)
	if saigne:
		_goutter(racine, point, vers, 12 * combien, 2.6 + 0.4 * combien)
	else:
		EffetsOs.pour(cible).eclats(point, vers, mini(4 * combien + 2, ECLATS_MAX), cible.global_position.y, 0.9)


## Une plaie ouverte, posée sur le corps de [param cible] et qui bouge avec lui : on les compte
## d'un coup d'œil. [param rang] : la combientième. À effacer quand elle se referme.
static func marquer(cible: Node3D, vers: Vector3, rang: int, saigne: bool) -> MeshInstance3D:
	var corps: Node3D = cible.modele_racine if cible.get("modele_racine") is Node3D else cible
	var haut := 1.9
	var large := 0.32
	if "rayon_corps" in cible and cible.rayon_corps > 0.0:
		large = cible.rayon_corps
		haut = maxf(cible.rayon_corps * 2.2, 1.9)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = SANG if saigne else CREUX
	matiere.roughness = 0.3 if saigne else 0.8
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	var entaille := MeshInstance3D.new()
	entaille.name = "Plaie"
	entaille.mesh = _formes()[rang % FORMES]
	entaille.material_override = matiere
	entaille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	corps.add_child(entaille, true)
	# Tout autour du buste, en quinconce : de face comme de dos, on en voit.
	var sens := -vers.rotated(Vector3.UP, (rang % 5 - 2) * 0.42 + (PI if rang >= 5 else 0.0))
	var place := cible.global_position + Vector3.UP * haut * (0.62 + 0.13 * (rang % 3 - 1)) + sens * (large + 0.03)
	entaille.global_transform = Transform3D(Basis.looking_at(-sens) * Basis(Vector3.BACK, 0.9 if rang % 2 == 0 else -0.7), place)
	entaille.scale = Vector3.ONE * clampf(large * 1.3, 0.4, 2.5) / maxf(corps.global_basis.get_scale().x, 0.01)
	return entaille


## Une forme sombre reste un instant là où était [param heros], puis se défait en fumée.
static func laisser_une_ombre(heros: Node3D) -> void:
	var monde := heros.get_parent() as Node3D
	var voile := QuadMesh.new()
	voile.size = Vector2.ONE * 0.8
	var matiere := ShaderMaterial.new()
	matiere.shader = preload("res://scripts/particule_douce.gdshader")
	matiere.set_shader_parameter("image", preload("res://assets/effets/particules/smoke_07.png"))
	voile.material = matiere
	var fumee := CPUParticles3D.new()
	fumee.mesh = voile
	fumee.amount = 26
	fumee.lifetime = 1.6
	fumee.one_shot = true
	fumee.explosiveness = 0.85
	fumee.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fumee.emission_box_extents = Vector3(0.25, 0.8, 0.25)
	fumee.gravity = Vector3.UP * 0.35
	fumee.initial_velocity_max = 0.25
	fumee.scale_amount_min = 0.5
	fumee.color = Color(0.03, 0.03, 0.045, 0.75)
	var fondu := Gradient.new()
	fondu.set_color(0, Color.WHITE)
	fondu.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	fumee.color_ramp = fondu
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.position = heros.global_position + Vector3.UP * 0.95
	fumee.add_to_group("effets_sorts")
	monde.add_child(fumee)
	fumee.emitting = true
	monde.get_tree().create_timer(2.5, false).timeout.connect(fumee.queue_free)


# Elle s'ouvre d'un bout à l'autre, reste un instant, puis se referme.
static func _ouvrir(racine: Node3D, point: Vector3, vers: Vector3, penche: float, longueur: float,
		attente: float, teinte: Color) -> void:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = teinte
	matiere.roughness = 0.45
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	var entaille := MeshInstance3D.new()
	entaille.mesh = _formes()[randi() % FORMES]
	entaille.material_override = matiere
	entaille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	racine.add_child(entaille)
	entaille.global_transform = Transform3D(Basis.looking_at(vers) * Basis(Vector3.BACK, penche), point)
	entaille.scale = Vector3(0.02, longueur, longueur)
	var geste := entaille.create_tween()
	geste.tween_interval(maxf(attente, 0.001))
	geste.tween_property(entaille, "scale:x", longueur, 0.06).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	geste.tween_interval(0.35)
	geste.tween_property(entaille, "scale:y", 0.01, 0.25).set_ease(Tween.EASE_IN)
	geste.tween_callback(entaille.hide)


# Des gouttes fines, étirées dans leur course, qui retombent.
static func _goutter(racine: Node3D, point: Vector3, vers: Vector3, nombre: int, elan: float) -> void:
	var goutte := SphereMesh.new()
	goutte.radius = 0.011
	goutte.height = 0.05
	goutte.radial_segments = 5
	goutte.rings = 2
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = SANG
	matiere.roughness = 0.2
	goutte.material = matiere
	var gouttes := CPUParticles3D.new()
	gouttes.mesh = goutte
	gouttes.one_shot = true
	gouttes.explosiveness = 0.8
	gouttes.amount = maxi(nombre, 1)
	gouttes.lifetime = 0.7
	gouttes.direction = -vers + Vector3.UP * 0.7
	gouttes.spread = 45.0
	gouttes.initial_velocity_min = elan * 0.3
	gouttes.initial_velocity_max = elan
	gouttes.gravity = Vector3.DOWN * 14.0
	gouttes.scale_amount_min = 0.5
	gouttes.scale_amount_max = 1.5
	gouttes.particle_flag_align_y = true
	racine.add_child(gouttes)
	gouttes.global_position = point
	gouttes.emitting = true


# Des fentes de longueur 1, pointues aux deux bouts, aux bords déchirés. Toujours les
# mêmes d'une partie à l'autre.
static func _formes() -> Array[ArrayMesh]:
	if not _entailles.is_empty():
		return _entailles
	var tirage := RandomNumberGenerator.new()
	tirage.seed = 29
	for forme in FORMES:
		var outil := SurfaceTool.new()
		outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in PAS:
			var t := i / float(PAS - 1)
			var corps := pow(sin(t * PI), 0.7)
			var milieu := 0.07 * sin(t * PI * 1.6 + forme) + tirage.randf_range(-0.025, 0.025) * corps
			for cote: float in [1.0, -1.0]:
				outil.set_normal(Vector3.BACK)
				outil.add_vertex(Vector3(t - 0.5, milieu + cote * corps * tirage.randf_range(0.03, 0.075), 0.0))
		_entailles.append(outil.commit())
	return _entailles


static func _racine(monde: Node3D, nom: String) -> Node3D:
	var racine := Node3D.new()
	racine.name = nom
	racine.add_to_group("effets_sorts")
	monde.add_child(racine, true)
	monde.get_tree().create_timer(DUREE, false, true).timeout.connect(racine.queue_free)
	return racine
