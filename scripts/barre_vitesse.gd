extends ProgressBar
## Jauge de vitesse, sous la barre de mana : visible seulement pendant un vol où
## l'on peut piquer. Se remplit en descendant, se vide en montant (vol_plane.gd).


func _process(_delta: float) -> void:
	var vol := get_tree().get_first_node_in_group("vol_plane")
	visible = vol != null and vol.pique_possible()
	if visible:
		value = vol.jauge()
