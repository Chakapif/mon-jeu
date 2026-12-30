extends Node3D
## =============================================================================
## tombe_ouverte.gd — La terre s'ouvre sous un mort qui se relève
## =============================================================================
## De vraies mottes, en volume : elles se soulèvent du milieu vers le bord et basculent vers
## l'extérieur ; une lueur couve au fond, et deux mains d'os percent. Posée par
## signes_necromancien.gd, qui la mène comme une zone d'annonce : suivre(part), puis frapper()
## ou annuler(). Elle ne blesse pas : rien à esquiver.

const SQUELETTE := preload("res://assets/creatures/squelettes/squelette-epee.glb")
## De vraies petites pierres du décor : habillées de terre, ce sont des mottes.
const FORMES := [preload("res://assets/nature/caillou_a.glb"), preload("res://assets/nature/caillou_b.glb"),
	preload("res://assets/nature/caillou_c.glb")]
const TERRE := preload("res://assets/matieres/terre.webp")
const TERRE_RELIEF := preload("res://assets/matieres/terre_relief.webp")
const RAYON := 0.9
const COURONNES := [[10, 0.14, 0.34, 0.17], [15, 0.36, 0.62, 0.24], [18, 0.62, 0.92, 0.28]]  # combien, de, à (m), taille (m)
const MAINS_M := 0.42   # au plus haut, au-dessus du sol
const SAUTE_S := 0.45   # le mort sort : les mottes roulent de côté
const RESTE_S := 1.0
const RENTRE_S := 0.8

## Comme une zone (effet_zone.gd) : de quoi mesurer la poussière.
var portee := RAYON

var _mottes: Array = []  # [place, sens, taille, début, penche, tour, dessin, rang, centrage, allure]
var _fond: MeshInstance3D
var _lampe: OmniLight3D
var _bras: Node3D
var _mains := 0.0       # hauteur des poignets dans le modèle, bras levés
var _part := 0.0
var _age := -1.0        # secondes depuis que le mort est sorti
var _rentre := false    # le sort est coupé
static var _terre: StandardMaterial3D
static var _noire: StandardMaterial3D
static var _mailles: Array = []  # [maillage, de quoi le ramener à 1 m, centré]


## [param relief] : Callable(point du monde) -> hauteur du sol (effet_zone.gd).
func ouvrir(ou: Vector3, relief: Callable, lueur: Color) -> void:
	top_level = true
	global_position = ou
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placé à chaque image
	_preparer_les_matieres()
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash(ou.snapped(Vector3.ONE * 0.1))
	var tas: Array = []
	for forme in FORMES:
		tas.append([])
	for couronne: Array in COURONNES:
		for i in int(couronne[0]):
			var sens := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + hasard.randf_range(-0.35, 0.35)) / float(couronne[0]))
			var loin := hasard.randf_range(couronne[1], couronne[2])
			var place := sens * loin
			place.y = float(relief.call(ou + place)) - ou.y
			tas[hasard.randi() % tas.size()].append([place, sens, float(couronne[3]) * hasard.randf_range(0.7, 1.25),
				0.6 * loin / RAYON, hasard.randf_range(0.35, 0.95), hasard.randf() * TAU])
	for forme in tas.size():
		var dessin := MultiMeshInstance3D.new()
		dessin.multimesh = MultiMesh.new()
		dessin.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		dessin.multimesh.use_colors = true
		dessin.multimesh.mesh = _mailles[forme][0]
		dessin.multimesh.instance_count = tas[forme].size()
		dessin.material_override = _terre
		dessin.custom_aabb = AABB(Vector3(-1.6, -0.8, -1.6), Vector3(3.2, 2.4, 3.2))
		add_child(dessin)
		for rang in tas[forme].size():
			var clair := hasard.randf_range(0.5, 1.15)
			dessin.multimesh.set_instance_color(rang, Color(clair * hasard.randf_range(0.94, 1.06), clair, clair * hasard.randf_range(0.9, 1.04)))
			var allure := Vector3(hasard.randf_range(0.75, 1.3), hasard.randf_range(0.6, 1.05), hasard.randf_range(0.75, 1.3))
			_mottes.append(tas[forme][rang] + [dessin.multimesh, rang, _mailles[forme][1], allure])
	_fond = MeshInstance3D.new()  # la terre noire du trou
	_fond.mesh = _mailles[0][0]
	_fond.material_override = _noire
	_fond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fond)
	# La lueur n'éclaire que le trou, le pied des mottes et les mains.
	_lampe = OmniLight3D.new()
	_lampe.light_color = lueur
	_lampe.omni_range = 0.7
	_lampe.omni_attenuation = 1.4
	_lampe.light_specular = 0.2
	_lampe.light_energy = 0.0
	add_child(_lampe)
	_preparer_les_bras(hasard)
	_placer()


