extends RefCounted
## Le pilote du lanceur groupé (voir lanceur.gd). Il survit aux tests : chacun prend à son tour la place du script
## de l'arbre (set_script), puis tout est remis comme au démarrage de Godot avant le suivant :
## arbre de scène vidé, liaisons des tests défaites, singletons (autoloads) refaits de zéro, réglages du projet,
## du moteur, de l'arbre et de la fenêtre remis, variables « static » remises, user:// vidé, aléatoire retiré.
## Marques écrites sur la sortie, lues par grouper.py :
##   @@GROUPE DEBUT <chemin>      @@GROUPE FIN <chemin> <code>      @@GROUPE PRET
##   @@GROUPE NOTE <texte>        @@GROUPE TOUT FINI

signal test_fini

const MARQUE := "@@GROUPE"
const BASE := "res://outils/tests_groupes/arbre.gd"
const MOTEUR := ["time_scale", "physics_ticks_per_second", "max_physics_steps_per_frame", "max_fps",
	"physics_jitter_fix", "print_error_messages", "print_to_stdout"]
const ARBRE := ["paused", "auto_accept_quit", "quit_on_go_back", "debug_collisions_hint", "debug_paths_hint",
	"debug_navigation_hint", "physics_interpolation", "multiplayer_poll"]
const RACINE := ["size", "content_scale_size", "content_scale_mode", "content_scale_aspect", "content_scale_factor",
	"content_scale_stretch", "disable_3d", "msaa_2d", "msaa_3d", "screen_space_aa", "use_taa", "use_debanding",
	"use_occlusion_culling", "scaling_3d_mode", "scaling_3d_scale", "mesh_lod_threshold", "debug_draw",
	"audio_listener_enable_2d", "audio_listener_enable_3d", "gui_disable_input", "gui_embed_subwindows",
	"positional_shadow_atlas_size", "canvas_item_default_texture_filter", "canvas_item_default_texture_repeat",
	"physics_object_picking", "snap_2d_transforms_to_pixel", "snap_2d_vertices_to_pixel", "transparent_bg",
	"own_world_3d", "world_2d", "world_3d", "canvas_transform", "global_canvas_transform"]
const NOEUD := ["process_mode", "process_priority", "process_physics_priority", "process_thread_group"]

var arbre: SceneTree
var tests := PackedStringArray()
var _compiles := {}   # chemin -> GDScript, ou le code d'erreur de sa compilation
var _fini := false
var _code := 0
var _reglages := {}
var _moteur := {}
var _arbre := {}
var _racine := {}
var _autoloads: Array[Dictionary] = []
var _statiques := PackedStringArray()
var _liaisons_arbre: Array = []
var _liaisons_racine: Array = []
var _meta_moteur: Array = []
var _singletons := PackedStringArray()
var _moniteurs: Array = []
var _bus: Array = []
var _langue := ""
var _souris := Input.MOUSE_MODE_VISIBLE
var _faible := false


func _init(a: SceneTree) -> void:
	arbre = a


# ---------- au départ : ce qu'il faudra remettre ----------
func _photographier() -> void:
	for p: Dictionary in ProjectSettings.get_property_list():
		if ProjectSettings.has_setting(p.name):
			_reglages[p.name] = _copie(ProjectSettings.get_setting(p.name))
	for n: String in MOTEUR:
		_moteur[n] = Engine.get(n)
	for n: String in ARBRE:
		if n in arbre:
			_arbre[n] = arbre.get(n)
	for n: String in RACINE:
		if n in arbre.root:
			_racine[n] = arbre.root.get(n)
	for p: Dictionary in ProjectSettings.get_property_list():
		if p.name.begins_with("autoload/"):
			var nom: String = p.name.trim_prefix("autoload/")
			var noeud := arbre.root.get_node_or_null(NodePath(nom))
			if noeud == null:
				continue
			var proprietes := {}
			for n: String in NOEUD:
				proprietes[n] = noeud.get(n)
			_autoloads.append({"nom": nom, "noeud": noeud, "script": noeud.get_script(), "proprietes": proprietes,
				"rang": noeud.get_index()})
	_autoloads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rang < b.rang)
	_liaisons_arbre = _liaisons(arbre)
	_liaisons_racine = _liaisons(arbre.root)
	_meta_moteur = Engine.get_meta_list()
	_singletons = Engine.get_singleton_list()
	_moniteurs = Performance.get_custom_monitor_names()
	for i in AudioServer.bus_count:
		_bus.append([AudioServer.get_bus_name(i), AudioServer.get_bus_volume_db(i), AudioServer.is_bus_mute(i),
			AudioServer.is_bus_solo(i), AudioServer.is_bus_bypassing_effects(i)])
	_langue = TranslationServer.get_locale()
	_souris = Input.mouse_mode
	_faible = OS.low_processor_usage_mode
	_chercher_statiques("res://")


