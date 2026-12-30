extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## appel_du_lac.gd — Quête 13 : au bord du lac, les deux gardiens viennent
## =============================================================================
## Étape « lac » de 13_la_dame_du_lac.json. Le héros arrive au lac de Cethiel : les dragons
## sont appelés par l'horloge du monde (horloge_du_monde.gd, « dragons »), sans attendre leur
## heure. Le combat lui-même ne change pas. Déjà là ou en chemin : rien à appeler. Refusé
## (une vague, un autre événement) : on réessaie. Sans horloge sur la carte, l'étape est faite
## et les dragons viendront quand ils viendront.
## Réglages : « lac », data/essai/histoire/acte3/scenes.json. Tout est au journal.

const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const DRAGONS := "dragons"

var _arrive := false
var _reessai := 0.0
var _essais := 0


func _init() -> void:
	nom_scene = "lac"


func _vivre(delta: float) -> void:
	if est_finie():
		return
	var corps := heros()
	if corps == null or carte() not in ["", "essai"]:
		return
	var centre: Array = reglages.get("centre", [100.0, -105.0])
	var loin := Vector2(corps.global_position.x - float(centre[0]), corps.global_position.z - float(centre[1])).length()
	if not _arrive:
		if loin > float(reglages.get("pres_m", 75.0)):
			return
		_arrive = true
		noter("passage : lac, héros à %.0f m du milieu" % loin)
		dire(reglages.get("arrivee", []))
	_reessai -= delta
	if _reessai > 0.0:
		return
	_reessai = float(reglages.get("reessai_s", 10.0))
	_essais += 1
	var horloge := HorlogeDuMonde.de(self)
	if horloge == null:
		noter("lac : pas d'horloge du monde ici, les dragons viendront à leur heure")
		finir()
		return
	if horloge.en_cours() == DRAGONS:
		noter("lac : les dragons sont déjà en chemin (%s)" % horloge.etat(DRAGONS))
		finir()
		return
	var refus: String = horloge.appeler(DRAGONS)
	if refus == "":
		noter("lac : les dragons sont appelés (essai %d)" % _essais)
		finir()
	else:
		noter("lac : dragons pas encore, essai %d : %s" % [_essais, refus])