static func _preparer_les_matieres() -> void:
	if _terre != null:
		return
	_terre = StandardMaterial3D.new()
	_terre.albedo_texture = TERRE
	_terre.albedo_color = Color(0.52, 0.56, 0.67)  # l'image est rousse : ce bleu la ramène au brun-gris du sol
	_terre.vertex_color_use_as_albedo = true  # chaque motte a son ton
	_terre.normal_enabled = true
	_terre.normal_texture = TERRE_RELIEF
	_terre.normal_scale = 1.6
	_terre.uv1_triplanar = true
	_terre.uv1_scale = Vector3.ONE * 1.8
	_terre.roughness = 1.0
	_terre.metallic_specular = 0.05
	_noire = _terre.duplicate()
	_noire.albedo_color = Color(0.2, 0.21, 0.25)
	_noire.vertex_color_use_as_albedo = false
	for forme: PackedScene in FORMES:
		var modele := forme.instantiate()
		var maillage: Mesh = (modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		var boite := maillage.get_aabb()
		var un_metre := 1.0 / boite.get_longest_axis_size()
		_mailles.append([maillage, Transform3D(Basis.from_scale(Vector3.ONE * un_metre), -boite.get_center() * un_metre)])
		modele.free()


# Les deux bras du squelette réaliste, sans le reste, levés à la verticale.
func _preparer_les_bras(hasard: RandomNumberGenerator) -> void:
	_bras = SQUELETTE.instantiate()
	add_child(_bras)
	_bras.rotation.y = hasard.randf() * TAU
	for lecteur in _bras.find_children("*", "AnimationPlayer", true, false):
		lecteur.free()
	for maille: MeshInstance3D in _bras.find_children("*", "MeshInstance3D", true, false):
		maille.visible = String(maille.name).begins_with("Bras")
	var os: Skeleton3D = _bras.find_children("*", "Skeleton3D", true, false)[0]
	for cote: Array in [["l", 1.0], ["r", -1.0]]:
		var ecart := hasard.randf_range(0.05, 0.3) * float(cote[1])
		_diriger(os, "upperarm.%s" % cote[0], "lowerarm.%s" % cote[0], Vector3(ecart, 1.0, 0.1))
		_diriger(os, "lowerarm.%s" % cote[0], "wrist.%s" % cote[0], Vector3(-ecart, 1.0, hasard.randf_range(-0.3, 0.3)))
	var poignet := os.global_transform * os.get_bone_global_pose(os.find_bone("wrist.l")).origin
	_mains = _bras.to_local(poignet).y


static func _diriger(os: Skeleton3D, de: String, a: String, vers: Vector3) -> void:
	var ici := os.find_bone(de)
	var pose := os.get_bone_global_pose(ici)
	var sens := (os.get_bone_global_pose(os.find_bone(a)).origin - pose.origin).normalized()
	var parent := os.get_bone_global_pose(os.get_bone_parent(ici)).basis
	os.set_bone_pose_rotation(ici, (parent.inverse() * Basis(Quaternion(sens, vers.normalized())) * pose.basis).get_rotation_quaternion())


func suivre(part: float) -> void:
	_part = part
	_placer()


## Le mort est dehors : ses mains ne sont plus les nôtres.
func frapper() -> void:
	_part = 1.0
	_age = 0.0
	_bras.visible = false


## Le sort est coupé : la terre se recouche.
func annuler() -> void:
	_rentre = true


func _process(delta: float) -> void:
	if _rentre:
		_part = maxf(_part - delta * 2.5, 0.0)
		_placer()
		if _part <= 0.0:
			queue_free()
	elif _age >= 0.0:
		_age += delta
		_placer()
		if _age > SAUTE_S + RESTE_S + RENTRE_S:
			queue_free()


func _placer() -> void:
	var saut := clampf(_age / SAUTE_S, 0.0, 1.0)
	var enfonce := smoothstep(0.0, 1.0, (_age - SAUTE_S - RESTE_S) / RENTRE_S)
	for motte: Array in _mottes:
		var taille: float = motte[2]
		var leve := smoothstep(motte[3], minf(motte[3] + 0.4, 1.0), _part)
		var tremble := 0.012 * sin(_part * 90.0 + motte[5] * 7.0) * leve * (1.0 - saut)
		var place: Vector3 = motte[0] + motte[1] * (0.1 * leve + 0.32 * saut)
		place.y += lerpf(-0.75, 0.22, leve) * taille + tremble + 0.9 * saut * (1.0 - saut) - enfonce * taille * 1.2
		var bascule := Basis(Vector3.UP.cross(motte[1]).normalized(), motte[4] * leve + 1.1 * saut)
		motte[6].set_instance_transform(motte[7], Transform3D(
			(bascule * Basis(Vector3.UP, motte[5])).scaled_local(motte[9] * taille), place) * motte[8])
	_fond.transform = Transform3D(Basis.from_scale(Vector3(1.5, 0.2, 1.5)),
		Vector3(0.0, lerpf(-0.14, -0.01, _part) - 0.25 * enfonce, 0.0)) * _mailles[0][1]
	_lampe.position.y = lerpf(-0.05, 0.05, _part)
	_lampe.light_energy = 0.8 * smoothstep(0.15, 0.9, _part) * (1.0 - saut)
	_bras.position.y = lerpf(-0.35, MAINS_M, smoothstep(0.4, 1.0, _part)) + 0.02 * sin(_part * 60.0) - _mains
