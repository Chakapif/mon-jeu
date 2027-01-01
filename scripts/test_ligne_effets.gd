extends SceneTree
## =============================================================================
## test_ligne_effets.gd — La ligne d'effets sous la barre fine d'un boss (ligne_effets.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ligne_effets.gd
## Carte d'essai, en 1280×720, 1920×1080 et dans une fenêtre plus carrée, un à trois boss :
## la ligne est sous sa barre, tout en haut, jamais sur le cadre de la cible ni sur la ligne
## d'un autre boss. Puis le temps : les secondes descendent, un effet redit repart, un effet
## fini s'en va, la pause l'arrête, la barre cachée l'efface. Au journal : une ligne par
## effet montré, relancé ou fini, aucune par image. Sans barre en haut : rien.

const Cartes := preload("res://scripts/cartes.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const LigneEffets := preload("res://scripts/ligne_effets.gd")

var _echecs := 0
var _scene: Node
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Ligne d'effets des boss ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void:
		if "[effet]" in t:
			_notes.append(t))
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(30)
	_verifier(BarreBoss.barres_en_haut() and LigneEffets.actif(), "les barres en haut et les effets visibles sont allumés sur la carte d'essai")
	_les_icones()
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1024, 768)]:
		root.size = taille
		await _images(3)
		await _sous_la_barre(taille)
	root.size = Vector2i(1280, 720)
	await _images(3)
	await _le_temps()
	await _sans_barre_en_haut()
	_scene.free()
	await _images(2)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Chaque nom d'icône des données mène à une image du paquet d'icônes du dépôt.
func _les_icones() -> void:
	var icones: Dictionary = LigneEffets.reglages().get("icones", {})
	var perdues: Array = []
	for nom: String in icones:
		var image := str(icones[nom].get("image", ""))
		if not image.begins_with("res://assets/icones/") or not ResourceLoader.exists(image):
			perdues.append(nom)
	_verifier(icones.size() >= 6 and perdues.is_empty(), "les %d icônes des données sont dans le paquet du dépôt %s" % [icones.size(), perdues])


func _sous_la_barre(taille: Vector2i) -> void:
	var ecran := root.get_visible_rect()
	var cible: CanvasLayer = get_first_node_in_group("joueur").get_node("Ciblage")._cadre
	cible.montrer("Cethiel", 50, 100)
	await _images(2)
	var barres: Array = []
	for nom in ["Cethiel", "Vorndrak", "Reine"]:
		var barre := BarreBoss.new()
		_scene.add_child(barre)
		barre.definir(nom, 100)
		barre.visible = true
		barres.append(barre)
		await _images(2)
		var sans_effet: float = cible.cadre.get_global_rect().position.y
		for b: CanvasLayer in barres:
			LigneEffets.montrer(b, "À découvert", "a_decouvert", 4.0)
			LigneEffets.montrer(b, "Étranglé", "etrangle", 9.0)
		await _images(3)
		var titre := "%s, %d boss" % [taille, barres.size()]
		var rangees: Array = []
		var bien_placees := true
		var dans_la_largeur := true
		var deux_cases := true
		for b: CanvasLayer in barres:
			var ligne: Control = b.ligne_effets()
			var rangee: Rect2 = (ligne.get_node("Rangee") as Control).get_global_rect()
			var vie: Rect2 = b._barre.get_global_rect()
			var cadre: Rect2 = b.cadre.get_global_rect()
			rangees.append(rangee)
			bien_placees = bien_placees and ligne.is_visible_in_tree() and rangee.position.y >= vie.end.y - 0.5 \
					and rangee.end.y <= ecran.size.y * 0.1 and cadre.end.y >= rangee.end.y - 0.5
			dans_la_largeur = dans_la_largeur and rangee.position.x >= cadre.position.x - 1.0 and rangee.end.x <= cadre.end.x + 1.0 \
					and (ligne.get_node("Rangee") as Control).get_combined_minimum_size().x <= cadre.size.x + 1.0
			var cases: Array = ligne.get_node("Rangee").get_children()
			deux_cases = deux_cases and cases.size() == 2 and ligne.en_cours().size() == 2 \
					and not (cases[0] as Control).get_global_rect().intersects((cases[1] as Control).get_global_rect())
		_verifier(bien_placees, "%s : chaque ligne sous sa barre, dans le dixième du haut %s" % [titre, rangees])
		_verifier(dans_la_largeur, "%s : chaque ligne tient dans la largeur de sa barre" % titre)
		_verifier(deux_cases, "%s : deux effets, deux cases côte à côte" % titre)
		var a_part := true
		for i in rangees.size():
			for j in i:
				a_part = a_part and not rangees[i].intersects(rangees[j])
		var sous: Rect2 = cible.cadre.get_global_rect()
		_verifier(a_part and rangees.all(func(r: Rect2) -> bool: return not r.intersects(sous) and sous.position.y >= r.end.y),
			"%s : aucune ligne sur une autre, le cadre de la cible dessous (%.0f)" % [titre, sous.position.y])
		if barres.size() == 1:
			var texte := _texte(barre, 0)
			_verifier(texte == "À découvert 4 s" and _texte(barre, 1) == "Étranglé 9 s", "%s : le nom et les secondes se lisent (« %s »)" % [titre, texte])
			var images: Array = barre.ligne_effets().get_node("Rangee").get_child(0).find_children("*", "TextureRect", true, false)
			_verifier(images.size() == 1 and images[0].texture != null and images[0].size.x >= 14.0, "%s : son icône est là" % titre)
		else:
			_verifier(_texte(barre, 0).ends_with("4 s"), "%s : les secondes se lisent (« %s »)" % [titre, _texte(barre, 0)])
		if barres.size() == 3:
			LigneEffets.montrer(barre, "Armure brisée", "armure_brisee", 12.0)
			await _images(3)
			var etroite := barre.ligne_effets().get_node("Rangee") as Control
			_verifier(_texte(barre, 0) == "4 s" and _texte(barre, 2) == "12 s" and etroite.get_combined_minimum_size().x <= barre.cadre.size.x + 1.0,
				"%s : trois effets à l'étroit, les noms s'effacent, les secondes restent (« %s »)" % [titre, _texte(barre, 0)])
		for b: CanvasLayer in barres:
			b.ligne_effets().vider("essai")
		await _images(3)
		_verifier(is_equal_approx(cible.cadre.get_global_rect().position.y, sans_effet),
			"%s : sans effet, le cadre de la cible reprend sa place" % titre)
	for barre: CanvasLayer in barres:
		barre.free()
	cible.cacher()
	await _images(2)


