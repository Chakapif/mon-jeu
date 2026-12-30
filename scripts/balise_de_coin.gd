extends MeshInstance3D
## =============================================================================
## balise_de_coin.gd — La colonne de lumière dorée d'un coin ouvert
## =============================================================================
## Posée par epreuves.gd au centre du coin. Une seule bande toujours de face, vue de très
## loin, qui s'efface de près pour ne pas couvrir le combat. Le groupe sert à vue_carte.gd :
## un repère sur la minimap et la grande carte.

const GROUPE := &"epreuves_ouvertes"
const COLONNE := preload("res://scripts/balise_de_coin.gdshader")
const DORE := Color(1.0, 0.78, 0.25)
const HAUT_M := 60.0

## Le coin qu'elle montre (epreuves.json).
var rang := 0


func _init(rang_: int) -> void:
	name = "Balise"
	rang = rang_
	add_to_group(GROUPE)
	mesh = QuadMesh.new()
	var matiere := ShaderMaterial.new()
	matiere.shader = COLONNE
	matiere.set_shader_parameter("haut", HAUT_M)
	matiere.set_shader_parameter("dore", DORE)
	material_override = matiere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# La bande est tournée et étirée par le shader : sans cela, elle disparaîtrait au bord de l'écran.
	custom_aabb = AABB(Vector3(-20.0, -2.0, -20.0), Vector3(40.0, HAUT_M + 4.0, 40.0))
