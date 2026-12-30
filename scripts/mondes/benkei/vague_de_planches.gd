extends Node3D
## =============================================================================
## vague_de_planches.gd — Le pont se soulève et court des deux côtés : il faut sauter
## =============================================================================
## Après le choc de la masse. Deux rangs de planches se dressent sur place : c'est l'annonce
## (« attend_s »). Puis ils filent, un vers chaque bout.
## Chaque front ne blesse qu'une fois, et seulement qui a les pieds sur le pont.
## Réglages : « vague » de l'attaque « masse », dans benkei.json.

signal touche(joueur: Node3D)
signal finie

const RANGS := 5          # planches par front
const PAS := 0.27         # m entre deux planches, comme le vrai tablier
const TROP_HAUT := 0.45   # m au-dessus du pont : il a sauté

var _monde: Node3D
var _fiche: Dictionary
var _depart := 0.0
var _parcouru := 0.0
var _attend := 0.0        # secondes avant qu'elle parte
var _planches: MultiMesh
var _deja: Array = []


func _init(monde: Node3D, x: float, fiche: Dictionary, deja_touches: Array) -> void:
	name = "Vague"
	_monde = monde
	_depart = x
	_fiche = fiche
	_parcouru = fiche["part_a_m"]
	_attend = fiche["attend_s"]
	_deja = deja_touches.duplicate()  # une faute ne se paie pas deux fois
	var planche := BoxMesh.new()
	planche.size = Vector3(0.25, 0.09, 4.7)
	_planches = MultiMesh.new()
	_planches.transform_format = MultiMesh.TRANSFORM_3D
	_planches.use_colors = true  # piece_lune.gdshader : noir, c'est du bois
	_planches.mesh = planche
	_planches.instance_count = RANGS * 2
	for i in RANGS * 2:
		_planches.set_instance_color(i, Color.BLACK)
	var vue := MultiMeshInstance3D.new()
	vue.multimesh = _planches
	vue.material_override = monde.matiere("bois")
	vue.custom_aabb = AABB(Vector3(-18, -1, -3), Vector3(36, 7, 6))
	add_child(vue)
	_lever()


func en_route() -> bool:
	return _attend <= 0.0


func fronts() -> Array[float]:
	return [_depart - _parcouru, _depart + _parcouru]


func _physics_process(delta: float) -> void:
	if _attend > 0.0:
		_attend -= delta
		_lever()
		return
	_parcouru += float(_fiche["vitesse"]) * delta
	if _parcouru > float(_fiche["loin_m"]):
		finie.emit()
		queue_free()
		return
	_lever()
	for joueur: Node3D in get_tree().get_nodes_in_group("joueur"):
		var ici := _monde.to_local(joueur.global_position)
		if joueur in _deja or not _monde.sur_le_pont(ici.x, ici.z) or ici.y - _monde.tablier(ici.x) > TROP_HAUT:
			continue
		if fronts().any(func(x: float) -> bool: return absf(ici.x - x) < float(_fiche["large_m"]) / 2.0):
			_deja.append(joueur)
			touche.emit(joueur)


# Une bosse : la planche du milieu est la plus haute. Elle monte pendant l'annonce, et retombe
# au bout de sa course.
func _lever() -> void:
	var reste := clampf((float(_fiche["loin_m"]) - _parcouru) / 1.5, 0.0, 1.0) * (1.0 - clampf(_attend / float(_fiche["attend_s"]), 0.0, 1.0))
	for i in RANGS * 2:
		var sens := -1.0 if i < RANGS else 1.0
		var rang := i % RANGS - (RANGS - 1) / 2.0
		var x := clampf(_depart + sens * _parcouru + rang * PAS, -17.0, 17.0)
		var haut := cos(rang / RANGS * PI) * float(_fiche["haute_m"]) * reste
		_planches.set_instance_transform(i, Transform3D(Basis(Vector3.BACK, -rang * 0.28 * sens), Vector3(x, _monde.tablier(x) + haut, 0.0)))
