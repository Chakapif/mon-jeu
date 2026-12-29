extends Node3D
## =============================================================================
## barriere_neant.gd — La barrière autour du Sorcier pendant son sort
## =============================================================================
## Un voile noir et violet, déchiré, que des éclairs parcourent, et des éclats de roche qui
## tournent autour. On voit le Sorcier au travers. Elle se fend et devient dorée une seconde
## (parer !), puis éclate. Toujours pareil. Elle n'arrête personne.
## Réglages : « barriere » dans decor.json. Matières : decor/barriere_*.gdshader.

const RocheTaillee := preload("res://scripts/boss_final/decor/roche_taillee.gd")
const VOILE := preload("res://scripts/boss_final/decor/barriere_voile.gdshader")
const ECLAT := preload("res://scripts/boss_final/decor/barriere_eclat.gdshader")
const BRUIT := preload("res://assets/boss_final/neant/bruit.png")
const RAYON := 0.75               # pour un corps de 1 m
const SE_DRESSE_S := 0.5
const LAMBEAUX_S := 0.22          # le voile se déchire
const LAMBEAUX_M := 2.4           # et s'ouvre, en fois sa taille
const ECLATS_VOLENT_S := 0.7      # les premiers sont au bord de la dalle en 0,35 s, comme EffetsSorts.explosion()
const FORMES := 3                 # d'éclats

## Vrai pendant la seconde où elle est dorée : c'est le moment de lever sa garde.
var a_parer := false

var _reglages: Dictionary = ReglagesBossFinal.lire("decor")["barriere"]
var _coque: Node3D                # les voiles et les éclats, à la taille du corps
var _voile: ShaderMaterial
var _eclat: ShaderMaterial
var _lumiere: OmniLight3D
var _tourne := 0.0
var _sacre := 0.0
var _anime: Tween


func _init() -> void:
	name = "Barriere"
	visible = false


func _ready() -> void:
	_voile = ShaderMaterial.new()
	_voile.shader = VOILE
	_eclat = ShaderMaterial.new()
	_eclat.shader = ECLAT
	_eclat.set_shader_parameter("roche", RocheTaillee.ROCHE)
	_eclat.set_shader_parameter("roche_relief", RocheTaillee.RELIEF)
	_eclat.set_shader_parameter("couleur_roche", Color(str(_reglages["roche"])))
	for matiere: ShaderMaterial in [_voile, _eclat]:
		matiere.set_shader_parameter("bruit", BRUIT)
		matiere.set_shader_parameter("eclair", Color(str(_reglages["eclair"])))
		matiere.set_shader_parameter("or", Color(str(_reglages["or"])))
		matiere.set_shader_parameter("souffle", 0.0)
	for nom: String in ["noir", "violet", "or_clair"]:
		_voile.set_shader_parameter(nom, Color(str(_reglages[nom])))
	_voile.set_shader_parameter("sol", -0.5 / RAYON)
	_coque = Node3D.new()
	add_child(_coque)
	for dedans: bool in [true, false]:  # le fond de la bulle, puis le devant : on voit son épaisseur
		var boule := SphereMesh.new()
		boule.radius = 1.0
		boule.height = 2.0
		boule.flip_faces = dedans
		boule.material = _voile
		var image := MeshInstance3D.new()
		image.mesh = boule
		image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		image.sorting_offset = -0.5 if dedans else 0.5
		_coque.add_child(image)
	for i in FORMES:
		_coque.add_child(_eclats(i, int(_reglages["eclats"]) / FORMES))
	_lumiere = OmniLight3D.new()
	_lumiere.omni_range = float(_reglages["lumiere_m"])
	_lumiere.omni_attenuation = 1.4
	add_child(_lumiere)
	_teinter(0.0)


# Répartis sur toute la hauteur, jamais sous le sol ; plus rares devant le visage du Sorcier.
func _eclats(forme: int, nombre: int) -> MultiMeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 40 + forme
	var eclat := RocheTaillee.maille(20 + forme, float(_reglages["eclat_taille"]))
	eclat.surface_set_material(0, _eclat)
	var lot := MultiMesh.new()
	lot.transform_format = MultiMesh.TRANSFORM_3D
	lot.use_custom_data = true
	lot.mesh = eclat
	lot.instance_count = nombre
	for i in lot.instance_count:
		var haut := lerpf(-0.6, 0.92, (i + hasard.randf()) / lot.instance_count)
		if haut > 0.05 and haut < 0.5 and hasard.randf() < 0.5:
			haut -= 0.55
		lot.set_instance_transform(i, Transform3D.IDENTITY)
		lot.set_instance_custom_data(i, Color(hasard.randf() * TAU, haut, hasard.randf_range(0.5, 1.2), hasard.randf()))
	var image := MultiMeshInstance3D.new()
	image.multimesh = lot
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.custom_aabb = AABB(Vector3.ONE * -12.0, Vector3.ONE * 24.0)  # la matière les place : Godot ne le sait pas
	return image


