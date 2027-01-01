extends Node
## =============================================================================
## retenue_du_monde.gd — Pendant une scène d'histoire, l'horloge du monde attend
## =============================================================================
## Une vague ou les dragons ne tombent pas au milieu d'une grande scène, d'un combat de
## quête ou d'un dialogue important. Les étapes qui sont des scènes sont dans les données
## (data/essai/histoire/retenue.json, « scenes » : quête → ses étapes) ; pendant l'une
## d'elles, ce nœud est « en cours » dans le groupe retient_le_monde, comme la découverte :
## le temps de l'horloge ne passe plus. Rien ne se perd ni ne part d'un coup après : il
## reprend là où il était. L'attente est bornée (« max_s », en secondes de jeu, la pause
## n'en est pas) : passé ce temps, le monde reprend, même si le joueur traîne.
## Carte d'essai : acte1b.gd l'ajoute. Au journal, « [histoire] » : le monde attend, reprend.

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const Histoire := preload("res://scripts/histoire/histoire.gd")
const CHEMIN := "res://scripts/bdd/data/essai/histoire/retenue.json"
const INTERVALLE_S := 0.5

var reglages: Dictionary
var max_s := 300.0
var pourquoi := ""            # la scène qui retient, "" : rien
var _cle := ""                # quête/étape en cours
var _tenu_s := 0.0            # depuis quand cette scène retient
var _lachee := ""             # la scène qui a trop duré : elle ne retient plus
var _attente := 0.0


func _init() -> void:
	name = "RetenueDuMonde"
	add_to_group(Horloge.RETIENT)


func _ready() -> void:
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN)) if FileAccess.file_exists(CHEMIN) else null
	reglages = lu if lu is Dictionary else {"scenes": {}}
	max_s = float(reglages.get("max_s", max_s))


## Pour l'horloge : vrai tant qu'une scène retient le monde.
func en_cours() -> bool:
	return pourquoi != ""


## La scène que joue l'histoire en ce moment, même si elle a trop duré pour retenir le monde.
func scene() -> String:
	return _scene()


func _process(delta: float) -> void:
	if pourquoi != "":
		_tenu_s += delta
		if _tenu_s > max_s:
			_lachee = _cle
			_lacher("plus de %d s, le monde reprend quand même" % roundi(max_s))
	_attente -= delta
	if _attente > 0.0:
		return
	_attente = INTERVALLE_S
	var cle := _scene()
	if cle == _cle:
		return
	if pourquoi != "":
		_lacher("la scène est finie")
	_cle = cle
	if cle != _lachee:
		_lachee = ""  # une autre étape : la prochaine fois, elle retiendra de nouveau
	if cle != "" and cle != _lachee:
		pourquoi = "scène d'histoire, %s" % cle
		_tenu_s = 0.0
		_noter("le monde attend : %s (%d s au plus)" % [cle, roundi(max_s)])


# « 04_le_phare/gardien » si l'étape en cours est une scène, "" sinon.
func _scene() -> String:
	var histoire := Histoire.ici(self)
	var d: Variant = histoire.deroulement if histoire != null and histoire.get("deroulement") != null else null
	if d == null:
		return ""
	var quete := str(d.quete_en_cours().get("id", ""))
	var etape := str(d.etape_en_cours().get("id", ""))
	return "%s/%s" % [quete, etape] if etape in reglages["scenes"].get(quete, []) else ""


func _lacher(raison: String) -> void:
	_noter("le monde reprend : %s, après %d s (%s)" % [_cle, roundi(_tenu_s), raison])
	pourquoi = ""
	_tenu_s = 0.0


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
