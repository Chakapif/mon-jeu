extends Node
## =============================================================================
## creux.gd — Le héros resté dans un creux du grand siège : où, combien de temps, comment il en sort
## =============================================================================
## Enfant de la nuit (nuit.gd) : carte.gd le pose, les tests aussi. Un creux : du sol plus haut que
## le héros dans les huit directions (relief.exr). Le relief n'en a plus dont on ne sort pas à pied
## (outils/grand_siege/relief.py les cherche) ; s'il en reste un, le journal dit où.
## Réglages : data/mondes/grand_siege/creux.json. Trace : « [siege] creux » dans le journal.

const DONNEES := "res://scripts/bdd/data/mondes/grand_siege/creux.json"

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
## Secondes passées dans le creux où il est, 0 hors d'un creux.
var depuis_s := 0.0
## Vrai une fois sa ligne écrite, jusqu'à ce qu'il en sorte.
var note := false

var _attente := 0.0
var _dernier := Vector3.INF
var _bord := 0.0
var _encore := 0.0


func _physics_process(delta: float) -> void:
	_attente += delta
	if _attente < float(reglages["toutes_les_s"]):
		return
	var pas := _attente
	_attente = 0.0
	var lui: CharacterBody3D = get_parent().heros()
	if lui == null:
		return
	var ici := lui.global_position
	var bond := _dernier != Vector3.INF and ici.distance_to(_dernier) > float(reglages["saut_m"])
	_dernier = ici
	var vivant: bool = get_node("/root/Joueur").personnage.est_vivant()
	var bord := bord_autour(ici)
	if vivant and not bond and bord >= float(reglages["bord_m"]):
		depuis_s += pas
		_bord = maxf(_bord, bord)
		if not note and depuis_s >= float(reglages["apres_s"]):
			note = true
			_encore = 0.0
			_noter("creux : le héros y est depuis %.0f s, en %s, le sol plus haut de %.1f m tout autour" % [depuis_s, _ou(ici), bord])
		elif note:
			_encore += pas
			if _encore >= float(reglages["encore_toutes_les_s"]):
				_encore = 0.0
				_noter("creux : le héros y est toujours, depuis %.0f s, en %s" % [depuis_s, _ou(ici)])
		return
	if note:
		var comment := "par la mort" if not vivant else ("sans marcher, déplacé d'un coup" if bond else "à pied")
		_noter("creux : le héros en sort après %.0f s, %s, en %s (bords jusqu'à %.1f m)" % [depuis_s, comment, _ou(ici), _bord])
	depuis_s = 0.0
	note = false
	_bord = 0.0


## De combien le sol monte autour de ce point au moins, sur les huit directions (m) : plus de
## bord_m partout, c'est un creux.
func bord_autour(ici: Vector3) -> float:
	var rayon := float(reglages["rayon_m"])
	var moins := INF
	for k in 8:
		var sens := Vector2.from_angle(k * TAU / 8)
		var plus_haut := -INF
		for r: float in [1.5, rayon * 0.5, rayon * 0.75, rayon]:
			var p := Vector2(ici.x, ici.z) + sens * r
			plus_haut = maxf(plus_haut, get_parent().hauteur(p.x, p.y) - ici.y)
		moins = minf(moins, plus_haut)
	return moins


func _ou(ici: Vector3) -> String:
	return get_node("/root/Debug").lieu(ici)


func _noter(message: String) -> void:
	get_parent().noter(message)
