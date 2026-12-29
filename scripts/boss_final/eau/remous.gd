extends Node3D
## =============================================================================
## remous.gd — L'eau là où le Kraken va frapper, puis le coup
## =============================================================================
##   var remous := Remous.new("esquiver", rayon)   # « parer », ou « aucun » : rien à faire
##   remous.montrer(part, delta)                   # de 0 au début de l'annonce à 1 au coup
##   remous.frapper()                              # le choc ; il s'efface ensuite tout seul
##   remous.lacher()                               # pas de choc : il se défait
## À esquiver : l'eau s'enroule, noircit et se vide de ses bulles, aspirées vers le milieu ;
## de la braise court sur son bord déchiré. À parer : un filet de lumière dorée se referme.
## Purement visuel : coups.gd dit qui est touché.

const TORD := preload("res://scripts/boss_final/eau/remous.gdshader")
const BULLES := preload("res://scripts/boss_final/eau/bulles_du_remous.gdshader")
const ECUME := preload("res://scripts/boss_final/eau/ecume.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const FUMEE := preload("res://assets/effets/unity_labs/fumee_8x8.webp")
const GESTES := {"aucun": 0, "esquiver": 1, "parer": 2}
const COULEURS := {"aucun": "9fd8e8", "esquiver": "d8561c", "parer": "f2cf90"}
const NUAGES := 18
const NOMBRE_DE_BULLES := 220
const APRES_S := 1.6     # le choc, jusqu'à la dernière bulle
const DEFAIT_S := 0.4

var rayon := 5.0

var _geste := "esquiver"
var _matieres: Array[ShaderMaterial] = []
var _sphere: MeshInstance3D
var _cours := 0.0        # l'eau tourne de plus en plus vite : le temps, avancé par nous
var _age := -1.0
var _defait := -1.0
var _lampe: OmniLight3D


func _init(geste: String, combien: float) -> void:
	_geste = geste
	rayon = combien


func _ready() -> void:
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.radial_segments = 48
	boule.rings = 24
	_sphere = MeshInstance3D.new()
	_sphere.mesh = boule
	var eau := _matiere(TORD, 0)
	eau.set_shader_parameter("pas_encre", int(ReglagesBossFinal.lire("eau")["remous"]["pas_encre"]))
	_sphere.material_override = eau
	_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sphere)
	_semer(NUAGES, ECUME, 1).set_shader_parameter("planche", FUMEE)
	_semer(NOMBRE_DE_BULLES, BULLES, 2)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(COULEURS[_geste])
	_lampe.omni_range = rayon * 2.2
	_lampe.light_energy = 0.0
	add_child(_lampe)
	montrer(0.0, 0.0)


## [param large] : jusqu'où va l'eau agitée, maintenant ; sinon, tout le rayon.
func montrer(part: float, delta: float, large := rayon) -> void:
	_cours += delta * lerpf(0.35, 1.6, part * part)
	_regler("part", part)
	_regler("cours", _cours)
	_regler("rayon", large)
	_sphere.scale = Vector3.ONE * large
	_lampe.light_energy = (2.2 if _geste == "parer" else 0.6) * part


func frapper() -> void:
	if not fini():
		_age = 0.0


func lacher() -> void:
	if not fini():
		_defait = 0.0


func fini() -> bool:
	return _age >= 0.0 or _defait >= 0.0


func _process(delta: float) -> void:
	if _age >= 0.0:
		_age += delta
		_regler("age", _age)
		_sphere.scale = Vector3.ONE * rayon * lerpf(0.35, 1.5, 1.0 - exp(-_age * 7.0))
		_sphere.visible = _age < 0.7
		_lampe.light_energy = 5.0 * exp(-_age * 6.0)
		if _age > APRES_S:
			queue_free()
	elif _defait >= 0.0:
		_defait += delta
		_regler("reste", maxf(1.0 - _defait / DEFAIT_S, 0.0))
		_lampe.light_energy = move_toward(_lampe.light_energy, 0.0, delta * 8.0)
		if _defait > DEFAIT_S:
			queue_free()


func _regler(nom: String, valeur: float) -> void:
	for matiere in _matieres:
		matiere.set_shader_parameter(nom, valeur)


func _matiere(shader: Shader, rang: int) -> ShaderMaterial:
	var une := ShaderMaterial.new()
	une.shader = shader
	une.render_priority = rang
	une.set_shader_parameter("bruit", BRUIT)
	une.set_shader_parameter("geste", GESTES[_geste])
	une.set_shader_parameter("couleur", Color(COULEURS[_geste]))
	_matieres.append(une)
	return une


func _semer(nombre: int, shader: Shader, rang: int) -> ShaderMaterial:
	var semis := MultiMesh.new()
	semis.transform_format = MultiMesh.TRANSFORM_3D
	semis.use_custom_data = true
	semis.mesh = QuadMesh.new()
	semis.instance_count = nombre
	for i in nombre:
		# Une direction au hasard, égale de tous les côtés.
		var sens := Vector3(randfn(0.0, 1.0), randfn(0.0, 1.0), randfn(0.0, 1.0)).normalized()
		semis.set_instance_transform(i, Transform3D(Basis.IDENTITY, sens))
		semis.set_instance_custom_data(i, Color(randf(), randf(), randf(), (i + randf()) / nombre))
	var image := MultiMeshInstance3D.new()
	image.multimesh = semis
	image.material_override = _matiere(shader, rang)
	image.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	image.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(rayon * 2.0 + 4.0)
	add_child(image)
	return image.material_override
