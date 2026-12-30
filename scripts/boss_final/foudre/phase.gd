extends Node3D
## Une phase du combat contre l'Élémentaire. La plateforme la crée, la commence,
## et la supprime à la fin : rien à remettre à zéro. [member p] est la plateforme.

signal finie

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")

var p: Node3D
## Les attaques de l'Élémentaire, l'une après l'autre : [nom, secondes avant la suivante].
var _suite: Array = []
var _rang := 0
var _attente := 0.0


func commencer() -> void:
	pass


## Où revient un joueur que l'esprit de la foudre a rattrapé.
func point_de_retour(_joueur: Node3D) -> Vector3:
	return p.arene.global_position


## L'esprit vient de le reposer.
func apres_retour(_joueur: Node3D) -> void:
	pass


## Il peut de nouveau agir.
func fin_de_punition(_joueur: Node3D) -> void:
	pass


## Garde [param point] sur le sol où l'on se bat, à [param marge] mètres du bord.
func sur_le_sol(point: Vector3, marge: float) -> Vector3:
	var la: Vector3 = p.arene.ramener(point, marge)
	return Vector3(la.x, p.arene.global_position.y, la.z)


## Où tombera le prochain éclair du ciel : là où [param joueur] sera. {} : pas
## maintenant. Voir eclairs_du_ciel.gd.
func ou_frapper(_joueur: Node3D) -> Dictionary:
	return {}


## En avant de sa course, ou à ses pieds s'il ne bouge pas.
func devant_lui(joueur: Node3D) -> Vector3:
	var r: Dictionary = Formes.reglages()["eclairs_du_ciel"]
	var elan: Vector3 = joueur.velocity * float(r["avance_s"])
	return sur_le_sol(joueur.global_position + Vector3(elan.x, 0.0, elan.z), float(r["bord_m"]))


# Une attaque de la liste, puis son attente avant la suivante.
func _derouler(delta: float, source: Node3D) -> void:
	_attente -= delta
	if _attente > 0.0 or _suite.is_empty():
		return
	var ligne: Array = _suite[_rang % _suite.size()]
	_rang += 1
	_attente += float(ligne[1])
	var cible: Node3D = p.le_plus_proche(source.global_position)
	if cible == null:
		return
	if ligne[0] == "eclair":
		p.ciel.annoncer(devant_lui(cible))
		if source.has_method("geste"):
			source.geste("appel", float(Formes.reglages()["eclairs_du_ciel"]["annonce_s"]))
	else:
		p.attaques.lancer(ligne[0], source, cible)
