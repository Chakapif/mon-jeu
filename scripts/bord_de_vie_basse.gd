extends CanvasLayer
## =============================================================================
## bord_de_vie_basse.gd — On sent sa vie descendre sans regarder la barre
## =============================================================================
## Posé par vagues_chateau.gd, allumé par le système « alerte_de_vie ». Les nombres
## sont dans assauts.json, clé « alerte_de_vie ».
##
## - bord : rouge qui grossit à mesure que la vie descend ;
## - eclat : à chaque perte de vie. Il s'ajoute à celui qui s'efface encore : une
##   foule qui frappe le renforce, elle ne le fait pas clignoter ;
## - pouls : le cœur, que le bord suit à l'image.

const Assaut := preload("res://scripts/assaut.gd")
const SYSTEME := "alerte_de_vie"
const FONDU_S := 0.25  # le bord glisse : au ras d'un seuil, il clignoterait
const POULS_S := 0.3
const POULS_EN_PLUS := 0.2  # ce que chaque battement ajoute à l'opacité du bord
const DESSIN := "
shader_type canvas_item;
uniform vec2 bord;   // largeur, opacité
uniform vec2 eclat;
float rouge(float loin_du_centre, vec2 taille) {
	return smoothstep(1.0 - taille.x, 1.0, loin_du_centre) * taille.y;
}
void fragment() {
	vec2 vers_le_bord = pow(abs(UV - 0.5) * 2.0, vec2(6.0));
	float loin_du_centre = pow(vers_le_bord.x + vers_le_bord.y, 1.0 / 6.0);
	float sombre = rouge(loin_du_centre, bord);
	float vif = rouge(loin_du_centre, eclat);
	COLOR = vec4(mix(vec3(0.7, 0.0, 0.0), vec3(1.0, 0.08, 0.04), vif), 1.0 - (1.0 - sombre) * (1.0 - vif));
}"

var bord := 0.0   # de 0 à 1, comme les deux suivants
var eclat := 0.0
var pouls := 0.0
var _part := 1.0  # de sa vie
var _pv := 0
var _pv_max := 0
var _sommet := 0.0  # l'éclat à son dernier coup
var _reste := 0.0   # ce qu'il lui reste à vivre, de 1 à 0
var _avant_battement := 0.0
var _dessin := ShaderMaterial.new()


func _init() -> void:
	name = "BordDeVieBasse"
	layer = 0  # sous le HUD : barres et sorts restent lisibles
	visible = false


func _ready() -> void:
	var rouge := ColorRect.new()
	rouge.set_anchors_preset(Control.PRESET_FULL_RECT)
	rouge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.shader = Shader.new()
	_dessin.shader.code = DESSIN
	rouge.material = _dessin
	add_child(rouge)
	var personnage: Personnage = get_node("/root/Joueur").personnage
	_pv = personnage.obtenir_pv()
	_pv_max = personnage.obtenir_pv_max()
	_part = float(_pv) / _pv_max
	personnage.pv_change.connect(_sur_pv)


static func reglages() -> Dictionary:
	return Assaut.reglages()[SYSTEME]


## La force du bord avec cette part de vie, de 0 (rien) à 1.
static func force_du_bord(part: float) -> float:
	var fiche: Dictionary = reglages()["bord"]
	if part <= 0.0 or part > float(fiche["des"]):
		return 0.0
	return remap(maxf(part, fiche["au_plus_fort"]), fiche["des"], fiche["au_plus_fort"], fiche["leger"], 1.0)


## Les secondes entre deux battements, 0 : le cœur ne s'entend pas.
static func attente_du_coeur(part: float) -> float:
	var fiche: Dictionary = reglages()["coeur"]
	if part <= 0.0 or part > float(fiche["des"]):
		return 0.0
	return remap(maxf(part, fiche["au_plus_vite"]), fiche["des"], fiche["au_plus_vite"], fiche["attente_s"][0], fiche["attente_s"][1])


# Un maximum qui change (équipement, niveau) n'est pas un coup.
func _sur_pv(pv: int, pv_max: int) -> void:
	if pv < _pv and pv_max == _pv_max and Catalogue.systeme_actif(SYSTEME):
		var fiche: Dictionary = reglages()["eclat"]
		_sommet = clampf(eclat + float(_pv - pv) / pv_max / float(fiche["perte_pour_le_plein"]), fiche["au_moins"], 1.0)
		_reste = 1.0
	_pv = pv
	_pv_max = pv_max
	_part = float(pv) / maxi(pv_max, 1)


func _process(delta: float) -> void:
	var part := _part if Catalogue.systeme_actif(SYSTEME) else 0.0
	bord = move_toward(bord, force_du_bord(part), delta / FONDU_S) if part > 0.0 else 0.0
	_reste = maxf(_reste - delta / float(reglages()["eclat"]["duree_s"]), 0.0) if part > 0.0 else 0.0
	eclat = _sommet * (1.0 - pow(1.0 - _reste, 2.0))
	_battre(part, delta)
	visible = bord > 0.0 or eclat > 0.0
	if visible:
		_dessiner()


func _battre(part: float, delta: float) -> void:
	var attente := attente_du_coeur(part)
	pouls = maxf(pouls - delta / POULS_S, 0.0)
	_avant_battement = maxf(minf(_avant_battement, attente) - delta if attente > 0.0 else _avant_battement - delta, 0.0)
	if attente > 0.0 and _avant_battement <= 0.0:
		_avant_battement = attente
		pouls = 1.0
		get_node("/root/Sons").jouer("battement_de_coeur")


func _dessiner() -> void:
	var fiche := reglages()
	_dessin.set_shader_parameter("bord", Vector2(lerpf(fiche["bord"]["largeur"][0], fiche["bord"]["largeur"][1], bord),
		minf(float(fiche["bord"]["opacite"]) * bord * (1.0 + POULS_EN_PLUS * pouls), 1.0)))
	_dessin.set_shader_parameter("eclat", Vector2(fiche["eclat"]["largeur"], float(fiche["eclat"]["opacite"]) * eclat))
