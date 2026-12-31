class_name Dechirure
extends Node3D
## =============================================================================
## dechirure.gd — Une force déchire le corps du Sorcier par ses fissures
## =============================================================================
## Chacune avec sa matière : la foudre et la roche qu'elle vitrifie, la brume et ses plumes, le
## sable, l'eau noire et son écume, le feu et ses braises. Des dessins seulement, aucune règle.
##     Dechirure.sortir(parent, "eau", lieu, dehors, 3.0)
##     dechirure.avaler(foyer, part)      la sphère noire prend ce qui flotte encore
## Durées et quantités : « dechirure » de ossature.json.

const Bouffees := preload("res://scripts/boss_final/ossature/bouffees.gd")
const Coulee := preload("res://scripts/boss_final/ossature/coulee_d_eau.gd")

var _reglages: Dictionary
var _dehors := Vector3.UP
var _taille := 1.0                         # celle du Sorcier, en mètres
var _eclats: Array[EclatsElement] = []


## [param lieu] : d'où elle sort, dans le monde ; [param dehors] : de quel côté.
static func sortir(parent: Node3D, esprit: String, lieu: Vector3, dehors: Vector3, taille: float) -> Dechirure:
	var elle := Dechirure.new()
	elle.name = "Dechirure_" + esprit
	elle._reglages = ReglagesBossFinal.lire("ossature")["dechirure"][esprit]
	elle._dehors = dehors
	elle._taille = taille
	parent.add_child(elle)
	elle.global_position = lieu
	elle._eclater(esprit)
	return elle


func avaler(foyer: Vector3, part: float) -> void:
	for eclats in _eclats:
		eclats.avaler(foyer, part)


func _eclater(esprit: String) -> void:
	_eclairer(Color(_reglages["lumiere"]))
	_eclats.append(EclatsElement.jaillir(self, str(_reglages.get("eclats_en", esprit)), global_position, _taille * float(_reglages["portee"]),
		EclatsElement.SANS_FIN, int(_reglages["eclats"]), _dehors, float(_reglages["taille"])))
	match esprit:
		"foudre":
			_foudroyer()
		"air":
			_souffler()
		"terre":
			_ensabler()
		"eau":
			_deferler()
		"feu":
			_embraser()


func _eclairer(couleur: Color) -> void:
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.omni_range = _taille * 4.0
	add_child(lampe)
	lampe.position = _dehors * _taille * 0.3
	var elle := lampe.create_tween()
	elle.tween_property(lampe, "light_energy", 0.0, float(_reglages["lumiere_s"])).from(float(_reglages["force"]))
	elle.tween_callback(lampe.queue_free)


# Des éclairs partent de lui dans tous les sens, l'un après l'autre.
func _foudroyer() -> void:
	var suite := create_tween()
	for i in int(_reglages["eclairs"]):
		suite.tween_callback(func() -> void:
			var vers := (_dehors + Vector3(randfn(0, 1), randfn(0, 0.8), randfn(0, 1)) * 0.7).normalized()
			Bouffees.eclair(self, global_position, global_position + vers * _taille * randf_range(1.2, 2.2), _taille * 0.09))
		suite.tween_interval(float(_reglages["ecart_s"]))


# Un tourbillon de brume s'ouvre autour de lui.
func _souffler() -> void:
	var tourbillon := Node3D.new()
	add_child(tourbillon)
	var duree := float(_reglages["vent_s"])
	var brume := Bouffees.souffler(tourbillon, _poudre(float(_reglages["brume"]) * 0.4, float(_reglages["brume"])), int(_reglages["nuages"]), duree, Vector2(0.25, 0.6) * _taille)
	brume.local_coords = true  # il tourne : elle tourne avec lui
	brume.explosiveness = 0.8
	brume.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	brume.emission_ring_axis = Vector3.UP
	brume.emission_ring_height = _taille * 1.3
	brume.emission_ring_radius = _taille * 0.5
	brume.emission_ring_inner_radius = _taille * 0.25
	brume.direction = Vector3.UP
	brume.initial_velocity_max = _taille * 0.6
	var vie := tourbillon.create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	var filets := Bouffees.tourbillon(tourbillon, Color(_reglages["clair"]), 1.8)
	filets.scale = Vector3(0.7, 0.55, 0.7) * _taille
	var voile := filets.material_override as ShaderMaterial
	# Posé d'abord, à sa valeur du moment : Godot n'anime pas un réglage jamais posé.
	if voile.get_shader_parameter("opacite") == null:
		voile.set_shader_parameter("opacite", RenderingServer.shader_get_parameter_default(voile.shader.get_rid(), "opacite"))
	vie.tween_property(voile, "shader_parameter/opacite", 0.0, duree * 0.4).set_delay(duree * 0.6)
	vie.tween_property(tourbillon, "scale", Vector3(1.6, 1.1, 1.6), duree).from(Vector3(0.6, 0.9, 0.6))
	vie.tween_property(tourbillon, "rotation:y", float(_reglages["tours"]) * TAU, duree)
	vie.chain().tween_callback(tourbillon.queue_free)


