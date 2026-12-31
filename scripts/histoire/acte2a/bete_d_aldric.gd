extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## bete_d_aldric.gd — Quête 7 : la bête qui a brisé sa chaîne est toujours là, à abattre
## =============================================================================
## Son combat est celui du jeu (elephants_guerre.gd), inchangé ; sa mort finit l'étape (« cible »).
## Le héros sur place et aucune bête vivante (abattue par une vague, perdue) : elle revient à son poste.

const SANS_ELLE_S := 5.0

var _sans := 0.0


func _suivre() -> void:
	var elles := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node) -> bool:
		return e is Node3D and e.get("donnees") is Dictionary and str(e.donnees.get("id", "")) == str(etape["cible"]) and e.est_vivant())
	if not elles.is_empty():
		_sans = 0.0
		montrer(elles[0].global_position)
		return
	if not sur_place() or get_tree().get_first_node_in_group("elephants_guerre") == null:
		return  # au loin, la bulle des ennemis l'a rangée
	_sans += VEILLE_S
	if _sans >= SANS_ELLE_S:
		_sans = 0.0
		var poste := vecteur(etape["lieu"])
		get_tree().get_first_node_in_group("elephants_guerre").poser(poste, float(_regle.get("cap_deg", 0.0)))
		noter("étape %s : aucune bête vivante, elle revient en (%.0f, %.0f)" % [id_etape, poste.x, poste.z])
