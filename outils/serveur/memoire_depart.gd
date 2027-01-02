extends SceneTree
## La mémoire au départ de la carte d'essai, héros immobile, sans rendu : un relevé toutes les 15 s pendant 5 min.
##   godot --headless --path . --script res://outils/serveur/memoire_depart.gd
## Chaque relevé : mémoire du processus (VmRSS), mémoire de Godot, objets, nœuds, ressources, nœuds orphelins.
## À la fin : ce qui a grandi entre le premier relevé et le dernier (nœuds par classe, et par parent).

const CARTE := "res://scenes/essai.tscn"
const PAS_S := 15.0
const DUREE_S := 300.0

var _avant := {}
var _parents_avant := {}


func _initialize() -> void:
	_lancer.call_deferred()


func _rss_mo() -> float:
	for l in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if l.begins_with("VmRSS:"):
			return float(l.split(":")[1].strip_edges().split(" ")[0]) / 1024.0
	return -1.0


func _releve(t: float) -> String:
	return "MÉMOIRE %5.0f s : processus %6.0f Mo, Godot %6.0f Mo, objets %7d, nœuds %6d, ressources %6d, orphelins %5d" % [t, _rss_mo(),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.OBJECT_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)]


func _compter() -> Array:
	var classes := {}
	var parents := {}
	for n: Node in root.find_children("*", "", true, false):
		var c := n.get_class() if n.get_script() == null else str(n.get_script().resource_path.get_file())
		classes[c] = classes.get(c, 0) + 1
		var p := str(n.get_parent().get_path()) if n.get_parent() != null else ""
		parents[p] = parents.get(p, 0) + 1
	return [classes, parents]


func _lancer() -> void:
	Engine.max_fps = 60
	Catalogue.choisir_reglages("essai")
	print(_releve(0.0))
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	for i in 120:
		await process_frame
	var heros := get_first_node_in_group("joueur") as Node3D
	print("MÉMOIRE carte ouverte, héros en %s" % (heros.global_position.snappedf(0.1) if heros else "?"))
	var t0 := Time.get_ticks_msec() / 1000.0
	var premier := _releve(0.0)
	print(premier)
	var c := _compter()
	_avant = c[0]
	_parents_avant = c[1]
	var debut := [_rss_mo(), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	var t := 0.0
	while t < DUREE_S:
		await create_timer(PAS_S, true, false, true).timeout
		t = Time.get_ticks_msec() / 1000.0 - t0
		print(_releve(t))
	var fin := [_rss_mo(), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]
	c = _compter()
	var plus: Array = []
	for k in c[0]:
		var d: int = c[0][k] - _avant.get(k, 0)
		if d != 0:
			plus.append([d, "classe " + k])
	for k in c[1]:
		var d: int = c[1][k] - _parents_avant.get(k, 0)
		if d != 0:
			plus.append([d, "sous " + k])
	plus.sort_custom(func(a: Array, b: Array) -> bool: return absi(a[0]) > absi(b[0]))
	for x in plus.slice(0, 15):
		print("MÉMOIRE a changé : %+d %s" % x)
	var monte: bool = fin[0] - debut[0] > 0.05 * debut[0] or fin[2] - debut[2] > 50
	print("MÉMOIRE : départ %.0f Mo, après 5 min %.0f Mo (objets %d → %d, nœuds %d → %d) : %s" % [debut[0], fin[0], debut[1], fin[1],
		debut[2], fin[2], "MONTE" if monte else "stable"])
	quit(0)
