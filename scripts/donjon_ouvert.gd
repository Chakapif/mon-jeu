extends "res://scripts/batiment_ouvert.gd"
## =============================================================================
## donjon_ouvert.gd — Le donjon s'ouvre : une vraie porte, on monte sur le toit
## =============================================================================
## Mécanisme commun (système « donjon_ouvert »), posé par main.gd sous le nœud
## Donjon du château ; le principe est dans batiment_ouvert.gd. La fausse porte,
## l'intérieur et la trappe sont découpés, puis scenes/donjon_ouvert.tscn apporte
## les murs, l'escalier, les torches et les collisions. Tout s'y déplace à la main
## dans Godot.
##
## Repère : la porte est vers +Z, avant le quart de tour.

## Poteaux des volées hautes, qui pendraient dans le vide (repère du modèle).
@export var poteaux: Array[AABB] = []
## Où le joueur est à l'abri : dedans, et sur le toit.
@export var abris: Array[AABB] = []


func _amenager() -> void:
	for volee: Node3D in [$Salle/Escalier/Volee2, $Salle/Escalier/Volee3]:
		_percer(volee, _boites(poteaux), false)
	# Le battant du modèle de porte laisse la place à porte_battante.tscn.
	$Salle/Murs/Porte.find_child("wall_doorway_door", true, false).visible = false
	var hauteur := Catalogue.reglage("tremplin_donjon_hauteur_m")
	if hauteur > 0.0:
		$Haut/Tremplin.reglages_propres = {"hauteur_saut": hauteur}
	else:  # carte de jeu : un toit sans tremplin
		$Haut/Tremplin.free()


func porte(point: Vector3) -> bool:
	var p := _batiment.to_local(point)
	return abris.any(func(abri: AABB) -> bool: return abri.has_point(p))


# Le dernier abri est le toit.
func au_sommet(point: Vector3) -> bool:
	return abris[-1].has_point(_batiment.to_local(point))
