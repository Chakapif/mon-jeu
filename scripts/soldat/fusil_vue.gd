extends Node3D
## =============================================================================
## fusil_vue.gd — Le fusil et les bras à l'écran, l'éclair, les douilles, les impacts
## =============================================================================
## Enfant de la caméra du soldat. Il ne fait que montrer. Le modèle, sa taille, sa place et les
## moments de son animation sont dans « modele » de l'arme (soldat_du_futur.json) : une seule
## animation, qui porte le repos, le tir et la recharge, bras compris ; on s'y place à la main.
##
## L'arme ne rentre pas dans les murs : ses matières sont dessinées tout près de l'œil
## (« z_clip_scale », « fov_override » de Godot), sans deuxième caméra.
## Le coût ne dépend pas de la cadence : trois maillages, une lampe sans ombre, un paquet de
## douilles, un de marques et un de poussière. Un tir ne crée aucun nœud.

const DOUILLES := 12
const MARQUES := 32
const ECLAIR_S := 0.045
## En courant, l'arme descend et se penche ; en tenant une grenade aussi, la main gauche la lâche.
const COURSE := Vector3(-0.05, -0.07, 0.03)
const GRENADE := Vector3(0.05, -0.12, 0.05)

var _soldat: Node
var _arme: Node3D         # l'arme et les bras, sans les douilles ni les marques
var _fiche := {}          # « modele » de l'arme
var _gestes: AnimationPlayer
var _hanche := Vector3.ZERO
var _oeil := Vector3.ZERO  # le viseur de l'arme au milieu de l'écran
var _depuis_tir := INF
var _depuis_leve := INF
var _lance := 0.0         # la main gauche tient une grenade, de 0 à 1
var _eclair: MeshInstance3D
var _lampe: OmniLight3D
var _reste_eclair := 0.0
var _coup := 0.0          # recul de l'arme, de 1 à 0
var _balance := 0.0
var _secoue := 0.0        # l'arme qui accuse le chargeur ou la culasse
var _douilles: MultiMeshInstance3D
var _vols: Array = []     # [position, vitesse, tour, âge] de chaque douille
var _douille := 0
var _marques: MultiMeshInstance3D
var _marque := 0
var _poussiere: GPUParticles3D


func _init(soldat: Node) -> void:
	name = "Fusil"
	_soldat = soldat


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_poser_le_modele()
	_creer_l_eclair()
	_creer_les_douilles()
	_creer_les_marques()
	_creer_la_poussiere()
	_soldat.leve.connect(_sur_leve)
	_soldat.baisse.connect(_sur_baisse)
	_soldat.tire.connect(_sur_tir)
	_soldat.temps_de_recharge.connect(_sur_temps)
	_sur_baisse()


# Ses matières se dessinent tout près de l'œil.
func _poser_le_modele() -> void:
	_fiche = _soldat.reglages["fusil"]["modele"]
	_hanche = _point("hanche")
	_oeil = _point("oeil")
	_arme = (load(_fiche["scene"]) as PackedScene).instantiate() as Node3D
	_arme.rotation.y = PI  # il regarde vers +Z
	_arme.scale = Vector3.ONE * float(_fiche["echelle"])
	add_child(_arme)
	for maille: MeshInstance3D in _arme.find_children("*", "MeshInstance3D", true, false):
		maille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Les gestes sortent les bras de la boîte de la pose de départ.
		maille.extra_cull_margin = 4.0
		for i in maille.mesh.get_surface_count():
			var matiere := maille.get_active_material(i)
			if matiere is BaseMaterial3D:
				maille.set_surface_override_material(i, _pres_de_l_oeil(matiere.duplicate()))
	_gestes = _arme.find_children("*", "AnimationPlayer", true, false)[0]
	_gestes.play(_gestes.get_animation_list()[0])
	_gestes.pause()


func _point(cle: String) -> Vector3:
	var p: Array = _fiche[cle]
	return Vector3(p[0], p[1], p[2])


func _pres_de_l_oeil(matiere: BaseMaterial3D) -> BaseMaterial3D:
	matiere.use_z_clip_scale = true
	matiere.z_clip_scale = 0.12
	matiere.use_fov_override = true
	matiere.fov_override = 62.0
	return matiere


## La grenade qui vole, et rien d'autre : une petite forme sombre.
static func grenade() -> Node3D:
	var forme := MeshInstance3D.new()
	var maille := CapsuleMesh.new()
	maille.radius = 0.045
	maille.height = 0.13
	maille.radial_segments = 10
	maille.rings = 3
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.17, 0.19, 0.12)
	matiere.roughness = 0.7
	maille.material = matiere
	forme.mesh = maille
	return forme


func _sur_leve() -> void:
	visible = true
	_marques.visible = true
	_coup = 0.0
	_depuis_tir = INF
	_depuis_leve = 0.0
	position = _hanche + Vector3(0, -0.25, 0)
	set_process(true)


