extends Node3D
## =============================================================================
## boucle.gd — Tracer une boucle autour d'un pylône (version courte de la lave)
## =============================================================================
## Compte de combien le joueur a tourné autour de ce point. Un tour complet, dans
## un sens ou dans l'autre, et le fil se referme. À partager plus tard avec les
## boucles du Phénix, qui, elles, se ferment n'importe où.

signal fermee(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")

var _r: Dictionary = Formes.reglages()["phase_circuit"]["boucle"]
var _tours := {}  # joueur -> {"angle": dernier angle, "somme": radians}


func suivre(joueur: Node3D) -> void:
	var ici := joueur.global_position - global_position
	var rayon := Vector2(ici.x, ici.z).length()
	if rayon < float(_r["rayon_min_m"]) or rayon > float(_r["rayon_max_m"]):
		_tours.erase(joueur)  # trop loin : la boucle est à recommencer
		return
	var angle := atan2(ici.z, ici.x)
	if not _tours.has(joueur):
		_tours[joueur] = {"angle": angle, "somme": 0.0}
		return
	var tour: Dictionary = _tours[joueur]
	tour["somme"] += wrapf(angle - tour["angle"], -PI, PI)
	tour["angle"] = angle
	if absf(tour["somme"]) >= TAU * float(_r["tour"]):
		_tours.erase(joueur)
		fermee.emit(joueur)


## De 0 à 1.
func avance(joueur: Node3D) -> float:
	return absf(_tours[joueur]["somme"]) / (TAU * float(_r["tour"])) if _tours.has(joueur) else 0.0


## Où il en est autour du pylône, en radians.
func angle(joueur: Node3D) -> float:
	return _tours[joueur]["angle"] if _tours.has(joueur) else 0.0


func oublier() -> void:
	_tours.clear()
