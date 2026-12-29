extends SceneTree
## =============================================================================
## test_boss_final_portails.gd — Les portails du Néant : l'arche, le lieu, la fumée
## =============================================================================
##   godot --headless --path . -s res://scripts/test_boss_final_portails.gd
## Des portails seuls, sans carte ni combat. Sans écran, on ne juge pas l'image.

const Passage := preload("res://scripts/boss_final/ossature/passage.gd")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	await _tester_les_portails()
	await _tester_l_entree()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_les_portails() -> void:
	print("\n=== Un portail par esprit ===")
	var couleurs: Dictionary = ReglagesBossFinal.lire("ossature")["couleurs"]
	var vues := {}
	for element: String in ReglagesBossFinal.ELEMENTS:
		var passage := Passage.new()
		passage.couleur = Color(couleurs[element])
		passage.lieu = element
		root.add_child(passage)
		_verifier(not passage.visible, "%s : invisible tant qu'il n'est pas ouvert" % element)
		var quand := [0]
		passage._portail.ouvert.connect(func() -> void: quand[0] = Time.get_ticks_msec())
		passage.ouvrir()
		await _attendre_que(func() -> bool: return quand[0] > 0)
		var nappe: ShaderMaterial = passage._portail._nappe
		_verifier(quand[0] > 0 and is_equal_approx(nappe.get_shader_parameter("ouverture"), 1.0), "il s'ouvre en entier")
		_verifier(nappe.get_shader_parameter("teinte") == Color(couleurs[element]), "à la couleur de l'esprit")
		var vue: Texture2D = nappe.get_shader_parameter("vue")
		_verifier(vue != null and not vues.has(vue.resource_path), "on y voit son lieu, à lui seul")
		vues[vue.resource_path] = element
		_verifier((nappe.get_shader_parameter("eclairs") > 0.0) == (element == "foudre"), "des éclairs seulement chez la Foudre")
		passage.fermer()
		_verifier(not passage.visible, "il se referme")
		passage.queue_free()
	await process_frame


func _tester_l_entree() -> void:
	print("\n=== L'entrée, et ce qui n'a pas changé ===")
	var entree := Passage.new()
	entree.colonne = Vector2(500.0, 1.1)
	root.add_child(entree)
	entree.ouvrir()
	await _attendre_que(func() -> bool: return entree._portail._lumiere.light_energy > 2.0)
	_verifier(entree.get_node_or_null("Fumee") != null, "l'entrée a sa fumée")
	_verifier(entree._portail.sons_ouverture == ["portail_grave_ouverture"], "elle garde ses sons graves")
	_verifier(entree._portail._lumiere.visible, "ouverte, elle éclaire")
	entree.verrouille = true
	await _attendre_que(func() -> bool: return entree._portail._eveil <= Passage.Portail.ENDORMI)
	_verifier(not entree._portail._lumiere.visible and entree._portail._nappe.get_shader_parameter("eveil") < 0.2
		and entree._portail._pierre.get_shader_parameter("eveil") == 0.0, "verrouillée, elle s'éteint : lumière, passage et gravures")
	_verifier(entree.is_visible_in_tree() and entree.get_node("Fumee").is_visible_in_tree(), "mais on la trouve encore")
	entree.verrouille = false
	await _attendre_que(func() -> bool: return entree._portail._eveil == 1.0)
	_verifier(entree._portail._lumiere.visible and entree._portail._pierre.get_shader_parameter("eveil") == 1.0, "déverrouillée, elle se rallume")
	# L'ouverture dessinée est celle où l'on passe : 3,6 m sur 5.
	var trou: AABB = entree._portail._tendre_la_nappe().get_aabb()
	_verifier(absf(trou.size.x - entree.largeur) < 0.01 and absf(trou.size.y - entree.hauteur) < 0.01, "le passage fait toujours %.1f m sur %.1f" % [trou.size.x, trou.size.y])
	entree.queue_free()
	for autre: String in ["evenement_manche", "gardiens_iles"]:
		var portail: Script = (load("res://scripts/%s.gd" % autre) as Script).get_script_constant_map()["Portail"]
		_verifier(portail.resource_path == "res://scripts/portail_foudre.gd", "%s garde le portail de foudre" % autre)
	await process_frame


# Au plus 3 secondes.
func _attendre_que(vrai: Callable) -> void:
	for i in 180:
		if vrai.call():
			return
		await process_frame
