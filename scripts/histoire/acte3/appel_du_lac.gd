extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## appel_du_lac.gd — Quête 13 : Aldric sur le chemin, puis les deux gardiens viennent
## =============================================================================
## Étape « lac » de 13_la_dame_du_lac.json.
##   - Aldric quitte sa place et se tient sur le chemin du lac, tourné vers le héros. Lui
##     parler (clic droit), c'est l'écouter : « choix:aldric » = « ecoute ». Arriver au lac
##     sans lui avoir parlé : « passe ». Pas de menu ; ce qu'il en dit ensuite change.
##     L'étape finie, il retourne à sa place.
##   - Au lac, les dragons sont appelés par l'horloge du monde (« dragons »), sans attendre
##     leur heure. Le combat ne change pas. Déjà en chemin : rien à appeler. Refusé (une
##     vague, un autre événement) : on réessaie. Sans horloge, l'étape est faite et ils
##     viendront à leur heure.
## Réglages : « lac », data/essai/histoire/acte3/scenes.json. Tout est au journal.

const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const DRAGONS := "dragons"
const ALDRIC := "pnj_montreur"

var aldric: Node3D
var _place_d_aldric := Transform3D()
var _arrive := false
var _reessai := 0.0
var _essais := 0
var _ecoute := false


func _init() -> void:
	nom_scene = "lac"


func _debuter() -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.ligne_notee.connect(_sur_ligne)
	aldric = _trouver(ALDRIC)
	var chemin: Array = reglages.get("aldric_sur_le_chemin", [])
	if aldric == null or chemin.size() != 2:
		noter("lac : Aldric n'est pas sur la carte, il ne se met pas en travers")
		return
	_place_d_aldric = aldric.global_transform
	aldric.global_position = au_sol(Vector3(float(chemin[0]), 0.0, float(chemin[1])))
	var corps := heros()
	if corps != null and aldric.has_method("tourner_vers"):
		aldric.tourner_vers(corps.global_position)
	noter("Aldric se met en travers du chemin du lac, %s" % aldric.global_position.snappedf(0.1))


func _trouver(id_pnj: String) -> Node3D:
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == id_pnj and pnj is Node3D:
			return pnj
	return null


# Le héros lui a parlé : la ligne « dit : aldric » vient de deroulement.replique().
func _sur_ligne(texte: String) -> void:
	if _ecoute or _arrive or not texte.begins_with("[histoire] dit : aldric"):
		return
	_ecoute = true
	_choisir("ecoute")


func _choisir(comment: String) -> void:
	if deroulement != null:
		deroulement.memoire().noter("choix:aldric", comment)
	noter("choix aldric : %s" % comment)


func _vivre(delta: float) -> void:
	if est_finie():
		return
	var corps := heros()
	if corps == null or carte() not in ["", "essai"]:
		return
	if aldric != null and is_instance_valid(aldric) and not _arrive and aldric.has_method("tourner_vers"):
		aldric.tourner_vers(corps.global_position)
	var centre: Array = reglages.get("centre", [100.0, -105.0])
	var loin := Vector2(corps.global_position.x - float(centre[0]), corps.global_position.z - float(centre[1])).length()
	if not _arrive:
		if loin > float(reglages.get("pres_m", 75.0)):
			return
		_arrive = true
		noter("passage : lac, héros à %.0f m du milieu" % loin)
		if not _ecoute:
			_choisir("passe")
		dire(reglages.get("arrivee", []))
	_reessai -= delta
	if _reessai > 0.0:
		return
	_reessai = float(reglages.get("reessai_s", 10.0))
	_essais += 1
	var horloge := HorlogeDuMonde.de(self)
	if horloge == null:
		noter("lac : pas d'horloge du monde ici, les dragons viendront à leur heure")
		_finir_ici()
		return
	if horloge.en_cours() == DRAGONS:
		noter("lac : les dragons sont déjà en chemin (%s)" % horloge.etat(DRAGONS))
		_finir_ici()
		return
	var refus: String = horloge.appeler(DRAGONS)
	if refus == "":
		noter("lac : les dragons sont appelés (essai %d)" % _essais)
		_finir_ici()
	else:
		noter("lac : dragons pas encore, essai %d : %s" % [_essais, refus])


func _finir_ici() -> void:
	_rendre_aldric()
	finir()


func _rendre_aldric() -> void:
	if aldric == null or not is_instance_valid(aldric):
		return
	aldric.global_transform = _place_d_aldric
	noter("Aldric retourne à sa place")
	aldric = null


func _exit_tree() -> void:
	_rendre_aldric()
