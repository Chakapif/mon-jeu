extends SceneTree
## Sonde du lanceur groupé : ce que Godot permet (changer le script de l'arbre, recharger un script, les liaisons).
##   godot --headless --path . --script res://outils/tests_groupes/sonde.gd


class Garde:
	extends RefCounted
	var arbre: SceneTree
	func _init(a: SceneTree) -> void:
		arbre = a

	func liaisons(o: Object, nom: String) -> void:
		for c: Dictionary in o.get_incoming_connections():
			var cb: Callable = c.callable
			print("  entrante %s <- %s.%s : %s custom=%s standard=%s valide=%s cible=%s" % [nom, c.signal.get_object(), c.signal.get_name(), cb.get_method(), cb.is_custom(), cb.is_standard(), cb.is_valid(), cb.get_object()])
		for s: Dictionary in o.get_signal_list():
			for c: Dictionary in o.get_signal_connection_list(s.name):
				var cb: Callable = c.callable
				print("  sortante %s.%s -> %s : custom=%s standard=%s valide=%s cible=%s" % [nom, s.name, cb.get_method(), cb.is_custom(), cb.is_standard(), cb.is_valid(), cb.get_object()])

	func suite() -> void:
		print("version ", Engine.get_version_info().string, " Logger=", ClassDB.class_exists("Logger"))
		print("user:// ", OS.get_user_data_dir())
		for n in arbre.root.get_children():
			print("racine : ", n.name, " ", n.get_class(), " script=", n.get_script().resource_path if n.get_script() else "")
		liaisons(arbre, "arbre")
		liaisons(arbre.root, "racine")
		for n in arbre.root.get_children():
			liaisons(n, n.name)
		# un script neuf sur l'arbre lui-même
		var s := GDScript.new()
		s.source_code = "extends SceneTree\nvar x := 3\nfunc _init() -> void:\n\tprint('nouveau _init, root=', root.name)\nfunc _process(_d: float) -> bool:\n\tEngine.get_meta('sonde_images').append(1)\n\treturn false\n"
		s.take_over_path("res://outils/tests_groupes/sonde_x.gd")
		print("reload ", s.reload())
		Engine.set_meta("sonde_images", [])
		arbre.set_script(s)
		print("script de l'arbre ", arbre.get_script(), " x=", arbre.get("x"))
		for i in 5:
			await arbre.process_frame
		print("_process vu ", Engine.get_meta("sonde_images").size(), " fois sur 5 images")
		arbre.set_script(null)
		# variable static : remise par reload ?
		var t := GDScript.new()
		t.source_code = "extends RefCounted\nstatic var v := 1\n"
		t.take_over_path("res://outils/tests_groupes/sonde_y.gd")
		t.reload()
		t.set("v", 7)
		print("static avant ", t.get("v"), " reload=", t.reload(false), " après ", t.get("v"))
		var o: RefCounted = t.new()
		print("reload avec instance ", t.reload(false), " ", t.get("v"), " keep ", t.reload(true))
		o = null
		print("fin sonde")
		arbre.quit(0)


func _initialize() -> void:
	var g := Garde.new(self)
	Engine.set_meta("sonde", g)
	g.suite.call_deferred()
