extends Node
## =============================================================================
## barres.gd — Les barres de vie passent devant une explosion
## =============================================================================
## Une barre est opaque : Godot la dessine avant le feu et la fumée, qui la
## cachent. Le temps d'une explosion, les barres proches sont dessinées après.
## Un mur les cache toujours. Les autres barres ne changent pas.

## Une barre plus loin que l'explosion, mais derrière elle vue de la caméra, en
## profite aussi : elles sont cherchées jusqu'à ce nombre de rayons.
const PORTEE_EN_RAYONS := 4.0
## Changer vingt barres d'un coup ferait une saccade.
const PAR_IMAGE := 5

static var _devant: Shader

var _temps := {}     # barre -> secondes restantes
var _passees := {}   # celles qui sont déjà devant
var _changees := 0   # à cette image


## Le dessin de barre_vie_ennemi.gdshader, déclaré transparent : il passe ainsi
## dans le groupe dessiné en dernier, et suit l'original s'il change.
static func shader_devant() -> Shader:
	if _devant == null:
		_devant = Shader.new()
		_devant.code = BarreVieEnnemi.SHADER.code.replace("void fragment() {", "void fragment() {\n\tALPHA = 1.0;")
	return _devant


func montrer(centre: Vector3, rayon: float, duree: float) -> void:
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		var barre := ennemi.get_node_or_null("BarreVie") as BarreVieEnnemi
		if barre == null or ennemi.global_position.distance_to(centre) > rayon * PORTEE_EN_RAYONS:
			continue
		_temps[barre] = maxf(_temps.get(barre, 0.0), duree)
		_passer_devant(barre)


func _process(delta: float) -> void:
	_changees = 0
	for barre in _temps.keys():
		if not is_instance_valid(barre):
			_temps.erase(barre)
			_passees.erase(barre)
			continue
		_temps[barre] -= delta
		if _temps[barre] > 0.0:
			_passer_devant(barre)
		elif _changees < PAR_IMAGE:
			_changees += 1
			_temps.erase(barre)
			_passees.erase(barre)
			_dessiner(barre, BarreVieEnnemi.SHADER, 0)


# Une de trop pour cette image attend la suivante.
func _passer_devant(barre: BarreVieEnnemi) -> void:
	if _passees.has(barre) or _changees >= PAR_IMAGE:
		return
	_changees += 1
	_passees[barre] = true
	_dessiner(barre, shader_devant(), 1)


func _dessiner(barre: BarreVieEnnemi, avec: Shader, rang: int) -> void:
	var matiere := barre.material_override as ShaderMaterial
	matiere.shader = avec
	matiere.render_priority = rang
