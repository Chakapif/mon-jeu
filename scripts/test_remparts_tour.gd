extends SceneTree
## Le tour du château par le chemin de ronde (Forteresse du Nord, carte d'essai). Le vrai
## héros marche, à sa vitesse, le long des murs, sans sauter : dans les deux sens, grande
## porte ouverte puis fermée. Chaque endroit où il bute ou tombe est écrit (pièce, place,
## temps) ; on le remet un peu plus loin et il repart, pour tout relever d'un passage.
## Au journal de partie : le premier tour complet (tour_des_remparts.gd).
##   godot --headless --path . -s res://scripts/test_remparts_tour.gd
## Code de sortie 1 si un test échoue.

const Cartes := preload("res://scripts/cartes.gd")
const Calques := preload("res://scripts/calques.gd")
const VITESSE := 5.0      # m/s, la course du héros
const BOUGE := 0.4        # m en une seconde au moins, sinon il bute
const TOMBE := 5.5        # m : plus bas, il est tombé du mur
## Le chemin, à 0,3 m de l'axe des murs vers la cour : les créneaux sont au dehors.
const BORD := 0.3
const AXES := {"ouest": 60.0, "est": 120.0, "nord": -30.0, "sud": 30.0}
const DEPART := Vector3(60.3, 6.25, 16.0)  # le rempart ouest, là où on butait (bouton « Rempart ouest »)
## Chaque tour, porte ou angle qui coupait le chemin : on le traverse à pied, dans les deux sens.
const MORCEAUX := {
	"la tour du rempart ouest": [Vector2(60.3, 17.0), Vector2(60.3, 3.0)],
	"la grande porte": [Vector2(60.3, -3.0), Vector2(60.3, -17.0)],
	"l'angle nord-ouest": [Vector2(60.3, -23.0), Vector2(60.3, -29.7), Vector2(67.0, -29.7)],
	"la tour du mur nord, à l'ouest": [Vector2(73.0, -29.7), Vector2(87.0, -29.7)],
	"la tour du mur nord, à l'est": [Vector2(93.0, -29.7), Vector2(107.0, -29.7)],
	"l'angle nord-est": [Vector2(113.0, -29.7), Vector2(119.7, -29.7), Vector2(119.7, -23.0)],
	"la tour du mur est, au nord": [Vector2(119.7, -17.0), Vector2(119.7, -3.0)],
	"la tour du mur est, au sud": [Vector2(119.7, 3.0), Vector2(119.7, 17.0)],
	"l'angle sud-est": [Vector2(119.7, 23.0), Vector2(119.7, 29.7), Vector2(113.0, 29.7)],
	"la tour du mur sud, à l'est": [Vector2(107.0, 29.7), Vector2(93.0, 29.7)],
	"la tour du mur sud, à l'ouest": [Vector2(87.0, 29.7), Vector2(73.0, 29.7)],
	"l'angle sud-ouest": [Vector2(67.0, 29.7), Vector2(60.3, 29.7), Vector2(60.3, 23.0)],
}
## Le tour entier, en plus des morceaux.
const TOUR_ENTIER := true

var _nb := 0
var _echecs := 0
var _heros: CharacterBody3D
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"] and i > 10:
			break
	for i in 10:
		await physics_frame


func _lancer() -> void:
	print("=== Remparts : le tour du château par le haut ===")
	await _ouvrir("essai")
	_heros = current_scene.get_node("Player")
	_heros.set_physics_process(false)  # c'est le test qui le fait marcher
	root.get_node("Joueur").personnage.invulnerable = true
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[remparts]"):
			_journal.append(ligne))
	await _tester_le_bouton()
	for nom: String in MORCEAUX:
		for sens: int in [1, -1]:
			var bouts: Array = MORCEAUX[nom].duplicate()
			if sens < 0:
				bouts.reverse()
			var points: Array[Vector3] = []
			for k in bouts.size() - 1:
				points.append_array(_trace(bouts[k], bouts[k + 1]))
			var arrets := await _marcher(points)
			_verifier(arrets.is_empty(), "%s, de %s à %s : passé à pied %s" % [nom, bouts[0], bouts[-1], arrets])
	var porte := _grande_porte()
	_verifier(porte != null, "la grande porte est là")
	for ouverte: bool in [true, false]:
		if porte != null and porte.ouverte != ouverte:
			porte.basculer()
			for i in 90:
				await physics_frame
		for sens: int in [1, -1]:
			_poser(Vector3(80.0, 0.5, 0.0))  # dans la cour : le tour d'avant ne compte plus
			for i in 20:
				await physics_frame
			_journal.clear()
			var points := _tour(sens)
			var debut := Time.get_ticks_msec()
			var arrets := await _marcher(points)
			var duree := (Time.get_ticks_msec() - debut) / 1000.0
			var texte := "porte %s, %s : le tour entier en %.0f s, %d arrêt(s) %s" % [
				"ouverte" if ouverte else "fermée", "sens des aiguilles d'une montre" if sens > 0 else "sens inverse", duree, arrets.size(), arrets]
			if TOUR_ENTIER:
				_verifier(arrets.is_empty(), texte)
				var complet := _journal.filter(func(l: String) -> bool: return l.contains("tour complet du château sans redescendre"))
				_verifier(complet.size() == 1, "au journal : %s" % [complet])
			else:
				print("  relevé, %s" % texte)
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# Le bouton « Rempart ouest » du panneau F1 : il pose le héros sur le chemin de ronde, et le dit.
func _tester_le_bouton() -> void:
	var bouton := current_scene.find_child("Lieu_rempart_ouest", true, false) as Button
	_verifier(bouton != null, "le panneau F1 a son bouton « Rempart ouest »")
	if bouton == null:
		return
	_heros.global_position = Vector3(80, 0.5, 0)
	bouton.pressed.emit()
	for i in 5:
		await physics_frame
	_verifier(_heros.global_position.distance_to(DEPART) < 0.3 and _journal.any(func(l: String) -> bool: return l.contains("bouton « Rempart ouest » cliqué")),
		"il pose le héros sur le rempart ouest, et le journal le dit")


