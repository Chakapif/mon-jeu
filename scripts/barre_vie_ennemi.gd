class_name BarreVieEnnemi
extends Sprite3D
## =============================================================================
## barre_vie_ennemi.gd — Barre de vie au-dessus de la tête
## =============================================================================
## À poser comme enfant direct d'un nœud qui possède une variable "personnage"
## (voir personnage.gd). Rien d'autre à brancher : la barre s'abonne au signal
## pv_change et se cache quand les points de vie tombent à 0.
##
## C'est un Sprite3D et pas un MeshInstance3D : outils/verifier_monde.gd
## compte ces derniers comme des décors, et signalerait une barre qui flotte.
##
## L'orientation vers la caméra et le dessin sont faits par
## barre_vie_ennemi.gdshader : aucun calcul à chaque image ici.

const Signes := preload("res://scripts/signes/signes.gd")
const SHADER := preload("res://scripts/barre_vie_ennemi.gdshader")

## Vide entre le haut du modèle au repos et le centre de la barre, en mètres.
## Il laisse passer le casque quand l'animation d'attaque le soulève.
@export var marge: float = 0.35
## Largeur et épaisseur de la barre, en mètres.
@export var largeur: float = 1.0
@export var epaisseur: float = 0.12
@export var couleur_fond: Color = Color(0.15, 0.1, 0.1)
## Même rouge que la barre de vie du joueur (hud.tscn).
@export var couleur_vie: Color = Color(0.78, 0.16, 0.16)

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
	# La texture ne sert qu'à donner sa forme au quad : le shader ne la lit pas.
	var forme := PlaceholderTexture2D.new()
	forme.size = Vector2(largeur, epaisseur) * 100.0
	texture = forme
	pixel_size = 0.01
	# Le shader tourne le quad : la boîte de visibilité doit couvrir tous les angles.
	var cote := Vector2(largeur, epaisseur).length()
	custom_aabb = AABB(Vector3.ONE * -cote / 2.0, Vector3.ONE * cote)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Système « barres_plates » : barres_plates.gd la dessine à plat sur l'écran. Ce nœud ne
	# donne plus que sa place et sa visibilité ; aucune caméra ne le dessine.
	if Catalogue.a_un_systeme("barres_plates") and Catalogue.systeme_actif("barres_plates"):
		layers = 0
	# Un matériau par barre : chaque ennemi garde sa propre valeur.
	_materiau = ShaderMaterial.new()
	_materiau.shader = SHADER
	if Signes.actif():
		_materiau.shader = Signes.BARRE
		_materiau.set_shader_parameter("proportion", largeur / epaisseur)
	_materiau.set_shader_parameter("couleur_fond", couleur_fond)
	_materiau.set_shader_parameter("couleur_vie", couleur_vie)
	material_override = _materiau


## Pose la barre au-dessus du point le plus haut des maillages du parent.
func _placer() -> void:
	var parent := get_parent() as Node3D
	var vers_parent := parent.global_transform.affine_inverse()
	var sommet := 0.0
	for piece: MeshInstance3D in parent.find_children("*", "MeshInstance3D", true, false):
		var boite := vers_parent * piece.global_transform * piece.get_aabb()
		sommet = maxf(sommet, boite.end.y)
	position.y = sommet + marge


func _brancher() -> void:
	_placer()  # le modèle est installé : le parent est prêt
	var personnage := get_parent().get("personnage") as Personnage
	if personnage == null:
		push_warning("barre_vie_ennemi.gd : pas de personnage sur " + str(get_parent().name))
		return
	personnage.pv_change.connect(_sur_pv_change)
	_sur_pv_change(personnage.obtenir_pv(), personnage.obtenir_pv_max())


func _sur_pv_change(pv: int, pv_max: int) -> void:
	_materiau.set_shader_parameter("ratio", float(pv) / float(pv_max))
	var porteur := get_parent()
	visible = pv > 0 and not (porteur != null and porteur.get("epargne") is String and porteur.epargne != "") \
		and not (porteur != null and porteur.has_meta(&"barre_en_haut"))  # ennemi.gd, epargner() ; sa vie est en haut (barre_boss.gd)


## Part de vie affichée, de 0 à 1.
func obtenir_ratio() -> float:
	return _materiau.get_shader_parameter("ratio")
