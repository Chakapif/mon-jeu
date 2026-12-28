extends "res://scripts/effets_zone/effet_zone.gd"
## annonce.gd — L'annonce seule : au coup, tout retombe et le sol reste entier.
## Pour toute attaque qui a déjà son propre effet de coup. Donner « boss » et « geste »
## avant annoncer() ; mode d'emploi en tête de effet_zone.gd.


func _init() -> void:
	super()
	style = "annonce"
	boss = "pierre"
	geste = "esquiver"
