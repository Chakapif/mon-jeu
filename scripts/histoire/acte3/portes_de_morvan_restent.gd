extends Node
## =============================================================================
## portes_de_morvan_restent.gd — Les portes de Morvan, reposées dans la cour à la carte rouverte
## =============================================================================
## Décor qui dure (champ « decor » de 14_vorndrak.json, si « fait:portails_morvan ») : les
## portes que Morvan ouvre à la quête 12 (portails_de_morvan.gd) ne vivent que tant que la
## partie est ouverte. Rechargée, la cour serait vide : plus de clairière de Garlon, plus de
## tombe du Livre. Ce nœud, posé à chaque ouverture de carte, les repose quand le héros entre
## dans la cour (« cour », « cour_m » de la scène « visiteur », acte3/scenes.json), comme Morvan :
## devant lui, de l'autre côté. Ce qui s'ouvre dépend de la mémoire du monde, comme avant.
## Encore là (la partie n'a pas été fermée) : il ne fait rien. Elles se posent sur la carte, là où la
## scène de Morvan (visiteur.gd) pose les siennes : un seul jeu, qui s'en va avec elle. Tout au journal.

const PortailsDeMorvan := preload("res://scripts/histoire/acte3/portails_de_morvan.gd")
const SceneActe3 := preload("res://scripts/histoire/acte3/scene_acte3.gd")
const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const GUET_S := 1.0

var deroulement
var _reglages := {}
var _guet := 0.0
var _fait := false


func poser(le_deroulement, _decor: Dictionary) -> void:
	deroulement = le_deroulement
	_reglages = SceneActe3.lire("visiteur")
	if _deja_la() != null:
		_fait = true
		_noter("portes de Morvan déjà là : rien à reposer")
	else:
		_noter("portes de Morvan à reposer : elles attendent le héros dans la cour")


func _process(delta: float) -> void:
	if _fait or deroulement == null:
		return
	_guet -= delta
	if _guet > 0.0:
		return
	_guet = GUET_S
	if _deja_la() != null:
		_fait = true
		return
	var corps := get_tree().get_first_node_in_group("joueur") as Node3D
	var sauvegarde := get_node_or_null("/root/Sauvegarde")
	if corps == null or (sauvegarde != null and str(sauvegarde.carte) not in ["", "essai"]) or PassageMonde.de(corps).ailleurs():
		return
	var cour: Array = _reglages.get("cour", [66.5, -8.0])
	var milieu := Vector3(float(cour[0]), corps.global_position.y, float(cour[1]))
	var ecart := Vector2(corps.global_position.x - milieu.x, corps.global_position.z - milieu.z)
	if ecart.length() > float(_reglages.get("cour_m", 30.0)):
		return
	# Comme Morvan : à quelques pas devant le héros, vers le milieu de la cour ; ses portes derrière lui.
	var vers := (milieu - corps.global_position).slide(Vector3.UP)
	vers = vers.normalized() if vers.length() > 1.0 else -corps.global_basis.z.slide(Vector3.UP).normalized()
	if not vers.is_finite() or vers.length() < 0.5:
		vers = Vector3.FORWARD
	var centre := corps.global_position + vers * float(_reglages.get("devant_m", 9.0))
	var portes: Node3D = PortailsDeMorvan.poser(get_parent(), deroulement, centre, vers)
	_fait = true
	_noter("portes de Morvan reposées dans la cour, autour de %s : %d portes" % [centre.snappedf(0.1), portes.portails.size()])


# Les portes vivantes, à côté de ce décor : sur la carte.
func _deja_la() -> Node:
	var portes := get_parent().get_node_or_null(PortailsDeMorvan.NOM)
	return portes if portes != null and not portes.is_queued_for_deletion() else null


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("histoire", message)
