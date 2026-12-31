extends Label
## =============================================================================
## sous_titre.gd — La phrase de l'histoire à l'écran : un clic dessus la passe
## =============================================================================
## Une fenêtre ouverte (groupe « panneaux ») garde ses clics : là où la phrase passe devant
## un de ses boutons, le clic va au bouton. La phrase s'écrit par-dessus, elle ne prend rien.


func _has_point(point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return false
	var ici := get_global_transform() * point
	return not get_tree().get_nodes_in_group("panneaux").any(func(panneau: Control) -> bool:
		return panneau.is_visible_in_tree() and panneau.get_global_rect().has_point(ici))
