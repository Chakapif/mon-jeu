extends "res://scripts/histoire/acte3/scene_acte3.gd"
## =============================================================================
## appel_du_lac.gd — Quête 13 : Aldric sur le chemin, puis les deux gardiens viennent
## =============================================================================
## Étape « cethiel » de 13_la_dame_du_lac.json : une scène, finie par la mort de Cethiel
## (« cible » et « trace » de la fiche), jamais par elle-même.
##   - Aldric a parlé (étape d'avant). Il quitte sa place et se tient sur le chemin du lac,
##     tourné vers le héros, sans rien dire. On passe quand même.
##   - Au lac, les dragons sont appelés par l'horloge du monde (« dragons »), sans attendre
##     leur heure. Le combat ne change pas. Déjà en chemin : rien à appeler. Refusé (une
##     vague, un autre événement) : on réessaie. Sans horloge, ils viendront à leur heure.
##   - L'étape finie (Cethiel morte), Aldric retourne à sa place et le nœud s'en va.
## Rechargé au milieu : la scène ne repart pas, les dragons viennent à leur heure, et la mort
## de Cethiel finit l'étape quand même.
## Réglages : « lac », data/essai/histoire/acte3/scenes.json. Tout est au journal.

const HorlogeDuMonde := preload("res://scripts/horloge_du_monde.gd")
const DRAGONS := "dragons"
const ALDRIC := "pnj_montreur"

var aldric: Node3D
var _place_d_aldric := Transform3D()
var _arrive := false
var _appeles := false
var _reessai := 0.0
var _essais := 0
var _passe := false


func _init() -> void:
	nom_scene = "lac"


func _debuter() -> void:
	aldric = _trouver(ALDRIC)
	var chemin: Array = reglages.get("aldric_sur_le_chemin", [])
	if aldric == null or chemin.size() != 2:
		noter("lac : Aldric n'est pas sur la carte, il ne se met pas en travers")
		aldric = null
		return
	_place_d_aldric = aldric.global_transform
	# Sous ses pieds à lui, puis au plus près d'un sol où l'on marche (carte des chemins).
	var sol := au_sol(Vector3(float(chemin[0]), aldric.global_position.y, float(chemin[1])), aldric.global_position.y)
	var carte_des_chemins := chemins()
	aldric.global_position = carte_des_chemins.point_praticable(sol) if carte_des_chemins != null else sol
	var corps := heros()
	if corps != null and aldric.has_method("tourner_vers"):
		aldric.tourner_vers(corps.global_position)
	noter("Aldric se met en travers du chemin du lac, %s" % aldric.global_position.snappedf(0.1))


func _trouver(id_pnj: String) -> Node3D:
	for pnj: Node in get_tree().get_nodes_in_group("pnj_amicaux"):
		if str(pnj.get("id_pnj")) == id_pnj and pnj is Node3D:
			return pnj
	return null


func _vivre(delta: float) -> void:
	if _etape_passee():
		return
	var corps := heros()
	if corps == null or carte() not in ["", "essai"]:
		return
	if aldric != null and is_instance_valid(aldric):
		if aldric.has_method("tourner_vers"):
			aldric.tourner_vers(corps.global_position)
		if not _passe and corps.global_position.distance_to(aldric.global_position) < float(reglages.get("passe_m", 4.0)):
			_passe = true
			noter("le héros passe devant Aldric, à %.1f m" % corps.global_position.distance_to(aldric.global_position))
			dire(reglages.get("passe", []))
	var centre: Array = reglages.get("centre", [100.0, -105.0])
	var loin := Vector2(corps.global_position.x - float(centre[0]), corps.global_position.z - float(centre[1])).length()
	if not _arrive:
		if loin > float(reglages.get("pres_m", 75.0)):
			return
		_arrive = true
		noter("passage : lac, héros à %.0f m du milieu" % loin)
		dire(reglages.get("arrivee", []))
	if _appeles:
		return
	_reessai -= delta
	if _reessai > 0.0:
		return
	_reessai = float(reglages.get("reessai_s", 10.0))
	_essais += 1
	var horloge := HorlogeDuMonde.de(self)
	if horloge == null:
		noter("lac : pas d'horloge du monde ici, les dragons viendront à leur heure")
		_appeles = true
		return
	if horloge.en_cours() == DRAGONS:
		noter("lac : les dragons sont déjà en chemin (%s)" % horloge.etat(DRAGONS))
		_appeles = true
		return
	var refus: String = horloge.appeler(DRAGONS)
	if refus == "":
		noter("lac : les dragons sont appelés (essai %d)" % _essais)
		_appeles = true
	else:
		noter("lac : dragons pas encore, essai %d : %s" % [_essais, refus])


# Cethiel morte, l'étape est finie : Aldric rentre, et le nœud s'en va.
func _etape_passee() -> bool:
	if deroulement == null or etape.is_empty():
		return false
	if str(deroulement.etape_en_cours().get("id", "")) == str(etape.get("id", "")):
		return false
	if not est_finie():
		noter("lac : l'étape %s est finie" % etape.get("id", "?"))
		_rendre_aldric()
		_finie = true
		queue_free()
	return true


func _rendre_aldric() -> void:
	if aldric == null or not is_instance_valid(aldric):
		return
	aldric.global_transform = _place_d_aldric
	noter("Aldric retourne à sa place")
	aldric = null


func _exit_tree() -> void:
	_rendre_aldric()
