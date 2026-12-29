extends RefCounted
## =============================================================================
## regles_combat.gd — Le compte des éléments, des barrières et des échecs
## =============================================================================
## Aucune scène ici : seulement les règles, faciles à vérifier.
##
## Une phase = le nombre d'éléments posés dans le Néant (0 à 5). À la phase p, le
## Sorcier se bat de « debut » (100 % − 20 % × p) à « fin » (20 % plus bas), puis
## met sa barrière. Un échec retire un élément au hasard : le Sorcier regagne donc
## pile un morceau, et se retrouve à la barrière d'avant, qu'il remet aussitôt.
##
## On va toujours chercher le premier élément qui manque, dans l'ordre des
## passages : c'est l'élément perdu, et celui d'avant, qui en est la clé (la bulle
## de l'air pour l'eau...), est toujours là.

const ELEMENTS := ReglagesBossFinal.ELEMENTS

## Les éléments posés, dans l'ordre où ils l'ont été.
var poses: Array = []
var tirage := RandomNumberGenerator.new()

var _part: float


func _init() -> void:
	tirage.randomize()
	_part = float(ReglagesBossFinal.lire("ossature")["combat"]["part_par_phase"])


func phase() -> int:
	return poses.size()


## Part de vie du Sorcier au début de la phase.
func debut() -> float:
	return maxf(1.0 - _part * phase(), 0.0)


## Part de vie où il remet sa barrière.
func fin() -> float:
	return maxf(1.0 - _part * (phase() + 1), 0.0)


## Le passage à faire à la prochaine barrière ; "" quand les cinq sont posés.
func suivant() -> String:
	for element: String in ELEMENTS:
		if not element in poses:
			return element
	return ""


func complet() -> bool:
	return suivant() == ""


func poser(element: String) -> void:
	if element in ELEMENTS and not element in poses:
		poses.append(element)


func retirer(element: String) -> void:
	poses.erase(element)


## Le Sorcier a fini son sort : l'élément qu'il détruit, déjà retiré. "" : il n'y
## en avait aucun, c'est la mort.
func echouer() -> String:
	if poses.is_empty():
		return ""
	var perdu: String = poses[tirage.randi_range(0, poses.size() - 1)]
	retirer(perdu)
	return perdu


## Les [param nombre] premiers éléments, posés d'un coup (essais).
func aller_a(nombre: int) -> void:
	poses = ELEMENTS.slice(0, clampi(nombre, 0, ELEMENTS.size()))


## Sa taille en mètres : 38 % de plus à chaque élément posé, d'un cran de moins
## après un échec.
func taille() -> float:
	var fiche: Dictionary = ReglagesBossFinal.lire("ossature")["sorcier"]
	return float(fiche["taille"]) * pow(float(fiche["grandit"]), phase())