func _pareil(a: Variant, b: Variant) -> bool:
	return typeof(a) == typeof(b) and a == b


func _copie(v: Variant) -> Variant:
	return v.duplicate(true) if v is Array or v is Dictionary else v


func _chercher_statiques(dossier: String) -> void:
	for d in DirAccess.get_directories_at(dossier):
		if not d.begins_with(".") and dossier.path_join(d) != "res://outils/tests_groupes":
			_chercher_statiques(dossier.path_join(d))
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(".gd") and not f.begins_with("test_"):
			var chemin := dossier.path_join(f)
			if FileAccess.get_file_as_string(chemin).contains("static var"):
				_statiques.append(chemin)


## Toutes les liaisons qui touchent un objet : [signal, callable], dans les deux sens.
func _liaisons(o: Object) -> Array:
	var l := []
	for c: Dictionary in o.get_incoming_connections():
		l.append([c.signal, c.callable])
	for s: Dictionary in o.get_signal_list():
		for c: Dictionary in o.get_signal_connection_list(s.name):
			l.append([c.signal, c.callable])
	return l


func _defaire(l: Array, garder: Array) -> void:
	for x: Array in l:
		var s: Signal = x[0]
		var c: Callable = x[1]
		if garder.has(x) or s.get_object() == null:
			continue
		var cible := c.get_object()
		if cible == self or (cible != null and cible.get_class() == "GDScriptFunctionState"):
			continue
		if s.is_connected(c):
			s.disconnect(c)


# ---------- la suite des tests ----------
## Appelé depuis _init du lanceur, avant les singletons : les mêmes conditions que Godot seul.
func compiler(liste: PackedStringArray) -> void:
	tests = liste
	for chemin in tests:
		var script := GDScript.new()
		script.source_code = _transformer(FileAccess.get_file_as_string(chemin))
		script.take_over_path(chemin)
		var e := script.reload()
		_compiles[chemin] = script if e == OK else e


func demarrer() -> void:
	_photographier()
	print("%s NOTE %d réglages, %d singletons, %d scripts à variables static suivis" % [MARQUE, _reglages.size(), _autoloads.size(), _statiques.size()])
	var premier := true
	for chemin in tests:
		if not premier:
			await _remettre()
		premier = false
		await _jouer(chemin)
	print("%s TOUT FINI" % MARQUE)
	arbre.set_script(null)   # le dernier test n'a pas d'image de plus ni de second _finalize
	arbre.quit(0)


func quitter(code: int) -> void:
	_code = code
	if _fini:
		return
	_fini = true
	_signaler.call_deferred()


func _signaler() -> void:
	test_fini.emit()


func _transformer(source: String) -> String:
	var r := RegEx.create_from_string("(?m)^extends\\s+SceneTree\\b")
	source = r.sub(source, "extends \"%s\"" % BASE, false)
	return RegEx.create_from_string("(?<![\\w.\"'])(self\\.)?quit\\b(?=\\s*[(.])").sub(source, "_quitter_groupe", true)


func _jouer(chemin: String) -> void:
	print("%s DEBUT %s" % [MARQUE, chemin])
	_fini = false
	_code = 0
	if not (_compiles.get(chemin) is GDScript):
		print("%s FIN %s 70 (compilation : erreur %s)" % [MARQUE, chemin, _compiles.get(chemin)])
		return
	var script: GDScript = _compiles[chemin]
	_compiles.erase(chemin)
	arbre.set_script(script)
	if arbre.get_script() != script:
		print("%s FIN %s 71 (le script n'a pas pu être posé sur l'arbre)" % [MARQUE, chemin])
		return
	if not _fini and arbre.has_method("_initialize"):
		arbre.call("_initialize")
	if not _fini:
		await test_fini
	if arbre.has_method("_finalize"):
		arbre.call("_finalize")
	print("%s FIN %s %d" % [MARQUE, chemin, _code])


