extends Node3D
## anneau_de_pierres.gd — Où l'on va toucher le sol après une bascule : des pierres arrachées à
## la dalle, en cercle, qui se resserrent. Purement visuel : reception.gd le place et le règle.

const Roche := preload("res://scripts/effets_zone/roche.gd")
const PIERRES := preload("res://scripts/boss_final/sorcier/anneau_de_pierres.gdshader")
const BRUIT := preload("res://assets/effets/effets_zone/bruit.png")
const PAR_FORME := 9
const LARGE_M := 6.0  # le plus grand cercle, pierres comprises

var _matiere := ShaderMaterial.new()
var _lampe := OmniLight3D.new()


func _init() -> void:
	top_level = true
	_matiere.shader = PIERRES
	_matiere.set_shader_parameter("bruit", BRUIT)
	var combien := Roche.FORMES * PAR_FORME
	for forme in Roche.FORMES:
		var semis := MultiMesh.new()
		semis.transform_format = MultiMesh.TRANSFORM_3D
		semis.use_custom_data = true
		semis.mesh = Roche.bloc(forme)
		semis.instance_count = PAR_FORME
		for i in PAR_FORME:
			var rang := i * Roche.FORMES + forme
			semis.set_instance_transform(i, Transform3D.IDENTITY)
			# Sa place sur le tour, puis de quoi la rendre différente des autres.
			semis.set_instance_custom_data(i, Color(float(rang) / combien, fposmod(rang * 0.618, 1.0), fposmod(rang * 0.367, 1.0), 0.0))
		var pierres := MultiMeshInstance3D.new()
		pierres.multimesh = semis
		pierres.material_override = _matiere
		pierres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pierres.custom_aabb = AABB(Vector3.ZERO, Vector3.ZERO).grow(LARGE_M)
		add_child(pierres)
	_lampe.position.y = 0.7
	_lampe.light_energy = 2.2
	add_child(_lampe)


## [param rayon] : en mètres. [param lueur] : ce que disent les pierres.
func serrer(rayon: float, lueur: Color) -> void:
	_matiere.set_shader_parameter("rayon", rayon)
	_matiere.set_shader_parameter("lueur", lueur)
	_lampe.omni_range = rayon + 2.5
	_lampe.light_color = lueur