func _sur_baisse() -> void:
	visible = false
	_marques.visible = false
	_secoue = 0.0
	_douilles.visible = false
	_eclair.visible = false
	_lampe.visible = false
	for vol: Array in _vols:
		vol[3] = INF
	set_process(false)


func _process(delta: float) -> void:
	var but := _hanche + COURSE if _soldat.court() else _hanche.lerp(_oeil, smoothstep(0.0, 1.0, _soldat.part_visee))
	var tour := Vector3(-0.35, 0.5, 0.25) if _soldat.court() else Vector3.ZERO
	# Le pas : l'arme se balance, l'image jamais.
	var allure: float = _soldat._joueur.velocity.length() if _soldat._joueur.is_on_floor() else 0.0
	_balance += delta * clampf(allure, 0.0, 12.0) * 1.1
	var ampleur: float = clampf(allure / 10.0, 0.0, 1.0) * 0.012 * (1.0 - 0.85 * _soldat.part_visee)
	but += Vector3(sin(_balance) * ampleur, -absf(cos(_balance)) * ampleur, 0.0)
	_coup = maxf(_coup - delta * 9.0, 0.0)
	but.z += _coup * 0.035
	tour.x += _coup * 0.03
	_secoue = maxf(_secoue - delta * 8.0, 0.0)
	_lance = move_toward(_lance, float(_soldat.grenade_en_main()), delta * 6.0)
	but += GRENADE * smoothstep(0.0, 1.0, _lance)
	_depuis_tir += delta
	_depuis_leve += delta
	_gestes.seek(_moment(), true)
	but.y -= _secoue * 0.012
	tour.x -= _secoue * 0.05
	position = position.lerp(but, clampf(delta * 18.0, 0.0, 1.0))
	rotation = rotation.lerp(tour, clampf(delta * 14.0, 0.0, 1.0))
	_arme.visible = not _soldat.dans_la_lunette()
	if _reste_eclair > 0.0:
		_reste_eclair -= delta
		_lampe.visible = _reste_eclair > 0.0
	_eclair.visible = _lampe.visible and _arme.visible
	_faire_voler_les_douilles(delta)


func _sur_tir(arrivee: Vector3, normale: Vector3, touche: Node3D, _tete: bool) -> void:
	_coup = 1.0
	_depuis_tir = 0.0
	_reste_eclair = ECLAIR_S
	_eclair.rotation.z = randf() * TAU
	_eclair.scale = Vector3.ONE * randf_range(0.8, 1.25)
	_eclair.visible = true
	_lampe.visible = true
	_ejecter()
	if touche == null and normale != Vector3.ZERO:
		_marquer(arrivee, normale)


# Où en est l'animation de l'arme, en secondes : la recharge, le tir, l'arme
# qu'il sort, ou le repos.
func _moment() -> float:
	if _soldat.recharge > 0.0:
		return lerpf(_fiche["recharge"][0], _fiche["recharge"][1], _soldat.part_de_recharge())
	var tir: float = _fiche["tir"][0] + _depuis_tir
	if tir < _fiche["tir"][1]:
		return tir
	var sortie: float = _fiche["sortir"][0] + _depuis_leve
	return sortie if sortie < _fiche["sortir"][1] else float(_fiche["repos"])


func _sur_temps(lequel: String) -> void:
	_secoue = 1.0 if lequel != "chargeur_retire" else 0.4


# --- Ce qui bouge --------------------------------------------------------------------------

func _ejecter() -> void:
	var sens := global_basis * Vector3(randf_range(1.6, 2.4), randf_range(1.2, 1.9), randf_range(-0.2, 0.4))
	_vols[_douille] = [global_transform * _point("ejection"), sens, randf() * TAU, 0.0]
	_douille = (_douille + 1) % DOUILLES
	_douilles.visible = true


func _faire_voler_les_douilles(delta: float) -> void:
	if not _douilles.visible:
		return
	var une := false
	for i in DOUILLES:
		var vol: Array = _vols[i]
		vol[3] += delta
		if vol[3] > 0.7:
			_douilles.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		une = true
		vol[1] += Vector3.DOWN * 9.8 * delta
		vol[0] += vol[1] * delta
		_douilles.multimesh.set_instance_transform(i,
			Transform3D(Basis.from_euler(Vector3(vol[3] * 21.0, vol[2], vol[3] * 13.0)), vol[0]))
	_douilles.visible = une


func _marquer(point: Vector3, normale: Vector3) -> void:
	var haut := Vector3.UP if absf(normale.y) < 0.95 else Vector3.RIGHT
	var base := Basis.looking_at(-normale, haut).rotated(normale, randf() * TAU)
	_marques.multimesh.set_instance_transform(_marque, Transform3D(base, point + normale * 0.012))
	_marque = (_marque + 1) % MARQUES
	for i in 4:
		_poussiere.emit_particle(Transform3D(Basis(), point), (normale + Vector3(randf() - 0.5, randf() * 0.6, randf() - 0.5)) * randf_range(0.8, 2.2),
			Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)


