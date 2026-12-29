extends Node3D
## =============================================================================
## eruption.gd — La lave jaillit : gerbes, blocs de croûte, fumée, un éclat de lumière
## =============================================================================
##   parent.add_child(Eruption.new(places, rayon))
## [param places] : des points du lac (x, z). Tout s'efface seul après VIE_S. Purement visuel.

const Flammes := preload("res://scripts/boss_final/feu/flammes.gd")
const Roche := preload("res://scripts/effets_zone/roche.gd")
const ECLATS := preload("res://scripts/boss_final/feu/eclats_de_lave.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const VIE_S := 1.3

var _places: Array
var _rayon := 3.0
var _matieres: Array[ShaderMaterial] = []
var _lampe: OmniLight3D
var _age := 0.0


func _init(places: Array, rayon: float) -> void:
	_places = places
	_rayon = rayon


func _ready() -> void:
	var haut := clampf(_rayon * 1.3, 4.0, 8.0)
	for p: Vector2 in _places:
		var gerbe := Flammes.semer(self, Flammes.matiere(haut, Color.TRANSPARENT), _dans_le_rond(p, _rayon * 0.55, 10))
		gerbe.etale = 0.8
		_lancer(gerbe.matiere, VIE_S * 0.55, haut * 0.12)
		var fumee := Flammes.semer(self, Flammes.fumee(haut * 0.8), _dans_le_rond(p, _rayon * 0.6, 5))
		_lancer(fumee.matiere, VIE_S, haut * 0.7)
	for forme in 3:
		var matiere := ShaderMaterial.new()
		matiere.shader = ECLATS
		matiere.set_shader_parameter("bruit", BRUIT)
		matiere.set_shader_parameter("gros_m", clampf(_rayon * 0.12, 0.35, 0.8))
		matiere.set_shader_parameter("haut_m", haut * 0.8)
		_lancer(matiere, VIE_S, 0.0)
		var departs := []
		for p: Vector2 in _places:
			departs.append_array(_dans_le_rond(p, _rayon * 0.8, ceili(8.0 / sqrt(_places.size()))))
		Flammes.planter(self, Roche.bloc(forme), matiere, departs)
	_lampe = OmniLight3D.new()
	_lampe.light_color = Color(1.0, 0.5, 0.18)
	_lampe.omni_range = _rayon * 3.0 + 4.0
	add_child(_lampe)
	var milieu := Vector2.ZERO
	for p: Vector2 in _places:
		milieu += p / _places.size()
	_lampe.position = Vector3(milieu.x, 2.5, milieu.y)
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	for matiere in _matieres:
		matiere.set_shader_parameter("age", _age)
	_lampe.light_energy = 4.0 * pow(maxf(1.0 - _age / (VIE_S * 0.7), 0.0), 2.0)
	if _age > VIE_S:
		queue_free()


func _lancer(matiere: ShaderMaterial, vie_s: float, monte_m: float) -> void:
	matiere.set_shader_parameter("vie_s", vie_s)
	matiere.set_shader_parameter("monte_m", monte_m)
	_matieres.append(matiere)


static func _dans_le_rond(centre: Vector2, rayon: float, combien: int) -> Array:
	var places := []
	for i in combien:
		var p := centre + Vector2.from_angle(TAU * (i + randf()) / combien) * rayon * sqrt(randf())
		places.append(Vector3(p.x, 0.0, p.y))
	return places