# ---------- le retour à zéro ----------
func _remettre() -> void:
	for t in arbre.get_processed_tweens():
		t.kill()
	arbre.set_script(null)
	# l'arbre vidé, sauf les singletons
	var gardes := _autoloads.map(func(a: Dictionary) -> Node: return a.noeud)
	for n in arbre.root.get_children():
		if not gardes.has(n):
			arbre.root.remove_child(n)
			n.queue_free()
	arbre.current_scene = null
	await arbre.process_frame
	await arbre.process_frame
	_defaire(_liaisons(arbre), _liaisons_arbre)
	_defaire(_liaisons(arbre.root), _liaisons_racine)
	# user:// neuf
	_vider(OS.get_user_data_dir(), false)
	# réglages
	for n: String in _reglages:
		if not _pareil(ProjectSettings.get_setting(n), _reglages[n]):
			ProjectSettings.set_setting(n, _copie(_reglages[n]))
	for p: Dictionary in ProjectSettings.get_property_list():
		if ProjectSettings.has_setting(p.name) and not _reglages.has(p.name):
			ProjectSettings.set_setting(p.name, null)
	for n: String in _moteur:
		Engine.set(n, _moteur[n])
	for n: String in _arbre:
		arbre.set(n, _arbre[n])
	for n: String in _racine:
		arbre.root.set(n, _racine[n])
	for m in Engine.get_meta_list():
		if not _meta_moteur.has(m):
			Engine.remove_meta(m)
	for s in Engine.get_singleton_list():
		if not _singletons.has(s):
			Engine.unregister_singleton(s)
	for m in Performance.get_custom_monitor_names():
		if not _moniteurs.has(m):
			Performance.remove_custom_monitor(m)
	_remettre_bus()
	TranslationServer.set_locale(_langue)
	InputMap.load_from_project_settings()
	for a in InputMap.get_actions():
		Input.action_release(a)
	Input.mouse_mode = _souris
	OS.low_processor_usage_mode = _faible
	# singletons refaits comme au démarrage : retirés, script remis à neuf, rajoutés dans l'ordre (leur _ready repasse)
	for i in range(_autoloads.size() - 1, -1, -1):
		var noeud: Node = _autoloads[i].noeud
		for g in noeud.get_groups():
			if not String(g).begins_with("_"):
				noeud.remove_from_group(g)
		arbre.root.remove_child(noeud)
	for a: Dictionary in _autoloads:
		var noeud: Node = a.noeud
		var tout := _liaisons(noeud)
		_defaire(tout, [])
		for enfant in noeud.get_children(true):
			noeud.remove_child(enfant)
			enfant.free()
		noeud.set_script(null)
	_statiques_a_zero()
	for a: Dictionary in _autoloads:
		var noeud: Node = a.noeud
		for m in noeud.get_meta_list():
			noeud.remove_meta(m)
		for n: String in a.proprietes:
			noeud.set(n, a.proprietes[n])
		noeud.set_script(a.script)
		noeud.request_ready()
		arbre.root.add_child(noeud)
		arbre.root.move_child(noeud, mini(a.rang, arbre.root.get_child_count() - 1))
	randomize()
	await arbre.process_frame
	# les singletons refaits ont refait leurs liaisons : c'est le nouvel état de départ
	_liaisons_arbre = _liaisons(arbre)
	_liaisons_racine = _liaisons(arbre.root)
	print("%s PRET" % MARQUE)


func _statiques_a_zero() -> void:
	var reste := []
	for p in _statiques:
		if ResourceLoader.has_cached(p):
			reste.append(p)
	for tour in 3:
		var encore := []
		for p: String in reste:
			var s: GDScript = load(p)
			if s.reload(false) != OK:
				encore.append(p)
		reste = encore
		if reste.is_empty():
			return
	print("%s NOTE variables static non remises (des objets de ces scripts vivent encore) : %s" % [MARQUE, ", ".join(PackedStringArray(reste))])


func _remettre_bus() -> void:
	var pareil := AudioServer.bus_count == _bus.size()
	for i in mini(AudioServer.bus_count, _bus.size()):
		pareil = pareil and AudioServer.get_bus_name(i) == _bus[i][0]
	if not pareil:
		var disposition: String = ProjectSettings.get_setting("audio/buses/default_bus_layout", "")
		if disposition != "" and ResourceLoader.exists(disposition):
			AudioServer.set_bus_layout(load(disposition))
		else:
			while AudioServer.bus_count > 1:
				AudioServer.remove_bus(AudioServer.bus_count - 1)
	for i in mini(AudioServer.bus_count, _bus.size()):
		AudioServer.set_bus_volume_db(i, _bus[i][1])
		AudioServer.set_bus_mute(i, _bus[i][2])
		AudioServer.set_bus_solo(i, _bus[i][3])
		AudioServer.set_bus_bypass_effects(i, _bus[i][4])


func _vider(dossier: String, lui_aussi: bool) -> void:
	for d in DirAccess.get_directories_at(dossier):
		_vider(dossier.path_join(d), true)
	for f in DirAccess.get_files_at(dossier):
		DirAccess.remove_absolute(dossier.path_join(f))
	if lui_aussi:
		DirAccess.remove_absolute(dossier)
