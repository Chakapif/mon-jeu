extends SceneTree
## =============================================================================
## test_boss_final_arches.gd — Les arches des esprits, éteintes puis allumées
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_final_arches.gd
## Des arches seules, sans carte ni combat. Sans écran, on ne juge pas l'image.

const Arche := preload("res://scripts/boss_final/decor/arche.gd")
const TRIANGLES_DE_LOIN := 6000


# Un héros vivant, sans la carte : passage.gd ne laisse pas passer un mort.
class FauxCombat extends Node:
	func est_vivant() -> bool:
		return true


var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	for element: String in ReglagesBossFinal.ELEMENTS:
		await _tester(element)
	await _tester_le_passage()
	await _tester_les_piles()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester(element: String) -> void:
	print("\n=== %s ===" % element)
	var arche := _dresser(element)
	var portail: Node3D = arche._portail
	_verifier(arche.is_visible_in_tree() and portail.is_visible_in_tree(), "là dès le début")
	_verifier(not arche.ouvert and _eteinte(portail), "éteinte : ni lumière, ni nappe, ni lueur, gravures froides")
	_verifier(portail._pierre.get_shader_parameter("signe") >= 0.0 and portail._depot != null, "son signe et ce que l'esprit y a laissé")
	var de_loin := 0
	for maille: MeshInstance3D in portail._corps.find_children("*", "MeshInstance3D", true, false):
		if maille.is_visible_in_tree() and maille.visibility_range_end == 0.0 and maille.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			de_loin += maille.mesh.get_faces().size() / 3
	_verifier(de_loin > 500 and de_loin < TRIANGLES_DE_LOIN, "de loin, elle est légère : %d triangles" % de_loin)
	var debut := Time.get_ticks_msec()
	arche.ouvrir()
	var vu := []             # où en étaient les gravures quand la nappe s'est montrée
	while not arche.ouvert and Time.get_ticks_msec() - debut < 6000:
		await process_frame
		if vu.is_empty() and portail._voiles[0].visible:
			vu.append(portail._pierre.get_shader_parameter("allumage"))
			_verifier(not arche.ouvert, "on n'entre pas avant la fin")
	_verifier(arche.ouvert, "elle s'allume")
	_verifier(not vu.is_empty() and vu[0] >= 0.99, "les gravures d'abord, le lieu ensuite")
	_verifier(portail._lumiere.visible and portail._nappe.get_shader_parameter("ouverture") == 1.0
		and portail._pierre.get_shader_parameter("eveil") == 1.0, "lumière, lieu et gravures")
	arche.fermer()
	_verifier(not arche.ouvert, "fermée, on n'y entre plus")
	await _attendre_que(func() -> bool: return portail._avance == 0.0)
	await process_frame
	_verifier(arche.is_visible_in_tree() and _eteinte(portail), "elle s'éteint et reste debout")
	arche.queue_free()
	await process_frame


func _tester_le_passage() -> void:
	print("\n=== La traverser ===")
	var arche := _dresser("air")
	var heros := Node3D.new()
	heros.add_to_group("joueur")
	var combat := FauxCombat.new()
	combat.name = "CombatJoueur"
	heros.add_child(combat)
	root.add_child(heros)
	var passes := [0]
	arche.traverse.connect(func(_joueur: Node3D) -> void: passes[0] += 1)
	for i in 5:
		await physics_frame
	_verifier(passes[0] == 0, "éteinte, elle ne mène nulle part")
	arche.ouvrir()
	arche.ouvrir()
	await _attendre_que(func() -> bool: return arche.ouvert)
	_verifier(arche.ouvert, "appelée deux fois, elle s'allume quand même")
	arche.fermer()
	arche.ouvrir()
	await _attendre_que(func() -> bool: return arche.ouvert)
	_verifier(arche.ouvert, "rallumée pendant qu'elle s'éteint, elle s'allume")
	await physics_frame
	await physics_frame
	_verifier(passes[0] > 0, "allumée, on la traverse")
	arche.queue_free()
	heros.queue_free()
	await process_frame


func _tester_les_piles() -> void:
	print("\n=== Ses pierres ===")
	var arche := _dresser("feu")
	_verifier(arche.find_children("*", "CollisionShape3D", true, false).is_empty(), "sans collision, comme les portails")
	arche.queue_free()
	arche = Arche.new()
	arche.lieu = "feu"
	arche.solide = true
	root.add_child(arche)
	var libre := INF
	for forme: CollisionShape3D in arche.find_children("*", "CollisionShape3D", true, false):
		libre = minf(libre, absf(forme.position.x) - forme.shape.size.x / 2.0)
	_verifier(libre > 1.7 and libre < 1.9, "« solide » : deux piles, et %.1f m libres au milieu" % (libre * 2.0))
	arche.queue_free()
	await process_frame


func _dresser(element: String) -> Arche:
	var arche := Arche.new()
	arche.lieu = element
	root.add_child(arche)
	return arche


func _eteinte(portail: Node3D) -> bool:
	return not portail._lumiere.visible and not portail._voiles[0].visible and not portail._voiles[1].visible \
		and portail._pierre.get_shader_parameter("eveil") == 0.0


# Au plus 6 secondes.
func _attendre_que(vrai: Callable) -> void:
	var debut := Time.get_ticks_msec()
	while not vrai.call() and Time.get_ticks_msec() - debut < 6000:
		await process_frame
