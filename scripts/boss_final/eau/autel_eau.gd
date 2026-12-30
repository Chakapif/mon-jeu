extends "res://scripts/boss_final/ossature/autel.gd"
## =============================================================================
## autel_eau.gd — L'autel de l'eau, là où était la gueule du Kraken
## =============================================================================
## L'autel commun, en pierre verdie, avec une haute colonne d'eau claire : on la voit de
## toute la boule, pâle tant qu'il est scellé.


var _colonne: MeshInstance3D


func _creer_pierre() -> void:
	tailler("AutelCommun")
	if pierre == null:
		_gravure.set_shader_parameter("teinte", Vector3(0.6, 0.76, 0.72))


func _dresser_la_colonne() -> void:
	_colonne = dresser_une_colonne(self, 0.45, 1.3, 16.0, 1.15, Color(couleur.lerp(Color.WHITE, 0.62), 0.75))
	_montrer_la_colonne()


func ouvrir() -> void:
	super()
	_montrer_la_colonne()


# Pâle tant qu'il est scellé, pleine dès qu'il s'éveille : on le trouve de loin dans les deux cas.
func _montrer_la_colonne() -> void:
	(_colonne.mesh.surface_get_material(0) as ShaderMaterial).set_shader_parameter("presence", 1.0 if ouvert else 0.4)
