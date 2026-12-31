extends SceneTree
## =============================================================================
## test_un_titre_a_la_fois.gd — Au début de l'histoire, jamais deux titres l'un sur l'autre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_un_titre_a_la_fois.gd
## La carte d'essai, un héros neuf, l'histoire allumée. Pendant les premières secondes,
## à chaque image : deux textes à l'écran (un Label visible, pas transparent) dont les
## cadres se croisent, c'est un échec, avec leurs noms, leurs textes et l'heure.

const DUREE_S := 45.0  # après l'ouverture de la carte
const TAILLE_TITRE := 18  # un titre ; l'autre texte peut être plus petit
const TAILLE_MIN := 10
const OPAQUE := 0.15

var _echecs := 0
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Un titre à la fois, au début de l'histoire ===")
	root.size = Vector2i(1280, 720)
	Catalogue.choisir_reglages("essai")
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		if t.contains("titre") or t.contains("[histoire]"):
			_notes.append("%.1f s %s" % [Time.get_ticks_msec() / 1000.0, t]))
	root.get_node("Joueur").reinitialiser()
	change_scene_to_file("res://scenes/essai.tscn")
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	var debut := Time.get_ticks_msec()
	var vus := {}  # paire -> première fois
	var images := 0
	var photo := false
	while (Time.get_ticks_msec() - debut) / 1000.0 < DUREE_S:
		await process_frame
		images += 1
		if current_scene == null:
			continue
		var textes := _textes_visibles()
		if not photo and textes.any(func(t: Label) -> bool: return t.text.begins_with("Quête 1")):
			photo = true
			print("Au premier titre, les textes à l'écran :")
			for t in textes:
				print("  %s « %s » %s, taille %d" % [_nom(t), t.text.left(60), t.get_global_rect(), t.get_theme_font_size("font_size")])
		for i in textes.size():
			for j in range(i + 1, textes.size()):
				var a: Label = textes[i]
				var b: Label = textes[j]
				if maxi(a.get_theme_font_size("font_size"), b.get_theme_font_size("font_size")) < TAILLE_TITRE \
						or not a.get_global_rect().intersects(b.get_global_rect()):
					continue
				var cle := "%s / %s" % [_nom(a), _nom(b)]
				if not vus.has(cle):
					vus[cle] = "à %.1f s : « %s » sur « %s »" % [(Time.get_ticks_msec() - debut) / 1000.0, a.text, b.text]
	print("%d images regardées" % images)
	for note in _notes:
		print("  ", note)
	_verifier(vus.is_empty(), "aucun texte n'en recouvre un autre%s" % ("" if vus.is_empty() else " : " + str(vus)))
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("  [OK] " if ok else "  [ECHEC] ", texte)
	if not ok:
		_echecs += 1


# Les Label assez grands, visibles et pas transparents, de tous les calques.
func _textes_visibles() -> Array[Label]:
	var trouves: Array[Label] = []
	for noeud: Node in root.find_children("*", "Label", true, false):
		var texte := noeud as Label
		if texte.text.strip_edges() == "" or not texte.is_visible_in_tree() or texte.get_viewport() != root:
			continue
		var taille := texte.get_theme_font_size("font_size")
		if taille < TAILLE_MIN or _opacite(texte) < OPAQUE or texte.get_global_rect().size.x < 1.0:
			continue
		trouves.append(texte)
	return trouves


func _opacite(texte: CanvasItem) -> float:
	var a := 1.0
	var noeud: Node = texte
	while noeud != null:
		if noeud is CanvasItem:
			a *= (noeud as CanvasItem).modulate.a
		elif noeud is CanvasLayer and not (noeud as CanvasLayer).visible:
			return 0.0
		noeud = noeud.get_parent()
	return a * texte.self_modulate.a


func _nom(texte: Node) -> String:
	return str(root.get_path_to(texte)).trim_prefix("root/")
