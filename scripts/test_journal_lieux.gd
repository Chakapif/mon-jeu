extends SceneTree
## =============================================================================
## test_journal_lieux.gd — Portails, passages et ciel laissent leur ligne au journal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_journal_lieux.gd

var _nb := 0
var _echecs := 0
var _lignes: PackedStringArray = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Journal : portails et ciel ===")
	root.get_node("Debug").ligne_notee.connect(func(texte: String) -> void: _lignes.append(texte))
	var monde := Node3D.new()  # l'éclair d'ouverture se pose sur son parent
	root.add_child(monde)
	for chemin in ["res://scripts/portail_foudre.gd", "res://scripts/boss_final/decor/portail_ancien.gd"]:
		var portail: Node3D = load(chemin).new()
		monde.add_child(portail)
		portail.global_position = Vector3(2.0, 0.0, 5.0)
		await process_frame
		var avant := _lignes.size()
		portail.ouvrir()
		_verifier(_cherche("[portail] s'ouvre : ", avant).contains("(2.0, 0.0, 5.0)"),
			"%s : il s'ouvre au journal, où : « %s »" % [chemin.get_file(), _cherche("[portail]", avant)])
		portail.fermer()
		_verifier(_cherche("[portail] se ferme : ", avant) != "", "%s : il se ferme au journal" % chemin.get_file())
		_verifier(_compte("[portail]", avant) == 2, "une ligne chacun, pas une par image")
		portail.free()
	var ciel: Node = load("res://scripts/ciel_sombre.gd").new()
	root.add_child(ciel)
	var avant := _lignes.size()
	ciel.assombrir(2.0)
	ciel.eclaircir(0.0)
	_verifier(_cherche("[ciel] il s'assombrit en 2.0 s", avant) != "" and _cherche("[ciel] il s'éclaircit", avant) != "",
		"le ciel qui s'assombrit puis s'éclaircit a ses deux lignes")
	ciel.free()
	monde.free()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _cherche(debut: String, depuis: int) -> String:
	for i in range(depuis, _lignes.size()):
		if _lignes[i].contains(debut):
			return _lignes[i]
	return ""


func _compte(debut: String, depuis: int) -> int:
	var n := 0
	for i in range(depuis, _lignes.size()):
		if _lignes[i].contains(debut):
			n += 1
	return n


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)
