extends "res://scripts/histoire_acte2b/commun.gd"
## =============================================================================
## coffre_du_matin.gd — Quête 11, l'aube : ce que la nuit a laissé au pied de la grande salle
## =============================================================================
## Étape « coffre » de 11_la_nuit_du_grand_siege.json. Le coffre est celui du siège
## (grand_siege/coffre_de_l_aube.gd) ; ici on attend seulement qu'il soit vidé. Aucun coffre sur
## la carte au bout de « sans_coffre_s », ou la partie rouverte ailleurs : l'étape passe, rien n'attend.

var _sans := 0.0


func _physics_process(delta: float) -> void:
	if not encore_la():
		return
	var coffre := _coffre()
	if coffre == null:
		_sans += delta
		if _sans >= float(reglages.get("sans_coffre_s", 6.0)):
			_finir("aucun coffre ici")
	elif bool(coffre.get("_vide")):
		_finir("vidé")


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
