extends ProgressBar
## Jauge de vitesse, entre la barre de mana et le suivi des quêtes : visible
## seulement pendant un vol où l'on peut piquer. Se remplit en descendant, se vide
## en montant (vol_plane.gd).

## Le vol montré ; main.gd donne celui de son joueur.
var vol: Node


func _process(_delta: float) -> void:
	visible = vol != null and vol.pique_possible()
	if visible:
		value = vol.jauge()
