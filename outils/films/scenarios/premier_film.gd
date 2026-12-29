extends "res://outils/films/film.gd"
## Le plus petit film : le héros va voir Gaspard. À recopier pour commencer le tien.


func raconter() -> void:
	var gaspard: Node3D = carte.get_node("Pnjs/Gaspard")
	titrer("Mon premier film", "Le héros va voir le marchand")
	await pilote.aller(self, gaspard.global_position, 3.0, 30.0)
	textes.annoncer("Gaspard", "Un marchand, dans la cour du château.", "Clic droit sur lui.")
	camera.suivre(gaspard, 5.0)
	await secondes(6.0)
