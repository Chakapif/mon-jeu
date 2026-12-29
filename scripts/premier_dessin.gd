extends RefCounted
## =============================================================================
## premier_dessin.gd — Dessiner une matière une fois, sans que personne la voie
## =============================================================================
## Avec gl_compatibility, Godot compile une matière à son premier dessin : le jeu gèle un
## instant. On la dessine donc à l'avance, mais jamais devant la caméra : l'écran
## « Chargement… » n'est pas toujours là (système rallumé avec F1, effet créé en jouant), et
## on verrait une rangée de petits carreaux de couleur. Derrière elle, la carte graphique
## reçoit la matière et n'en peint aucun pixel.
##
##     temoin.global_transform = PremierDessin.derriere(camera)  # à chaque image : elle tourne
##     PremierDessin.garder(temoin)                              # après avoir ajouté ce qu'on essaie

const MARGE := 200.0  # mètres : assez pour que Godot les croie dans le champ


## Un endroit que [param camera] ne voit pas, à [param loin] mètres dans son dos.
static func derriere(camera: Camera3D, loin := 4.0) -> Transform3D:
	return camera.global_transform.translated_local(Vector3(0.0, 0.0, loin))


## Sans cela, ce qui est hors du champ ne serait pas dessiné du tout, donc pas compilé.
static func garder(temoin: Node3D) -> void:
	for forme: GeometryInstance3D in temoin.find_children("*", "GeometryInstance3D", true, false):
		forme.extra_cull_margin = MARGE
