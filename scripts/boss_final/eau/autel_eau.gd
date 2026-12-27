extends "res://scripts/boss_final/ossature/autel.gd"
## =============================================================================
## autel_eau.gd — L'autel de l'eau, là où était la gueule du Kraken
## =============================================================================
## L'autel commun, avec une vasque et une haute colonne d'eau claire : on la voit
## de toute la boule.


func _creer_pierre() -> void:
	super()
	var eau := Dalle._lueur(couleur.lightened(0.5), 0.45)
	# rayon du bas, rayon du haut, hauteur, place
	for etage: Array in [[1.1, 1.1, 0.1, 1.25], [0.35, 1.0, 16.0, 9.3]]:
		var forme := CylinderMesh.new()
		forme.bottom_radius = etage[0]
		forme.top_radius = etage[1]
		forme.height = etage[2]
		forme.radial_segments = 12
		forme.material = eau
		Dalle._maille(self, forme, Vector3(0.0, etage[3], 0.0))