func _grande_porte() -> Node:
	var cassable := get_first_node_in_group("chateau_cassable")
	return null if cassable == null else cassable.portes.get("GrandePorte")


# Le tour, point par point (1 m), depuis le départ. sens 1 : vers le nord d'abord.
func _tour(sens: int) -> Array[Vector3]:
	var o: float = AXES["ouest"] + BORD
	var e: float = AXES["est"] - BORD
	var n: float = AXES["nord"] + BORD
	var s: float = AXES["sud"] - BORD
	var coins: Array[Vector2] = [Vector2(DEPART.x, DEPART.z), Vector2(o, n), Vector2(e, n), Vector2(e, s), Vector2(o, s), Vector2(DEPART.x, DEPART.z)]
	if sens < 0:
		coins.reverse()
	# 3 m de plus que le tour : le journal le compte à 360°, pas avant.
	coins.append(coins[-1] + (coins[-1] - coins[-2]).normalized() * 3.0)
	var points: Array[Vector3] = []
	for i in coins.size() - 1:
		points.append_array(_trace(coins[i], coins[i + 1]))
	return points


func _trace(de: Vector2, vers: Vector2) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var n := maxi(1, ceili(de.distance_to(vers)))
	for i in n + 1:
		var p := de.lerp(vers, float(i) / n)
		points.append(Vector3(p.x, DEPART.y, p.y))
	return points


# Il suit les points. Rend la liste des arrêts : « bute contre X en (…) » ou « tombe en (…) ».
func _marcher(points: Array[Vector3]) -> Array[String]:
	var arrets: Array[String] = []
	_poser(points[0])
	var i := 1
	var trace: Array[Vector3] = []
	var images := 0
	while i < points.size() and images < 60 * 600:
		await physics_frame
		images += 1
		var ici := _heros.global_position
		var reste := Vector2(points[i].x - ici.x, points[i].z - ici.z)
		if reste.length() < 0.35:
			i += 1
			continue
		var pas := reste.normalized() * VITESSE
		var vy := 0.0 if _heros.is_on_floor() else _heros.velocity.y - 20.0 / 60.0
		_heros.velocity = Vector3(pas.x, vy, pas.y)
		_heros.move_and_slide()
		trace.append(_heros.global_position)
		if trace.size() > 60:
			trace.pop_front()
		var probleme := ""
		if _heros.global_position.y < TOMBE:
			probleme = "tombe en %s (vers %s)" % [_heros.global_position.snappedf(0.1), points[i].snappedf(0.1)]
		elif trace.size() == 60 and trace[0].distance_to(trace[-1]) < BOUGE:
			probleme = "bute contre %s en %s (vers %s)" % [_contre(), _heros.global_position.snappedf(0.1), points[i].snappedf(0.1)]
		if probleme != "":
			arrets.append(probleme)
			print("  " + probleme)
			trace.clear()
			i = _plus_loin(points, i)
			if i < points.size():
				_poser(points[i])
	return arrets


func _poser(ou: Vector3) -> void:
	_heros.global_position = ou
	_heros.velocity = Vector3.ZERO


func _contre() -> String:
	var noms: Array[String] = []
	for k in _heros.get_slide_collision_count():
		var choc := _heros.get_slide_collision(k)
		var corps := choc.get_collider() as Node
		if corps == null:
			continue
		var forme := ""
		if corps is CollisionObject3D:
			var proprio: Object = corps.shape_owner_get_owner(corps.shape_find_owner(choc.get_collider_shape_index()))
			forme = "/" + String(proprio.name) if proprio is Node else ""
		var nom := String(corps.get_parent().name) + "/" + String(corps.name) + forme
		if not nom in noms:
			noms.append(nom)
	return ", ".join(noms) if not noms.is_empty() else "rien"


# Le premier point, au moins 3 m plus loin, où le héros tient debout sur le mur.
func _plus_loin(points: Array[Vector3], i: int) -> int:
	var j := i + 3
	while j < points.size():
		if _libre(points[j]):
			return j
		j += 1
	return j


func _libre(ou: Vector3) -> bool:
	var capsule := PhysicsShapeQueryParameters3D.new()
	capsule.shape = CapsuleShape3D.new()
	capsule.shape.radius = 0.35
	capsule.shape.height = 1.7
	capsule.transform.origin = ou + Vector3.UP * 0.9
	capsule.collision_mask = Calques.DECOR
	capsule.exclude = [_heros.get_rid()]
	var espace := (current_scene as Node3D).get_world_3d().direct_space_state
	if not espace.intersect_shape(capsule, 1).is_empty():
		return false
	var sol := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 0.5, ou + Vector3.DOWN * 0.5, Calques.DECOR, [_heros.get_rid()])
	return not espace.intersect_ray(sol).is_empty()
