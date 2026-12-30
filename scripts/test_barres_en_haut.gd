extends SceneTree
## =============================================================================
## test_barres_en_haut.gd — Les barres de boss sur la ligne du haut (barres_en_haut)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barres_en_haut.gd
## Carte d'essai, en 1280×720 et 1920×1080, l'objectif de l'histoire affiché : une à trois
## barres côte à côte en haut, rien sous la minimap, l'objectif ou le bouton spécial, le cadre
## de la cible dessous. Un vrai boss frappé : aucune barre dans les deux tiers du milieu de
## l'écran, ni au-dessus de lui, ni une seconde dans le cadre de la cible. Au journal.

const Cartes := preload("res://scripts/cartes.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")

var _echecs := 0
var _scene: Node
var _notes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Barres de boss en haut ===")
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(t: String) -> void: _notes.append(t))
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(30)
	_verifier(BarreBoss.barres_en_haut(), "le système est allumé sur la carte d'essai")
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await _images(3)
		await _la_ligne(taille)
	root.size = Vector2i(1280, 720)
	await _images(3)
	await _un_vrai_boss()
	_scene.free()
	await _images(2)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _la_ligne(taille: Vector2i) -> void:
	var ecran := root.get_visible_rect()
	var cible: CanvasLayer = get_first_node_in_group("joueur").get_node("Ciblage")._cadre
	cible.montrer("Cethiel", 50, 100)
	var objectif := root.find_child("ObjectifHistoire", true, false) as Control
	_verifier(objectif != null and objectif.is_visible_in_tree(), "%s : l'objectif de l'histoire est affiché" % taille)
	var barres: Array = []
	for nom in ["Cethiel", "Vorndrak", "Reine"]:
		var barre := BarreBoss.new()
		_scene.add_child(barre)
		barre.definir(nom, 100)
		barre.visible = true
		barres.append(barre)
		await _images(2)
		var rects: Array = barres.map(func(b: CanvasLayer) -> Rect2: return b.cadre.get_global_rect())
		var titre := "%s, %d boss" % [taille, barres.size()]
		var meme_ligne := rects.all(func(r: Rect2) -> bool: return is_equal_approx(r.position.y, rects[0].position.y))
		var fines := true
		for r: Rect2 in rects:
			fines = fines and r.position.y <= 6.0 and r.size.y <= 34.0 and r.size.x <= ecran.size.x * 0.25 + 1.0
		_verifier(meme_ligne and fines, "%s : en haut, sur une seule ligne, fines %s" % [titre, rects])
		var a_part := true
		for i in rects.size():
			for j in i:
				a_part = a_part and not rects[i].intersects(rects[j])
		var gauche: float = rects.map(func(r: Rect2) -> float: return r.position.x).min()
		var droite: float = rects.map(func(r: Rect2) -> float: return r.end.x).max()
		_verifier(a_part and absf((gauche + droite) / 2.0 - ecran.size.x / 2.0) < 2.0, "%s : côte à côte, au centre" % titre)
		var zones := {"minimap": get_first_node_in_group("zone_minimap").get_node("Cadre").get_global_rect(),
			"objectif": objectif.get_global_rect() if objectif != null else Rect2(),
			"cible": cible.cadre.get_global_rect(), "message": cible.etiquette_message.get_global_rect()}
		var special := root.find_child("BoutonSpecial", true, false)
		if special != null and special.get_node_or_null("Racine/Bouton") != null:
			zones["bouton spécial"] = special.get_node("Racine/Bouton").get_global_rect()
		var couverts: Array = []
		for nom_zone: String in zones:
			for r: Rect2 in rects:
				if zones[nom_zone].size.y > 0.0 and r.intersects(zones[nom_zone]):
					couverts.append(nom_zone)
		_verifier(couverts.is_empty(), "%s : rien sous la minimap, l'objectif, le cadre de la cible ni le bouton spécial %s" % [titre, couverts])
	for barre: CanvasLayer in barres:
		barre.free()
	await _images(2)
	_verifier(is_equal_approx(cible.get_node("Haut").offset_top, 12.0), "%s : plus de boss, le cadre de la cible remonte (%d)" % [
		taille, cible.get_node("Haut").offset_top])
	cible.cacher()