# Le sable coule de ses fissures et s'envole en nuages.
func _ensabler() -> void:
	var nuage := Bouffees.souffler(self, _poudre(0.85), int(_reglages["nuages"]), 1.4, Vector2(0.35, 0.8) * _taille)
	nuage.explosiveness = 0.75
	nuage.direction = _dehors
	nuage.spread = 70.0
	nuage.initial_velocity_min = _taille * 0.5
	nuage.initial_velocity_max = _taille * 1.7
	nuage.damping_min = _taille * 1.2
	nuage.damping_max = _taille * 1.6
	nuage.gravity = Vector3.DOWN * 1.5
	# Les grains, tout petits.
	_eclats.append(EclatsElement.jaillir(self, "terre", global_position, _taille * float(_reglages["portee"]) * 1.2,
		EclatsElement.SANS_FIN, int(_reglages["grains"]), _dehors, 0.18))


# Le feu le vide d'un coup : une boule au milieu, des flammes qui partent, puis les braises.
func _embraser() -> void:
	var boule := Bouffees.planche(Bouffees.EXPLOSION, Vector2(5, 5), 1.0)
	boule.set_shader_parameter("suie", 0.25)
	boule.set_shader_parameter("energie", 1.6)
	Bouffees.souffler(self, boule, 1, float(_reglages["boule_s"]), Vector2.ONE * _taille * 1.7).spread = 0.0
	var petites := Bouffees.souffler(self, boule, 6, float(_reglages["boule_s"]) * 0.8, Vector2(0.5, 0.95) * _taille)
	petites.initial_velocity_min = _taille * 0.8
	petites.initial_velocity_max = _taille * 1.6
	petites.damping_min = _taille * 1.5
	petites.damping_max = _taille * 2.0
	var flammes := Bouffees.souffler(self, Bouffees.planche(Bouffees.FLAMME, Vector2(16, 4), 0.3), int(_reglages["flammes"]), 0.9, Vector2(0.3, 0.75) * _taille)
	flammes.explosiveness = 0.6
	flammes.initial_velocity_min = _taille * 0.4
	flammes.initial_velocity_max = _taille * 1.2
	flammes.gravity = Vector3.UP * _taille * 0.6
	flammes.angle_max = 25.0
	flammes.angle_min = -25.0


# L'eau noire crève l'armure : des jets lourds qui retombent, et leur écume.
func _deferler() -> void:
	for i in int(_reglages["jets"]):
		var vers := (_dehors + Vector3(randfn(0, 1), randf_range(0.0, 1.6), randfn(0, 1)) * 0.5).normalized()
		Coulee.jaillir(self, _taille * randf_range(0.008, 0.03), _reglages, global_position,
			vers * _taille * randf_range(0.8, 2.4), float(_reglages["jets_s"]) * randf_range(0.8, 1.2))
	var ecume := Bouffees.souffler(self, Bouffees.poudre([_reglages["noire"], _reglages["milieu"], _reglages["ecume"]], 0.55),
		int(_reglages["nuages"]), 0.8, Vector2(0.05, 0.2) * _taille)
	ecume.explosiveness = 0.7
	ecume.direction = _dehors
	ecume.spread = 60.0
	ecume.initial_velocity_min = _taille * 0.4
	ecume.initial_velocity_max = _taille * 1.8
	ecume.gravity = Vector3.DOWN * Coulee.CHUTE


# De la fumée à ses trois teintes.
func _poudre(opacite: float, clarte := 1.0) -> ShaderMaterial:
	return Bouffees.poudre([_reglages["sombre"], _reglages["milieu"], _reglages["clair"]], opacite, clarte)