func _le_temps() -> void:
	var barre := BarreBoss.new()
	_scene.add_child(barre)
	barre.definir("Garm", 100)
	barre.visible = true
	await _images(2)
	_verifier(barre.find_child("LigneEffets", true, false) == null, "une barre sans effet : rien de plus dans la barre")
	var ligne: Control = barre.ligne_effets()
	await _images(2)
	_verifier(not ligne.is_processing() and not ligne.visible, "aucun effet : la ligne est cachée et ne calcule rien")
	_notes.clear()
	LigneEffets.montrer(barre, "Étranglé", "etrangle", 3.0)
	await _images(2)
	_verifier(_notes.size() == 1 and "Garm : Étranglé, 3.0 s" in _notes[0], "au journal, l'effet montré %s" % [_notes])
	_verifier(_texte(barre, 0) == "Étranglé 3 s" and ligne.is_processing(), "il se lit : « %s »" % _texte(barre, 0))
	await _images(70)
	_verifier(_texte(barre, 0) == "Étranglé 2 s", "1,2 s plus tard : « %s »" % _texte(barre, 0))
	_verifier(_notes.size() == 1, "aucune ligne au journal pendant qu'il dure (%d)" % _notes.size())
	LigneEffets.montrer(barre, "Étranglé", "etrangle", 6.0)
	LigneEffets.montrer(barre, "Étranglé", "etrangle", 5.9)
	_verifier(_notes.size() == 2 and "Étranglé repart pour 6.0 s" in _notes[1] and ligne.en_cours().size() == 1,
		"redit plus long : il repart, une seule case, une seule ligne %s" % [_notes.slice(1)])
	LigneEffets.montrer(barre, "Brûle", "brule", 1.0)
	await _images(2)
	_verifier(ligne.en_cours().size() == 2 and _texte(barre, 1) == "Brûle 1 s", "un second effet à côté")
	await _images(64)
	_verifier(ligne.en_cours().size() == 1 and _notes.any(func(n: String) -> bool: return "Brûle fini (son temps est passé)" in n),
		"son temps passé, il s'en va seul, et le journal le dit")
	LigneEffets.retirer(barre, "Étranglé")
	LigneEffets.retirer(barre, "Étranglé")
	await _images(2)
	_verifier(_notes.filter(func(n: String) -> bool: return "Étranglé fini (retiré)" in n).size() == 1 and not ligne.visible
		and not ligne.is_processing(), "retiré plus tôt : une ligne au journal, la ligne d'effets se cache et ne calcule plus")
	# La pause arrête le temps d'un effet.
	LigneEffets.montrer(barre, "Étourdi", "etourdi", 2.0)
	await _images(2)
	var avant: float = ligne.en_cours()[0]["reste"]
	paused = true
	await _images(30)
	var pendant: float = ligne.en_cours()[0]["reste"]
	paused = false
	await _images(2)
	_verifier(is_equal_approx(avant, pendant) and avant > 1.9, "en pause, le temps de l'effet ne passe pas (%.2f s puis %.2f s)" % [avant, pendant])
	# Une icône inconnue : le nom seul, et le journal le dit.
	LigneEffets.montrer(barre, "Gelé", "icone_inconnue", 2.0)
	await _images(2)
	var case := ligne.get_node("Rangee").get_child(1)
	_verifier(case.get_child_count() == 1 and _texte(barre, 1) == "Gelé 2 s" and _notes.any(func(n: String) -> bool: return "pas d'icône" in n),
		"une icône inconnue : le nom seul, dit au journal")
	LigneEffets.montrer(barre, "Gelé", "icone_inconnue", 0.0)
	_verifier(ligne.en_cours().size() == 1, "une durée nulle retire l'effet")
	# La barre cachée : tout s'efface.
	_notes.clear()
	barre.visible = false
	await _images(2)
	_verifier(ligne.en_cours().is_empty() and not ligne.is_processing() and _notes.size() == 1 and "sa barre se cache" in _notes[0],
		"la barre cachée, ses effets s'effacent %s" % [_notes])
	LigneEffets.montrer(null, "Rien", "etourdi", 1.0)
	LigneEffets.retirer(barre, "Rien")
	_verifier(_notes.size() == 1, "personne, ou un effet absent : rien ne se passe")
	barre.free()
	await _images(2)