# Un vrai boss (le dragon de l'essai), frappé : sa barre en haut, rien au milieu ni au-dessus de lui.
func _un_vrai_boss() -> void:
	_scene.add_child(load("res://scenes/essais/boss_dragon.tscn").instantiate())
	await _images(10)
	var boss: Node3D = get_nodes_in_group("boss").filter(func(b: Node) -> bool: return b.name == "BossDragon")[0]
	_notes.clear()
	boss.subir_degats(100)
	await _images(3)
	var ciblage: Node = get_first_node_in_group("joueur").get_node("Ciblage")
	ciblage.choisir(boss)
	await _images(3)
	var ecran := root.get_visible_rect()
	var milieu := Rect2(ecran.size / 6.0, ecran.size * 2.0 / 3.0)
	var barre: CanvasLayer = boss.get_node("BarreBoss")
	_verifier(barre.visible and barre.en_haut, "frappé : sa barre est en haut")
	var au_milieu: Array = []
	for b: CanvasLayer in get_nodes_in_group(BarreBoss.GROUPE):
		if b.visible and b.cadre.get_global_rect().intersects(milieu):
			au_milieu.append(b.name)
	var cadre: CanvasLayer = ciblage._cadre
	if cadre.barre.is_visible_in_tree() and cadre.barre.get_global_rect().intersects(milieu):
		au_milieu.append("cadre de la cible")
	_verifier(au_milieu.is_empty(), "pendant le combat, aucune barre dans les deux tiers du milieu de l'écran %s" % [au_milieu])
	boss.subir_degats(10)
	await _images(2)
	_verifier(not cadre.barre.visible and not cadre.nom.visible, "visé : pas de seconde barre dans le cadre de la cible (visé : %s, marqué : %s, cadre : %s)" % [
		ciblage.cible_actuelle() == boss, boss.has_meta(BarreBoss.META_EN_HAUT), cadre.cadre.visible])
	# Sa malédiction (#1444, une case dans « effets » du cadre de la cible) se lit sous la ligne.
	var case := ColorRect.new()
	case.custom_minimum_size = Vector2(28, 28)
	cadre.effets.add_child(case)
	await _images(3)
	var ligne: Rect2 = barre.cadre.get_global_rect()
	_verifier(case.is_visible_in_tree() and case.get_global_rect().position.y >= ligne.end.y and not case.get_global_rect().intersects(milieu),
		"visé et maudit : la case de la malédiction se lit, sous la barre fine (%s sous %s)" % [case.get_global_rect(), ligne])
	case.free()
	var montree := _notes.any(func(t: String) -> bool: return t.begins_with("[barre] barre de boss montrée en haut : "))
	_verifier(montree, "au journal : montrée, pour quel boss")
	barre.visible = false
	await _images(3)
	_verifier(cadre.barre.visible and _notes.any(func(t: String) -> bool: return t.begins_with("[barre] barre de boss retirée du haut")),
		"combat fini : retirée, au journal ; le cadre de la cible a de nouveau sa barre")
	ciblage.perdre()
	await _au_dessus_des_corps()


# Un corps qui porte une barre au-dessus de lui (Garm, le gardien des orages…) : sa vie en
# haut, elle se cache et ne revient pas quand il est frappé. Un ennemi ordinaire garde la sienne.
func _au_dessus_des_corps() -> void:
	var corps: Array = []
	for id: String in ["squelette_guerrier", "squelette_hache"]:
		var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
		e.id_pnj = id
		_scene.add_child(e)
		e.global_position = Vector3(300, 0, 300) + Vector3(corps.size() * 4.0, 0, 0)
		e.set_physics_process(false)
		corps.append(e)
	await _images(3)
	var boss: Node3D = corps[0]
	var barre := BarreBoss.new()
	_scene.add_child(barre)
	barre.rapetisser("", func() -> Node3D: return boss)  # en haut : seulement à qui elle est
	barre.definir(boss.personnage.obtenir_nom(), boss.personnage.obtenir_pv_max())
	_notes.clear()
	barre.visible = true
	await _images(3)
	for e: Node3D in corps:
		e.subir_degats(1)
	await _images(3)
	_verifier(not boss.get_node("BarreVie").visible and _notes.any(func(t: String) -> bool: return t.begins_with("[barre] barre au-dessus de %s cachée" % boss.name)),
		"sa vie en haut : plus de barre au-dessus de lui, même frappé ; au journal")
	_verifier(corps[1].get_node("BarreVie").visible, "un ennemi ordinaire garde la sienne")
	barre.visible = false
	await _images(2)
	_verifier(boss.get_node("BarreVie").visible, "son combat fini : elle revient au-dessus de lui")
	barre.free()
	for e: Node3D in corps:
		e.free()


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