func _process(delta: float) -> void:
	if not visible:
		return
	_tourne += delta * lerpf(float(_reglages["tours_rad_s"]), float(_reglages["tours_rad_s"]) * 3.0, _sacre)
	for matiere: ShaderMaterial in [_voile, _eclat]:
		matiere.set_shader_parameter("tourne", _tourne)


func _teinter(sacre: float) -> void:
	_sacre = sacre
	for matiere: ShaderMaterial in [_voile, _eclat]:
		matiere.set_shader_parameter("sacre", sacre)
	_lumiere.light_color = Color(str(_reglages["eclair"])).lerp(Color(str(_reglages["or"])), sacre)
	_lumiere.light_energy = lerpf(float(_reglages["lumiere"]), float(_reglages["lumiere_or"]), sacre)


## Se dresse autour d'un corps de [param hauteur] mètres.
func dresser(hauteur: float) -> void:
	visible = true
	a_parer = false
	_teinter(0.0)
	_coque.position.y = hauteur / 2.0
	_lumiere.position.y = hauteur / 2.0
	_coque.scale = Vector3.ONE * 0.05
	_animer().tween_property(_coque, "scale", Vector3.ONE * hauteur * RAYON, SE_DRESSE_S) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_jouer("portail_grave_ouverture")


## Le signal de la parade.
func jaunir(duree: float) -> void:
	a_parer = true
	var anime := _animer().set_parallel()
	anime.tween_method(_teinter, _sacre, 1.0, minf(0.12, duree))
	anime.tween_property(_coque, "scale", _coque.scale * 1.15, duree)
	_jouer("barriere_boucle")


## Le voile part en lambeaux, et les éclats traversent la dalle au ras du sol, jusqu'à
## [param rayon] m : dorés si l'on pouvait parer, violets sinon.
func eclater(rayon: float) -> void:
	visible = false
	a_parer = false
	_projeter(rayon)
	_jouer("foudre_echo")


func _projeter(rayon: float) -> void:
	var reste := Node3D.new()
	reste.name = "Eclatement"
	get_parent().add_child(reste)
	reste.global_position = _coque.global_position
	var coque: Node3D = _coque.duplicate()
	coque.position = Vector3.ZERO
	reste.add_child(coque)
	# Ceux qui tournaient autour de lui, et tous ceux qu'elle fait en éclatant.
	for i in FORMES:
		coque.add_child(_eclats(FORMES + i, int(_reglages["eclats_projetes"]) / FORMES))
	var voile: ShaderMaterial = _voile.duplicate()
	var eclat: ShaderMaterial = _eclat.duplicate()
	eclat.set_shader_parameter("portee", rayon / coque.scale.x)
	var anime := reste.create_tween().set_parallel()
	for image: GeometryInstance3D in coque.get_children():
		if image is MeshInstance3D:
			image.material_override = voile
			anime.tween_property(image, "scale", Vector3.ONE * LAMBEAUX_M, LAMBEAUX_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		else:
			image.material_override = eclat
			image.custom_aabb = AABB(Vector3(-1.0, -0.1, -1.0) * 1.2 * rayon / coque.scale.x, Vector3(2.0, 0.2, 2.0) * 1.2 * rayon / coque.scale.x)
	anime.tween_property(voile, "shader_parameter/souffle", 1.0, LAMBEAUX_S).from(0.0)
	anime.tween_property(eclat, "shader_parameter/souffle", 1.0, ECLATS_VOLENT_S).from(0.0) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	# Sa lumière balaie la dalle avec eux.
	var lumiere: OmniLight3D = _lumiere.duplicate()
	reste.add_child(lumiere)
	lumiere.position = Vector3.ZERO
	anime.tween_property(lumiere, "omni_range", rayon, ECLATS_VOLENT_S * 0.5)
	anime.tween_property(lumiere, "light_energy", 0.0, ECLATS_VOLENT_S).from(_lumiere.light_energy * 1.6)
	anime.chain().tween_callback(reste.queue_free)


## Retirée sans éclat.
func effacer() -> void:
	visible = false
	a_parer = false


func _animer() -> Tween:
	if _anime != null:
		_anime.kill()
	_anime = create_tween()
	return _anime


func _jouer(son: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, global_position)
