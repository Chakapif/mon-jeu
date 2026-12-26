class_name BarreVieEnnemi
extends MeshInstance3D
## =============================================================================
## barre_vie_ennemi.gd — Barre de vie au-dessus de la tête
## =============================================================================
## À poser comme enfant direct d'un nœud qui possède une variable "personnage"
## (voir personnage.gd). Rien d'autre à brancher : la barre s'abonne au signal
## pv_change et se cache quand les points de vie tombent à 0.
##
## L'orientation vers la caméra et le dessin sont faits par
## barre_vie_ennemi.gdshader : aucun calcul à chaque image ici.

const SHADER := preload("res://scripts/barre_vie_ennemi.gdshader")

## Hauteur du centre de la barre au-dessus des pieds, en mètres. Le squelette
## culmine à 2,58 m au repos et 2,72 m en attaquant (casque compris).
@export var hauteur: float = 2.95
## Largeur et épaisseur de la barre, en mètres.
@export var largeur: float = 1.0
@export var epaisseur: float = 0.12
@export var couleur_fond: Color = Color(0.08, 0.08, 0.08)
@export var couleur_vie: Color = Color(0.8, 0.1, 0.1)

var _materiau: ShaderMaterial


func _ready() -> void:
	_construire()
	visible = false  # jusqu'à ce qu'on connaisse les points de vie
	# Le parent crée son personnage dans son _ready(), qui passe APRÈS celui-ci.
	var parent := get_parent()
	if parent.is_node_ready():
		_brancher()
	else:
		parent.ready.connect(_brancher, CONNECT_ONE_SHOT)


func _construire() -> void:
	position.y = hauteur
	var quad := QuadMesh.new()
	quad.size = Vector2(largeur, epaisseur)
	mesh = quad
	# Le shader tourne le quad : la boîte de visibilité doit couvrir tous les angles.
	var cote := Vector2(largeur, epaisseur).length()
	custom_aabb = AABB(Vector3.ONE * -cote / 2.0, Vector3.ONE * cote)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Un matériau par barre : chaque ennemi garde sa propre valeur.
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	_materiau.set_shader_parameter("couleur_fond", couleur_fond)
	_materiau.set_shader_parameter("couleur_vie", couleur_vie)
	material_override = _materiau


func _brancher() -> void:
	var personnage := get_parent().get("personnage") as Personnage
	if personnage == null:
		push_warning("barre_vie_ennemi.gd : pas de personnage sur " + str(get_parent().name))
		return
	personnage.pv_change.connect(_sur_pv_change)
	_sur_pv_change(personnage.obtenir_pv(), personnage.obtenir_pv_max())


func _sur_pv_change(pv: int, pv_max: int) -> void:
	_materiau.set_shader_parameter("ratio", float(pv) / float(pv_max))
	visible = pv > 0


## Part de vie affichée, de 0 à 1.
func obtenir_ratio() -> float:
	return _materiau.get_shader_parameter("ratio")
