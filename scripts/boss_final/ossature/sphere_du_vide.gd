extends "res://scripts/effets_zone/vide.gd"
## =============================================================================
## sphere_du_vide.gd — La sphère noire qui s'ouvre dans le Sorcier et l'avale
## =============================================================================
## L'effondrement qu'il lançait lui-même (effets_zone/vide.gd), sans annonce, sans zone et
## sans rien casser : seulement l'image.
##     ouvrir(pied, reglages, 9.0)   au-dessus de ce point du sol
##     grossir(0.5)                  à mi-vie ; à « se_ferme_a », elle se referme
##     se_refermer()                 l'éclat et l'onde


## [param reglages] : ce qui change de « vide / coeur » (effets_zone.json).
func ouvrir(pied: Vector3, reglages: Dictionary, jusqu_a: float) -> void:
	global_position = pied
	fiche = (_lire("vide") as Dictionary).duplicate(true)
	(fiche["coeur"] as Dictionary).merge(reglages, true)
	portee = jusqu_a
	_preparer()
	grossir(0.0)


func grossir(part: float) -> void:
	_suivre(part)


func se_refermer() -> void:
	age = 0.0
	_frapper()


func _process(delta: float) -> void:
	if age < 0.0:
		return
	age += delta
	_apres()


# Aucun bloc n'est arraché au sol : ce qu'elle avale, c'est lui.
func _blocs_en_orbite() -> Array[MultiMeshInstance3D]:
	return []
