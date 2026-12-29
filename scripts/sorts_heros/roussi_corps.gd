extends "res://scripts/effets_lances/givre_corps.gd"
## =============================================================================
## roussi_corps.gd — La suie et la braise sur un corps touché par le feu
## =============================================================================
## Enfant de l'ennemi, comme le givre d'une fiole, dont il prend la façon de se poser et
## de se retirer. Une matière par corps : chacun a son âge. Fabriqué par
## effets_sorts_heros.gd (roussir) ; ne fait aucun dégât.

const NOM_DU_ROUSSI := "RoussiDuCorps"

var _age := 0.0


func _ready() -> void:
	super()
	name = NOM_DU_ROUSSI


## Le feu le reprend : tout recommence.
func roussir(matiere: ShaderMaterial, secondes: float) -> void:
	_age = 0.0
	matiere.set_shader_parameter("age", 0.0)
	prendre(matiere, secondes - FOND_S)


func matiere_posee() -> ShaderMaterial:
	return _matiere


func _process(delta: float) -> void:
	_age += delta
	if _matiere != null:
		_matiere.set_shader_parameter("age", _age)
	super(delta)
