extends "res://scripts/grille_sac.gd"
## =============================================================================
## grille_onglet.gd — Une grille qui ne montre qu'un morceau d'un inventaire
## =============================================================================
## Pour le coffre à onglets (fenetre_coffre.gd) : 25 cases à partir de [member decalage].
## La case 0 de la grille est la case « decalage » du coffre ; tout ce qui sort d'ici
## (glisser, poser, clic droit) parle en cases du coffre.

var decalage := 0


func prise(rang: int, cle: String) -> Dictionary:
	return super(rang + decalage, cle)


func poser(donnees: Dictionary, rang: int) -> void:
	var avant: Array = _inventaire.cases() if _inventaire != null else []
	super(donnees, rang + decalage)
	if _inventaire != null and donnees.get("inventaire") == _inventaire and _inventaire.cases() != avant:
		get_node("/root/Debug").noter("butin", "coffre personnel : déplacé %s, case %d -> case %d (onglet %d)" % [
			donnees["cle"], donnees["rang"] + 1, rang + decalage + 1, floori(float(rang + decalage) / maxi(get_child_count(), 1)) + 1])


func _sur_clic_droit(cle: String, case: CaseObjet) -> void:
	utilise.emit(cle)
	case_choisie.emit(case.rang + decalage)
