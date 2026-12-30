extends Node3D
## =============================================================================
## signe_vulnerable.gd — « Frappe maintenant » : le même signe pour tous les boss
## =============================================================================
## Tant qu'un ennemi peut être blessé, son corps devient terne et ses fentes s'allument, d'une
## couleur et d'un battement qui sont les mêmes partout (data/signe_vulnerable.json). Le battement
## est lent, et il accélère sur la dernière seconde : la fenêtre va se fermer.
##
## Pour s'en servir : un enfant de l'ennemi ; brancher() chaque matière dont le shader a les
## paramètres « vulnerable » (0 éteint, au plus fort « eclat »), « terne » (0 à 1) et
## « vulnerable_couleur » ; puis ouvrir(), suivre(reste) à chaque image, fermer(). C'est l'ennemi
## qui tient la vraie fenêtre : le signe ne se ferme jamais tout seul. Affichage et sons seulement.

const DONNEES := "res://scripts/bdd/data/signe_vulnerable.json"

static var _reglages := {}

var allume := false
## Le temps d'un battement à cet instant, en secondes.
var periode := 0.0
var _matieres: Array[ShaderMaterial] = []
var _phase := 0.0
var _lampe: OmniLight3D


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	return _reglages


static func couleur() -> Color:
	return Color.html(reglages()["couleur"])


func _init() -> void:
	name = "SigneVulnerable"


func _ready() -> void:
	var lampe: Dictionary = reglages()["lampe"]
	_lampe = OmniLight3D.new()
	_lampe.light_color = couleur()
	_lampe.omni_range = float(lampe["portee_m"])
	_lampe.light_energy = 0.0
	_lampe.shadow_enabled = false
	_lampe.position = Vector3.UP * float(lampe["haut_m"])
	add_child(_lampe)


func brancher(matiere: ShaderMaterial) -> void:
	_matieres.append(matiere)
	matiere.set_shader_parameter("vulnerable_couleur", couleur())
	matiere.set_shader_parameter("vulnerable", 0.0)
	matiere.set_shader_parameter("terne", 0.0)


func ouvrir() -> void:
	if allume:
		return
	allume = true
	_phase = 0.0
	periode = float(reglages()["battement_s"])
	_montrer(1.0)
	_sonner("debut")


## [param reste] : les secondes avant que la fenêtre se ferme.
func suivre(reste: float, delta: float) -> void:
	if not allume:
		return
	var r := reglages()
	var lent := float(r["battement_s"])
	var derniere := float(r["derniere_s"])
	periode = lent if reste > derniere else lerpf(float(r["vite_s"]), lent, clampf(reste / derniere, 0.0, 1.0))
	_phase = fmod(_phase + delta / periode, 1.0)
	var bas := float(r["bas"])
	_montrer(bas + (1.0 - bas) * (0.5 + 0.5 * cos(TAU * _phase)))


func fermer() -> void:
	if not allume:
		return
	allume = false
	periode = 0.0
	_montrer(0.0)
	_sonner("fin")


# [param battement] : de 0 à 1, où en est la lumière.
func _montrer(battement: float) -> void:
	var r := reglages()
	for matiere in _matieres:
		matiere.set_shader_parameter("vulnerable", battement * float(r["eclat"]) if allume else 0.0)
		matiere.set_shader_parameter("terne", float(r["terne"]) if allume else 0.0)
	if _lampe != null:
		_lampe.light_energy = battement * float(r["lampe"]["energie"]) if allume else 0.0


func _sonner(quand: String) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null and is_inside_tree():
		sons.jouer(reglages()["sons"][quand], global_position)
