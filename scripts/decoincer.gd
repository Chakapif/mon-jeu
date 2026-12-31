extends Node
## =============================================================================
## decoincer.gd — Un filet : le héros coincé dans une forme est remis un peu en arrière
## =============================================================================
## Système « decoincer », carte d'essai, PROVISOIRE ; ses nombres dans data/decoincer.json.
## Il demande à bouger, au sol, et ne bouge pas d'un millimètre pendant « coince_s » : il est
## remis à la dernière place libre de son propre chemin, à moins de « rayon_m ». Jamais
## ailleurs : une place qu'il n'a pas foulée lui-même pourrait être de l'autre côté d'un mur.
## Au journal, « [heros] » : coincé, où, contre quelles formes, et où il est remis.

const REGLAGES := "res://scripts/bdd/data/decoincer.json"
const LEVE_M := 0.25  # remis un peu au-dessus de sa place : il retombe dessus

var reglages: Dictionary
var _heros: CharacterBody3D
var _chemin: Array[Vector3] = []   # ses places libres, de la plus vieille à la plus neuve
var _depuis_la_derniere := 0.0
var _ancre := Vector3.INF
var _immobile := 0.0
var _gene := ""                    # ce qui occupait la dernière place essayée


func _init() -> void:
	name = "Decoincer"
	reglages = JSON.parse_string(FileAccess.get_file_as_string(REGLAGES))
	process_physics_priority = 100  # après player.gd : il lit où le pas l'a mené


func _ready() -> void:
	_heros = get_parent() as CharacterBody3D


func _physics_process(delta: float) -> void:
	if _heros == null or not _heros.is_inside_tree():
		return
	var ici := _heros.global_position
	var demande: bool = _heros.get("en_deplacement") == true and _heros.has_method("direction_demandee") \
		and _heros.direction_demandee() != Vector3.ZERO
	var vol := _heros.get_node_or_null("VolPlane")
	if vol != null and vol.actif() or not demande:
		_immobile = 0.0
		_ancre = ici
		_retenir(ici, delta)
		return
	if _ancre != Vector3.INF and ici.distance_to(_ancre) < float(reglages["bouge_m"]):
		_immobile += delta
	else:
		_immobile = 0.0
		_ancre = ici
	_retenir(ici, delta)
	if _immobile >= float(reglages["coince_s"]):
		_immobile = 0.0
		_remettre(ici)


# Une place tous les « pas_s », au sol et libre, au bout de son chemin.
func _retenir(ici: Vector3, delta: float) -> void:
	_depuis_la_derniere += delta
	if _depuis_la_derniere < float(reglages["pas_s"]) or not _heros.is_on_floor():
		return
	if not _chemin.is_empty() and _chemin[-1].distance_to(ici) < float(reglages["ecart_m"]):
		return
	_depuis_la_derniere = 0.0
	_chemin.append(ici)
	if _chemin.size() > int(reglages["places"]):
		_chemin.pop_front()


func _remettre(ici: Vector3) -> void:
	var formes := _formes_touchees()
	var essayees := 0
	_gene = ""
	for i in range(_chemin.size() - 1, -1, -1):
		var place: Vector3 = _chemin[i]
		var loin := place.distance_to(ici)
		if loin > float(reglages["rayon_m"]):
			break
		if loin < float(reglages["ecart_m"]):
			continue
		essayees += 1
		if not _libre(place):
			continue
		_heros.velocity = Vector3.ZERO
		_heros.global_position = place + Vector3.UP * LEVE_M
		_heros.reset_physics_interpolation()
		_chemin.resize(i + 1)
		_noter("coincé %.0f s en %s, contre %s : remis %.1f m en arrière, en %s" % [
			float(reglages["coince_s"]), _ou(ici), formes, loin, _ou(place)])
		return
	_noter("coincé %.0f s en %s, contre %s : aucune place libre de son chemin à moins de %.0f m (%d retenues, %d essayées%s)" % [
		float(reglages["coince_s"]), _ou(ici), formes, float(reglages["rayon_m"]), _chemin.size(), essayees,
		", gênées par " + _gene if _gene != "" else ""])


func _formes_touchees() -> String:
	var noms: Array[String] = []
	for i in _heros.get_slide_collision_count():
		var autre := _heros.get_slide_collision(i).get_collider()
		var nom := str((autre as Node).name) if autre is Node else "?"
		if nom not in noms:
			noms.append(nom)
	return ", ".join(noms) if not noms.is_empty() else "rien de touché"


# La forme du héros, posée là un peu au-dessus du sol, ne mord dans rien (ni lui, ni ce qu'il
# porte).
func _libre(place: Vector3) -> bool:
	var siens: Array[RID] = [_heros.get_rid()]
	for corps in _heros.find_children("*", "CollisionObject3D", true, false):
		siens.append((corps as CollisionObject3D).get_rid())
	for enfant in _heros.get_children():
		if enfant is CollisionShape3D and not enfant.disabled:
			var question := PhysicsShapeQueryParameters3D.new()
			question.shape = enfant.shape
			question.transform = Transform3D(enfant.global_basis, place + Vector3.UP * LEVE_M + (enfant.global_position - _heros.global_position))
			question.collision_mask = _heros.collision_mask
			question.exclude = siens
			var touche := _heros.get_world_3d().direct_space_state.intersect_shape(question, 1)
			if not touche.is_empty():
				var autre: Object = touche[0]["collider"]
				_gene = str((autre as Node).name) if autre is Node else "?"
				return false
	return true


func _ou(p: Vector3) -> String:
	return "(%.2f ; %.2f ; %.2f)" % [p.x, p.y, p.z]


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("heros", quoi)
