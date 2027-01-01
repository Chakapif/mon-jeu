extends CanvasLayer
## =============================================================================
## fleches_des_derniers.gd — Où sont les derniers squelettes de la vague
## =============================================================================
## Posé par vagues_chateau.gd, et par vagues.gd là où l'histoire se joue. Quand il en reste peu : une flèche rouge au bord de
## l'écran pour chacun, ou un petit triangle au-dessus de lui s'il est visible.
## Réglages : assauts.json, plaisirs, « trois_derniers ».
## La même, dorée, mène au coin ouvert (epreuves.gd).

const Assaut := preload("res://scripts/assaut.gd")
const ROUGE := Color(0.95, 0.2, 0.15)
const AU_DESSUS := Vector3.UP * 2.3
## Le cadre où restent les flèches : ni barres de vie, ni minimap, ni sorts dessus.
const MARGE_COTE := 60.0
const MARGE_HAUT := 100.0
const MARGE_BAS := 170.0
const MINIMAP := Vector2(225.0, 285.0)  # coin en haut à droite

var _restants := Callable()
var _heros: Node3D
var _fiche := {}
var _couleur := ROUGE
var _reperes: Array[Dictionary] = []
var _dessin: Control
var _couleur := ROUGE
var _marge_bas := MARGE_BAS


## [param restants] : rend les ennemis de la vague encore debout ou à venir, ou tout autre
## nœud à montrer. [param fiche] : ses réglages, ceux des trois derniers si elle est vide.
func _init(restants: Callable, heros: Node3D, fiche := {}, couleur := ROUGE) -> void:
	name = "FlechesDesDerniers"
	layer = 1
	_restants = restants
	_heros = heros
	_fiche = fiche if not fiche.is_empty() else Assaut.reglages()["plaisirs"]["trois_derniers"]
	_couleur = couleur


func _ready() -> void:
	_dessin = Control.new()
	_dessin.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dessin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dessin.draw.connect(_dessiner)
	add_child(_dessin)
	set_process(_fiche["actif"])


## Les repères affichés : [{"place", "angle", "dehors", "metres"}].
func reperes() -> Array[Dictionary]:
	return _reperes


func _process(_delta: float) -> void:
	var avant := _reperes.size()
	_reperes.clear()
	var camera := get_viewport().get_camera_3d()
	var ennemis: Array = _restants.call().filter(func(e) -> bool: return is_instance_valid(e))
	if camera != null and ennemis.size() <= int(_fiche["nombre"]):
		for ennemi: Node3D in ennemis:
			_reperes.append(_repere(camera, ennemi.global_position))
	if avant > 0 or not _reperes.is_empty():
		_dessin.queue_redraw()


func _repere(camera: Camera3D, ou: Vector3) -> Dictionary:
	var ecran := get_viewport().get_visible_rect().size
	var metres := roundi(ou.distance_to(_heros.global_position))
	var tete := ou + AU_DESSUS
	if not camera.is_position_behind(tete):
		var place := camera.unproject_position(tete)
		if Rect2(Vector2.ZERO, ecran).has_point(place) and not _sous_la_minimap(place, ecran):
			return {"place": place, "angle": PI / 2.0, "dehors": false, "metres": metres}
	# Dans le repère de la caméra : derrière elle, une projection serait à l'envers.
	var vers := camera.global_transform.basis.inverse() * (ou - camera.global_position)
	var direction := Vector2(vers.x, -vers.y)
	if camera.is_position_behind(tete):
		direction.y = absf(vers.z)
	direction = direction.normalized() if direction.length() > 0.01 else Vector2.DOWN
	return {"place": _au_bord(direction, ecran), "angle": direction.angle(), "dehors": true, "metres": metres}


func _au_bord(direction: Vector2, ecran: Vector2) -> Vector2:
	var centre := ecran / 2.0
	var cadre := Rect2(MARGE_COTE, MARGE_HAUT, ecran.x - 2.0 * MARGE_COTE, ecran.y - MARGE_HAUT - _marge_bas)
	var pas := INF
	if absf(direction.x) > 0.001:
		pas = minf(pas, ((cadre.end.x if direction.x > 0.0 else cadre.position.x) - centre.x) / direction.x)
	if absf(direction.y) > 0.001:
		pas = minf(pas, ((cadre.end.y if direction.y > 0.0 else cadre.position.y) - centre.y) / direction.y)
	var place := centre + direction * pas
	if _sous_la_minimap(place, ecran):
		if direction.x > absf(direction.y):
			place.y = MINIMAP.y
		else:
			place.x = ecran.x - MINIMAP.x
	return place


func _sous_la_minimap(place: Vector2, ecran: Vector2) -> bool:
	return place.x > ecran.x - MINIMAP.x and place.y < MINIMAP.y


func _dessiner() -> void:
	for repere in _reperes:
		var taille := 18.0 if repere["dehors"] else 11.0
		var pointe := PackedVector2Array([Vector2(taille, 0.0), Vector2(-taille * 0.7, -taille * 0.75), Vector2(-taille * 0.7, taille * 0.75)])
		var bord := pointe.duplicate()
		for i in 3:
			pointe[i] = pointe[i].rotated(repere["angle"]) + repere["place"]
			bord[i] = (bord[i] * 1.35).rotated(repere["angle"]) + repere["place"]
		_dessin.draw_colored_polygon(bord, Color(0.0, 0.0, 0.0, 0.8))
		_dessin.draw_colored_polygon(pointe, _couleur)
		if repere["dehors"]:
			_ecrire_la_distance(repere["place"] + Vector2(-20.0, 38.0), repere["metres"])


func _ecrire_la_distance(ou: Vector2, metres: int) -> void:
	var police := ThemeDB.fallback_font
	var texte := "%d m" % metres
	_dessin.draw_string_outline(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
	_dessin.draw_string(police, ou, texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
