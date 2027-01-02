extends SceneTree
## =============================================================================
## test_un_titre_a_la_fois.gd — Au début de l'histoire, jamais deux titres l'un sur l'autre
## =============================================================================
##   godot --headless --path . -s res://scripts/test_un_titre_a_la_fois.gd
## La carte d'essai, un héros neuf, l'histoire allumée. Pendant les premières secondes de jeu,
## à chaque image : deux textes à l'écran (visibles, pas transparents), l'un au moins assez
## grand pour un titre, dont les lettres se recouvrent plus de RESTE_S, c'est un échec, avec
## leurs noms, leurs textes et l'heure. Un titre qui passe sur un texte en filant à sa place ne
## compte pas : il ne s'y écrit pas. Le même titre deux fois à l'écran en même temps non plus.
## Puis un objectif qui change pendant qu'on ramasse du butin et qu'on gagne un niveau : « Niveau 2 »
## se range dessous, et les lignes du butin sous lui. Avec un écran, « -- --image=vue.png » garde
## ce moment-là.

const DUREE_S := 30.0  # de jeu, après l'ouverture de la carte
const BUTIN_S := 24.0  # et à cette heure-là, du butin sous « Nouvel objectif »
const TAILLE_TITRE := 15  # le titre de la quête sous la minimap, ceux du milieu de l'écran
const TAILLE_MIN := 10
const OPAQUE := 0.15
const RESTE_S := 0.3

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
	var temps := 0.0
	var vus := {}  # paire -> ce qu'on a vu, la première fois qu'elle dure
	var depuis := {}  # paire -> secondes qu'elle dure déjà
	var images := 0
	var photo := false
	var butin := false
	var niveau := false
	var vue := false
	while temps < DUREE_S:
		await process_frame
		images += 1
		temps += root.get_process_delta_time()
		if current_scene == null:
			continue
		if not butin and temps >= BUTIN_S:
			butin = true
			var ecran: Node = root.find_children("EcranHistoire", "", true, false)[0]
			ecran._annoncer("Nouvel objectif", "Va voir.", 2.5, false)
			var ramasse: Node = current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool:
				return n.get_script() != null and n.get_script().resource_path.ends_with("/butin_joueur.gd"))[0]
			for i in 3:
				ramasse.message("+%d cuivre" % (25 + i), Color.GOLD)
			ramasse.message("Trouvé : Potion de vie (commun)", Color.WHITE)
			root.get_node("Joueur").personnage.gagner_niveaux(1)
			niveau = root.find_children("MessageNiveau", "Label", true, false)[0].is_visible_in_tree()
		if butin and not vue and temps >= BUTIN_S + 1.0:
			vue = true
			for argument in OS.get_cmdline_user_args():
				if argument.begins_with("--image="):
					root.get_texture().get_image().save_png(argument.trim_prefix("--image="))
		var textes := _textes_visibles()
		if not photo and textes.any(func(t: Label) -> bool: return t.text.begins_with("Quête 1")):
			photo = true
			print("Au premier titre, les textes à l'écran :")
			for t in textes:
				print("  %s « %s » %s, taille %d" % [_nom(t), t.text.left(60), _cadre(t), t.get_theme_font_size("font_size")])
		# Le même titre deux fois : au milieu de l'écran et sous la minimap.
		var titres := {}
		for t: Label in textes:
			if t.get_theme_font_size("font_size") >= TAILLE_TITRE:
				titres[t.text] = titres.get(t.text, []) + [_nom(t)]
		for titre: String in titres:
			if titres[titre].size() > 1 and not vus.has(titre):
				vus[titre] = "à %.1f s : deux fois à l'écran, %s" % [temps, titres[titre]]
		var encore := {}
		for i in textes.size():
			for j in range(i + 1, textes.size()):
				var a: Label = textes[i]
				var b: Label = textes[j]
				if mini(a.get_theme_font_size("font_size"), b.get_theme_font_size("font_size")) < TAILLE_MIN \
						or maxi(a.get_theme_font_size("font_size"), b.get_theme_font_size("font_size")) < TAILLE_TITRE \
						or not _cadre(a).intersects(_cadre(b)):
					continue
				var cle := "%s / %s" % [_nom(a), _nom(b)]
				encore[cle] = depuis.get(cle, 0.0) + root.get_process_delta_time()
				if encore[cle] >= RESTE_S and not vus.has(cle):
					vus[cle] = "à %.1f s : « %s » sur « %s »" % [temps, a.text, b.text]
		depuis = encore
	print("%d images regardées" % images)
	for note in _notes:
		print("  ", note)
	_verifier(butin, "du butin ramassé sous un titre")
	_verifier(niveau, "et un niveau gagné en même temps")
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


# Là où sont les lettres, pas tout le cadre : un texte centré dans une large boîte n'en
# occupe que le milieu.
func _cadre(texte: Label) -> Rect2:
	var cadre := texte.get_global_rect()
	var echelle := cadre.size.x / maxf(texte.size.x, 1.0)
	var police := texte.get_theme_font("font")
	var largeur := cadre.size.x
	for ligne in texte.text.split("\n"):
		largeur = minf(cadre.size.x, police.get_string_size(ligne, HORIZONTAL_ALIGNMENT_LEFT, -1,
			texte.get_theme_font_size("font_size")).x * echelle) if ligne == texte.text else cadre.size.x
	var decale := 0.0
	if texte.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		decale = (cadre.size.x - largeur) / 2.0
	elif texte.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		decale = cadre.size.x - largeur
	var hauteur := minf(cadre.size.y, police.get_height(texte.get_theme_font_size("font_size")) * echelle \
		* maxi(texte.get_visible_line_count(), 1))
	var descend := 0.0
	if texte.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		descend = (cadre.size.y - hauteur) / 2.0
	elif texte.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		descend = cadre.size.y - hauteur
	return Rect2(cadre.position + Vector2(decale, descend), Vector2(largeur, hauteur))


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
