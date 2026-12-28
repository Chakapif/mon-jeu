extends "res://scripts/ennemi.gd"
## =============================================================================
## mannequin.gd — Mannequin d'entraînement (scenes/mannequin.tscn)
## =============================================================================
## Un ennemi qui ne bouge pas (distance_detection 0 dans pnjs.json) et ne perd
## jamais de points de vie : la force de chaque coup s'affiche au-dessus de lui,
## comme les dégâts sur les autres ennemis (chiffres_degats.gd). Sur Jeanzantest, où
## ce système est éteint, il montre ses chiffres lui-même.

const DUREE_CHIFFRE := 1.0

var ne_perd_jamais_de_vie := true  # lu par coup_donne.gd


func repoussable() -> bool:
	return false


func subir_degats(montant: int) -> void:
	if montant <= 0:
		return
	_jouer(anim_touche, true)
	get_tree().create_timer(0.6).timeout.connect(_jouer.bind(anim_repos))
	if Styles.actif() and not Catalogue.systeme_actif("chiffres_degats"):
		_montrer(montant)


func _montrer(montant: int) -> void:
	var chiffre := Label3D.new()
	chiffre.text = str(montant)
	chiffre.add_to_group("chiffres_de_degats")
	chiffre.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chiffre.no_depth_test = true
	chiffre.pixel_size = 0.01
	chiffre.font_size = 64
	chiffre.outline_size = 12
	chiffre.modulate = Color(1.0, 0.85, 0.3)
	chiffre.position = Vector3(randf_range(-0.4, 0.4), 2.2, 0.0)
	add_child(chiffre)
	var glisse := chiffre.create_tween()
	glisse.tween_property(chiffre, "position:y", 3.2, DUREE_CHIFFRE)
	glisse.tween_callback(chiffre.queue_free)