# Les barres ailleurs qu'en haut (les autres cartes) : aucune ligne, rien au journal.
func _sans_barre_en_haut() -> void:
	Catalogue.forcer_systeme("barres_en_haut", false)
	_notes.clear()
	var barre := BarreBoss.new()
	_scene.add_child(barre)
	barre.definir("Cethiel", 100)
	barre.visible = true
	await _images(2)
	LigneEffets.montrer(barre, "Étourdi", "etourdi", 2.0)
	await _images(2)
	_verifier(not barre.en_haut and barre.ligne_effets() == null and barre.find_child("LigneEffets", true, false) == null
		and _notes.is_empty(), "sans barre en haut : pas de ligne d'effets, rien au journal")
	barre.visible = false
	barre.free()
	Catalogue.forcer_systeme("barres_en_haut", true)
	# La barre en haut, mais le système « effets_visibles » éteint : rien non plus.
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, false)
	barre = BarreBoss.new()
	_scene.add_child(barre)
	barre.definir("Cethiel", 100)
	barre.visible = true
	LigneEffets.montrer(barre, "Étourdi", "etourdi", 2.0)
	await _images(2)
	_verifier(barre.en_haut and barre.ligne_effets() == null and barre.find_child("LigneEffets", true, false) == null and _notes.is_empty(),
		"le système éteint : la barre du haut reste telle qu'elle était, rien au journal")
	barre.visible = false
	barre.free()
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, true)
	await _images(2)
	# Le système éteint pendant qu'un effet est montré : la ligne du boss s'efface aussitôt.
	barre = BarreBoss.new()
	_scene.add_child(barre)
	barre.definir("Cethiel", 100)
	barre.visible = true
	await _images(2)
	LigneEffets.montrer(barre, "Étourdi", "etourdi", 20.0)
	await _images(4)
	var ligne: Control = barre.ligne_effets()
	_verifier(ligne != null and ligne.en_cours().size() == 1 and ligne.visible, "un effet de 20 s sous la barre du boss")
	_notes.clear()
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, false)
	await _images(4)
	_verifier(ligne != null and ligne.en_cours().is_empty() and not ligne.visible and not ligne.is_processing()
		and is_zero_approx(ligne.custom_minimum_size.y) and _notes.size() == 1 and "le système s'éteint" in _notes[0],
		"le système éteint en route : la ligne du boss s'efface aussitôt, dit au journal %s" % [_notes])
	barre.visible = false
	barre.free()
	Catalogue.forcer_systeme(LigneEffets.SYSTEME, true)
	await _images(2)


func _texte(barre: CanvasLayer, rang: int) -> String:
	var rangee: Node = barre.ligne_effets().get_node("Rangee")
	if rang >= rangee.get_child_count():
		return ""
	var case := rangee.get_child(rang)
	return (case.get_child(case.get_child_count() - 1) as Label).text


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