# --- Les formes ------------------------------------------------------------------------------

func _matiere(couleur: Color, rugueux: float, metal: float) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = couleur
	matiere.roughness = rugueux
	matiere.metallic = metal
	return _pres_de_l_oeil(matiere) as StandardMaterial3D


static func _tube(rayon: float, longueur: float) -> Mesh:
	var maille := CylinderMesh.new()
	maille.top_radius = rayon
	maille.bottom_radius = rayon
	maille.height = longueur
	maille.radial_segments = 14
	maille.rings = 1
	return maille


func _creer_l_eclair() -> void:
	var carre := QuadMesh.new()
	carre.size = Vector2(0.14, 0.14)
	var lueur := GradientTexture2D.new()
	lueur.fill = GradientTexture2D.FILL_RADIAL
	lueur.fill_from = Vector2(0.5, 0.5)
	lueur.fill_to = Vector2(0.5, 0.0)
	lueur.width = 64
	lueur.height = 64
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	degrade.colors = PackedColorArray([Color(1, 1, 0.92), Color(1, 0.82, 0.45), Color(0.75, 0.3, 0.06, 0.45), Color(0, 0, 0, 0)])
	lueur.gradient = degrade
	var matiere := _matiere(Color.WHITE, 1.0, 0.0)
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.albedo_texture = lueur
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_eclair = MeshInstance3D.new()
	_eclair.mesh = carre
	_eclair.material_override = matiere
	_eclair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eclair.position = _point("bouche")
	add_child(_eclair)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(1.0, 0.76, 0.42)
	_lampe.light_energy = 3.2
	_lampe.omni_range = 18.0
	_lampe.omni_attenuation = 1.4
	_lampe.shadow_enabled = false
	_lampe.position = _point("bouche") + Vector3(0, 0.03, -0.1)
	add_child(_lampe)


func _creer_les_douilles() -> void:
	var laiton := StandardMaterial3D.new()
	laiton.albedo_color = Color(0.72, 0.52, 0.22)
	laiton.metallic = 0.9
	laiton.roughness = 0.35
	var maille := _tube(0.0045, 0.022) as CylinderMesh
	maille.radial_segments = 6
	maille.material = laiton
	_douilles = _paquet(maille, DOUILLES)
	for i in DOUILLES:
		_vols.append([Vector3.ZERO, Vector3.ZERO, 0.0, INF])


func _creer_les_marques() -> void:
	var carre := QuadMesh.new()
	carre.size = Vector2(0.09, 0.09)
	var rond := GradientTexture2D.new()
	rond.fill = GradientTexture2D.FILL_RADIAL
	rond.fill_from = Vector2(0.5, 0.5)
	rond.fill_to = Vector2(0.5, 0.0)
	rond.width = 32
	rond.height = 32
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	degrade.colors = PackedColorArray([Color(0.02, 0.02, 0.02, 0.95), Color(0.06, 0.055, 0.05, 0.75), Color(0.1, 0.09, 0.08, 0.0)])
	rond.gradient = degrade
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_texture = rond
	matiere.roughness = 1.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	carre.material = matiere
	_marques = _paquet(carre, MARQUES)


# Dans le monde, pas dans la main : le paquet ne suit pas la caméra.
func _paquet(maille: Mesh, nombre: int) -> MultiMeshInstance3D:
	var paquet := MultiMesh.new()
	paquet.transform_format = MultiMesh.TRANSFORM_3D
	paquet.mesh = maille
	paquet.instance_count = nombre
	for i in nombre:
		paquet.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	var noeud := MultiMeshInstance3D.new()
	noeud.multimesh = paquet
	noeud.top_level = true
	noeud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	noeud.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(noeud)
	noeud.global_transform = Transform3D.IDENTITY  # ni la place ni la taille de l'arme
	return noeud


func _creer_la_poussiere() -> void:
	var grain := QuadMesh.new()
	grain.size = Vector2(0.07, 0.07)
	var matiere := StandardMaterial3D.new()
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.albedo_color = Color(0.42, 0.38, 0.32, 0.55)
	matiere.roughness = 1.0
	grain.material = matiere
	var regle := ParticleProcessMaterial.new()
	regle.gravity = Vector3(0, -5, 0)
	regle.damping_min = 1.0
	regle.damping_max = 2.5
	regle.scale_min = 0.5
	regle.scale_max = 1.3
	_poussiere = GPUParticles3D.new()
	_poussiere.amount = 64
	_poussiere.lifetime = 0.5
	_poussiere.emitting = false
	_poussiere.local_coords = false
	_poussiere.process_material = regle
	_poussiere.draw_pass_1 = grain
	_poussiere.top_level = true
	_poussiere.scale = Vector3.ONE
	_poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_poussiere.visibility_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(_poussiere)
