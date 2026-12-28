extends Node3D
## Une phase du combat contre l'Élémentaire. La plateforme la crée, la commence,
## et la supprime à la fin : rien à remettre à zéro. [member p] est la plateforme.

signal finie

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")

var p: Node3D
var _suite: Array = []
var _rang := 0
var _attente := 0.0


## [param rappel] : l'examen d'avant est raté, on ne refait qu'une petite partie.
func commencer(_rappel: bool) -> void:
	pass


## La phase est gagnée : plus rien n'attaque pendant l'examen.
func suspendre() -> void:
	set_physics_process(false)


## Où revient un joueur que l'esprit de la foudre a rattrapé.
func point_de_retour(_joueur: Node3D) -> Vector3:
	return p.arene.global_position


## L'esprit vient de le reposer.
func apres_retour(_joueur: Node3D) -> void:
	pass


## Où tombera le prochain éclair du ciel : là où [param joueur] sera dans
## [param _secondes]. {} : pas maintenant. Ici, en avant de sa course, ou à ses
## pieds s'il ne bouge pas. Voir eclairs_du_ciel.gd.
func ou_frapper(joueur: Node3D, _secondes: float) -> Dictionary:
	var r: Dictionary = Formes.reglages()["eclairs_du_ciel"]
	var elan: Vector3 = joueur.velocity * float(r["avance_s"])
	var point: Vector3 = p.arene.ramener(joueur.global_position + Vector3(elan.x, 0.0, elan.z), float(r["bord_m"]))
	point.y = p.arene.global_position.y
	return {"point": point}


# Une attaque de la liste, puis son attente avant la suivante. [param sauf] :
# celles qu'on ne lance pas en ce moment (leur attente compte quand même).
func _derouler(delta: float, source: Node3D, sauf: Array = []) -> void:
	_attente -= delta
	if _attente > 0.0 or _suite.is_empty():
		return
	var ligne: Array = _suite[_rang % _suite.size()]
	_rang += 1
	_attente += float(ligne[1])
	var cible: Node3D = p.le_plus_proche(source.global_position)
	if cible != null and not ligne[0] in sauf:
		p.attaques.lancer(ligne[0], source, cible)
