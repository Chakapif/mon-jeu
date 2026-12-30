extends "res://scripts/boss_final/air/cible_griffon.gd"
## cible_benkei.gd — Ce qu'on frappe sur Benkei. Un sabre arraché au pont le touche trois fois
## plus fort, comme les morts d'ici (lame_du_heros.gd) ; benkei.gd l'apprend par « lame_recue ».

signal lame_recue

var monde: Node3D


func subir_degats(montant: int) -> void:
	if montant <= 0 or not touchable or not est_vivant():
		super(montant)
		return
	var fois: float = monde.facteur_de_la_lame(self)
	super(roundi(montant * fois))
	if fois > 1.0:
		lame_recue.emit()


# On le voit toujours : statue, il ne se vise pas, voilà tout.
func hors_d_atteinte() -> bool:
	return not touchable
