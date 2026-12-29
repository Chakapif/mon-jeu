extends Node3D
## =============================================================================
## flot_de_fleches.gd — Toutes les flèches d'une rafale, dans les mêmes dessins
## =============================================================================
##   var rang := flot.tirer(l_arc, le_but)   # elle part, droit devant
##   flot.arreter(rang, point)               # la vraie flèche a touché là
##   flot.finir()                            # les dernières s'effacent, puis lui
## Chacune part de l'arc, s'écarte un peu puis revient sur son but, s'y plante et y reste un instant. La plus ancienne
## laisse sa place : leur nombre ne dépasse jamais PLACES. Purement visuel.

const FLECHE := preload("res://scripts/sorts_heros/flot.gdshader")
const TRAIT := preload("res://scripts/sorts_heros/flot_trait.gdshader")
const PLACES := 72
const JAMAIS := -1000.0

var vitesse := 55.0
var reste_s := 1.6

var _groupes: Array[MultiMesh] = []
var _matieres: Array[ShaderMaterial] = []
var _departs := PackedVector3Array()
var _tirages := PackedColorArray()
var _taille := 1.0
var _ecarte := 0.12
var _age := 0.0
var _rang := -1
var _cote := 1.0
var _fin := INF


## [param morceaux] : la flèche, comme la rend _fleche_nue() d'effets_sorts_heros.gd.
func regler(morceaux: Array, r: Dictionary, a_cette_vitesse: float) -> void:
	name = "FlotDeFleches"
	top_level = true
	vitesse = a_cette_vitesse
	reste_s = r["reste_s"]
	_taille = r["taille"]
	_ecarte = r["ecarte"]
	_departs.resize(PLACES)
	_tirages.resize(PLACES)
	for bois: Array in morceaux:
		_ajouter("Fleches", bois[0], FLECHE, {"habit": bois[1], "couleur": bois[2], "cote": bois[3], "reste_s": reste_s})
	var ruban := PlaneMesh.new()  # à plat, long de 1 : UV.x va du bout à la flèche
	ruban.subdivide_width = 14
	_ajouter("Traits", ruban, TRAIT, {"opacite": r["trait_opacite"], "dure_s": r["trait_s"]})


func _ajouter(nom: String, maille: Mesh, shader: Shader, valeurs: Dictionary) -> void:
	var habit := ShaderMaterial.new()
	habit.shader = shader
	habit.set_shader_parameter("vitesse", vitesse)
	habit.set_shader_parameter("ecarte", _ecarte)
	for cle: String in valeurs:
		habit.set_shader_parameter(cle, valeurs[cle])
	var groupe := MultiMesh.new()
	groupe.transform_format = MultiMesh.TRANSFORM_3D
	groupe.use_custom_data = true
	groupe.mesh = maille
	groupe.instance_count = PLACES
	for i in PLACES:
		groupe.set_instance_custom_data(i, Color(JAMAIS, 0.0, 0.0))
	var dessin := MultiMeshInstance3D.new()
	dessin.name = nom
	dessin.multimesh = groupe
	dessin.material_override = habit
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dessin.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(dessin, true)
	_groupes.append(groupe)
	_matieres.append(habit)


func tirer(depart: Vector3, but: Vector3) -> int:
	_rang = (_rang + 1) % PLACES
	_departs[_rang] = depart
	# Une à droite, une à gauche, jamais vers le bas.
	_cote = -_cote
	_tirages[_rang] = Color(_age, randf(), 0.0, PI * 0.5 - _cote * randf_range(0.35, 1.0) * PI * 0.5)
	_poser(_rang, but)
	return _rang


## La vraie flèche suivait sa cible : la sienne finit au même endroit.
func arreter(rang: int, point: Vector3) -> void:
	_poser(rang, point)


func finir() -> void:
	_fin = _age + reste_s + 1.0


func _poser(rang: int, but: Vector3) -> void:
	var trajet := but - _departs[rang]
	var loin := maxf(trajet.length(), 0.1)
	var axe := trajet / loin
	var cote := axe.cross(Vector3.UP if absf(axe.y) < 0.95 else Vector3.RIGHT).normalized()
	var pose := Transform3D(Basis(cote, axe, cote.cross(axe)).scaled_local(Vector3.ONE * _taille), _departs[rang])
	var tirage := _tirages[rang]
	tirage.b = loin
	_tirages[rang] = tirage
	for groupe in _groupes:
		groupe.set_instance_transform(rang, pose)
		groupe.set_instance_custom_data(rang, tirage)


func _process(delta: float) -> void:
	_age += delta
	for habit in _matieres:
		habit.set_shader_parameter("age", _age)
	# Le shader déplace tout : sans cette boîte, Godot croirait les flèches hors champ.
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		for groupe in _groupes:
			groupe.custom_aabb = AABB(camera.global_position, Vector3.ZERO).grow(60.0)
	if _age > _fin:
		queue_free()
