extends Node
## =============================================================================
## givre_corps.gd — Le givre sur le corps d'un ennemi pris par la fiole
## =============================================================================
## Enfant de l'ennemi. Pose la matière du givre par-dessus les siennes le temps qu'on
## lui donne, puis les lui rend. Fabriqué par effets_lances.gd ; l'effet lancé fait
## avancer la matière, commune à tous ceux qu'il a pris.

const NOM := "GivreDuCorps"
const FOND_S := 0.7

var _matiere: ShaderMaterial
var _pieces: Array[GeometryInstance3D] = []
var _reste := 0.0


func _ready() -> void:
	name = NOM
	var modele = get_parent().get("modele_racine")
	var corps: Node = modele if modele != null else get_parent()
	for piece: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		if piece.material_overlay == null:  # celui qui en porte déjà un le garde
			_pieces.append(piece)


## Il est pris pour [param secondes] de plus.
func prendre(matiere: ShaderMaterial, secondes: float) -> void:
	_reste = secondes + FOND_S
	if matiere != _matiere:
		_poser(matiere)


func _process(delta: float) -> void:
	_reste -= delta
	if _reste <= 0.0:
		queue_free()


func _exit_tree() -> void:
	_poser(null)


# Seulement là où personne n'a mis autre chose entre-temps.
func _poser(matiere: ShaderMaterial) -> void:
	for piece in _pieces:
		if is_instance_valid(piece) and piece.material_overlay == _matiere:
			piece.material_overlay = matiere
	_matiere = matiere
