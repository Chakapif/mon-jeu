extends CanvasLayer
## =============================================================================
## bord_de_vie_basse.gd — Le bord de l'écran bat en rouge quand la mort approche
## =============================================================================
## Posé par vagues_chateau.gd. Il apparaît sous « vie_basse » (assauts.json, clé
## « danger ») et ne part qu'un peu plus haut : au bord du seuil, il clignoterait.

const Danger := preload("res://scripts/danger_des_vagues.gd")
const MARGE := 0.05
const DESSIN := "
shader_type canvas_item;
void fragment() {
	vec2 vers_le_bord = abs(UV - 0.5) * 2.0;
	float bord = pow(max(vers_le_bord.x, vers_le_bord.y), 5.0);
	float coeur = 0.55 + 0.45 * pow(0.5 + 0.5 * sin(TIME * TAU), 3.0);
	COLOR = vec4(0.75, 0.02, 0.02, bord * coeur * 0.75);
}"

var _personnage: Personnage


func _init() -> void:
	name = "BordDeVieBasse"
	layer = 0  # sous le HUD : barres et sorts restent lisibles
	visible = false


func _ready() -> void:
	var rouge := ColorRect.new()
	rouge.set_anchors_preset(Control.PRESET_FULL_RECT)
	rouge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dessin := ShaderMaterial.new()
	dessin.shader = Shader.new()
	dessin.shader.code = DESSIN
	rouge.material = dessin
	add_child(rouge)
	_personnage = get_node("/root/Joueur").personnage
	_personnage.pv_change.connect(_sur_pv)
	_sur_pv(_personnage.obtenir_pv(), _personnage.obtenir_pv_max())


func _sur_pv(pv: int, pv_max: int) -> void:
	var seuil := float(Danger.reglages()["vie_basse"]) + (MARGE if visible else 0.0)
	visible = pv > 0 and pv < pv_max * seuil
