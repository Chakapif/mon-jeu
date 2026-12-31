extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## coffre_du_matin.gd — Quête 11, l'aube : ce que la nuit a laissé au pied de la grande salle
## =============================================================================
## Étape « coffre » de 11_la_nuit_du_grand_siege.json. Le coffre est celui du siège
## (grand_siege/coffre_de_l_aube.gd) ; ici on attend qu'il se pose, puis qu'il soit vidé. La nuit le
## pose un moment après l'aube (« recompense », « apres_s » de nuit.json) : tant qu'il peut venir, on
## l'attend. « sans_coffre_s » de plus sans lui, ou aucune nuit sur la carte (la partie rouverte
## ailleurs) : il n'y en a pas, l'étape passe et le dit.

var _sans := 0.0
var _vu := false


func _physics_process(delta: float) -> void:
	if not encore_la():
		return
	var coffre := _coffre()
	if coffre == null:
		if _vu:
			_finir("vidé, il n'est plus là")
			return
		_sans += delta
		if _sans >= _il_peut_venir_s() + float(reglages.get("sans_coffre_s", 6.0)):
			dire(reglages.get("sans_coffre", []))
			_finir("aucun coffre ici, attendu %.0f s" % _sans)
		return
	_vu = true
	if bool(coffre.get("_vide")):
		_finir("vidé")


# Le temps que la nuit met à le poser ; 0 sans nuit sur cette carte.
func _il_peut_venir_s() -> float:
	var scene := get_tree().current_scene
	var nuit: Variant = scene.get("nuit") if scene != null else null
	return float(nuit.reglages["recompense"]["apres_s"]) if nuit is Node and nuit.get("reglages") is Dictionary \
		and nuit.reglages.has("recompense") else 0.0


func encore_la() -> bool:
	return en_cours(str(etape.get("id", "")))


## Le repère de la quête (ecran_histoire.gd).
func but_de_l_histoire() -> Variant:
	var coffre := _coffre() as Node3D
	return coffre.global_position if coffre != null and coffre.is_inside_tree() else null


func _finir(comment: String) -> void:
	passage("coffre de l'aube, %s" % comment)
	deroulement.finir_etape(str(etape["id"]))


func _coffre() -> Node:
	var scene := get_tree().current_scene
	var nuit: Variant = scene.get("nuit") if scene != null else null
	var coffre: Variant = (nuit as Node).get("coffre") if nuit is Node else null
	return coffre if is_instance_valid(coffre) and coffre is Node else null
