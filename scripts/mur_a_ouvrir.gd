extends "res://scripts/cible_de_mission.gd"
## =============================================================================
## mur_a_ouvrir.gd — La moitié d'un mur du château, pour un ennemi en mission
## =============================================================================
##     ennemi.marche.viser(MurAOuvrir.creer(mur, -1, devant, 1))
## Une cible comme une autre (cible_de_mission.gd), sauf que ses coups vont au mur
## (mur_cassable.gd) et qu'il se place bien en face pour la frapper. Percé, par lui ou par
## un autre, elle ne tient plus : sa mission lui en donne une autre.
##
## Chaque coup se voit et s'entend venir : la pierre tremble pendant qu'il lève les poings.

const PRECISION := 0.9  # m : à moins de ça de sa place, il est en face

var mur: Node3D
var moitie := 1            ## -1 ou 1 : de quel côté du contrefort
var place := Vector3.ZERO  ## là où il se tient, au sol
var force := 1             ## coups par choc (mur_cassable.gd)


static func creer(le_mur: Node3D, cote: int, devant: Vector3, coups: int) -> Node3D:
	var cible: Node3D = (load("res://scripts/mur_a_ouvrir.gd") as GDScript).new()
	cible.name = "MurAOuvrir"
	cible.nom = "le mur"
	cible.mur = le_mur
	cible.moitie = cote
	cible.place = devant
	cible.force = coups
	le_mur.add_child(cible, true)
	cible.global_position = le_mur.milieu(cote)
	return cible


func est_debout() -> bool:
	return mur.etat()[0 if moitie < 0 else 1] < int(mur.reglages["coups"])


func bord(_depuis: Vector3) -> Vector3:
	return place


## mission.gd le demande avant de le laisser frapper.
func en_place(ennemi: Node3D) -> bool:
	return Vector2(ennemi.global_position.x - place.x, ennemi.global_position.z - place.z).length() < PRECISION


func prevenir(ennemi: Node3D, duree: float) -> void:
	mur.fremir(moitie, duree)
	_jouer("coup_annonce", ennemi.global_position)


func recevoir(_montant: int, de: Node3D) -> void:
	if not est_debout():
		return
	_jouer("rocher_casse", global_position)
	mur.encaisser(force, global_position, global_position - de.global_position)
	touchee.emit(0, de)
	if not est_debout():
		detruite.emit(de)


func _jouer(son: String, ou: Vector3) -> void:
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer(son, ou)
