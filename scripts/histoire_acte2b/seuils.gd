extends Node
## =============================================================================
## seuils.gd — Ce qu'on se dit devant les vieilles pierres du pays derrière la porte
## =============================================================================
## Décor qui dure (« decor » de 11_la_nuit_du_grand_siege.json), posé à chaque ouverture de la
## carte. Les lieux sont ceux du pays (mondes/nord/lieux.json), reconnus à leur id ; ici, une
## phrase la première fois que le héros en approche, gardée dans la mémoire du monde
## (« vu:seuil_<id> »). Rien n'y oblige, rien n'y mène ailleurs. Tout est dans la fiche.

const Monde := preload("res://scripts/monde/monde.gd")
const PAYS := "nord"
const GROUPE_PAYS := &"pays_voisins"

var _deroulement
var _a_dire := {}   # id -> [place sur la carte, distance, phrase]
var _attente := 0.0


func poser(deroulement, decor: Dictionary) -> void:
	_deroulement = deroulement
	var pays := get_tree().get_first_node_in_group(GROUPE_PAYS) as Node3D
	if pays == null:
		get_node("/root/Debug").noter("histoire", "les seuils : pas de pays voisin sur cette carte")
		return
	for id: String in decor["phrases"]:
		if deroulement.memoire().sait("vu:seuil_" + id):
			continue
		var lieu := Monde.lieu(PAYS, id)
		if lieu.is_empty():
			get_node("/root/Debug").noter("histoire", "les seuils : lieu inconnu « %s »" % id)
			continue
		_a_dire[id] = [Vector2(float(lieu["x"]) + pays.position.x, float(lieu["z"]) + pays.position.z),
			float(lieu.get("rayon_m", 10.0)) + float(decor.get("marge_m", 12.0)), str(decor["phrases"][id])]
	get_node("/root/Debug").noter("histoire", "les seuils : %d à voir" % _a_dire.size())


func _process(delta: float) -> void:
	_attente -= delta
	if _attente > 0.0 or _a_dire.is_empty():
		return
	_attente = 0.5
	var heros := get_tree().get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return
	var ici := Vector2(heros.global_position.x, heros.global_position.z)
	for id: String in _a_dire.keys():
		if ici.distance_to(_a_dire[id][0]) > _a_dire[id][1]:
			continue
		var phrase: String = _a_dire[id][2]
		_a_dire.erase(id)
		_deroulement.memoire().noter("vu:seuil_" + id)
		get_node("/root/Debug").noter("histoire", "passage : seuil %s vu" % id)
		_deroulement.dire(phrase)
		return
