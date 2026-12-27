extends "res://scripts/dragon_cible.gd"
## =============================================================================
## cible_kraken.gd — Ce que le joueur vise et frappe sur le Kraken
## =============================================================================
## Tout vient de dragon_cible.gd : intouchable (« touchable ») sauf pendant les
## silences, et une vie qui ne descend pas sous « plancher ». En plus, elle se
## tient à la hauteur du joueur le plus proche : on frappe le corps là où on
## arrive, à l'épée comme de loin.

var _rayon_max := 1.0


func _init(fiche: Dictionary = {}) -> void:
	super(fiche)
	remove_from_group("dragons_volants")  # Tab et le vol le mettraient à part
	toujours_ciblable = true
	_rayon_max = rayon_corps


## [param centre] : le milieu du corps, dans le monde.
func suivre(centre: Vector3, demi_hauteur: float, joueurs: Array) -> void:
	var haut := 0.0
	var pres := INF
	for joueur: Node3D in joueurs:
		var loin := joueur.global_position.distance_squared_to(centre)
		if loin < pres:
			pres = loin
			haut = clampf(joueur.global_position.y - centre.y, -demi_hauteur, demi_hauteur)
	global_position = centre + Vector3.UP * haut
	# Le corps est un œuf : plus étroit en haut et en bas.
	rayon_corps = maxf(_rayon_max * sqrt(maxf(1.0 - pow(haut / (demi_hauteur * 1.15), 2.0), 0.05)), 1.0)
