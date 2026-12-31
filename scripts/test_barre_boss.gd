extends SceneTree
## =============================================================================
## test_barre_boss.gd — Deux barres de boss à la fois, l'une sous l'autre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barre_boss.gd
##
## Sur la carte d'essai, avec le vrai cadre de la cible, l'annonce « VAGUE n » et
## les messages de butin : rien ne se recouvre, quel que soit l'ordre d'arrivée
## ou de mort des boss.

const Cartes := preload("res://scripts/cartes.gd")
const BarreBoss := preload("res://scripts/barre_boss.gd")
const HAUT := 96.0

var _echecs := 0
var _scene: Node
var _cible: CanvasLayer
var _vagues: Node
var _butin: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Barres de boss ===")
	# L'ancienne règle, celle des autres cartes (test_barres_en_haut) : forcée avant la carte.
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("barres_en_haut", false)
	_scene = load(Cartes.CARTES["essai"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	_cible = get_first_node_in_group("joueur").get_node("Ciblage")._cadre
	_vagues = get_first_node_in_group("vagues")
	_butin = root.find_child("ButinJoueur", true, false)
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(1280, 960)]:
		root.size = taille
		await _images(2)
		await _ordres(taille)
		await _voisins(taille)
	_scene.free()
	await _sur_jeanzantest()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La première arrivée reste en haut ; celle qui reste seule y remonte.
func _ordres(taille: Vector2i) -> void:
	for sens in [0, 1]:
		var barres := _deux_barres()
		var une: CanvasLayer = barres[sens]
		var autre: CanvasLayer = barres[1 - sens]
		var titre := "%s, ordre %d" % [taille, sens + 1]
		une.visible = true
		await _images(2)
		_verifier(_haut(une) == HAUT, "%s : seule, à sa place (%d)" % [titre, _haut(une)])
		autre.visible = true
		await _images(2)
		_verifier(_haut(une) == HAUT and _sous(une, autre), "%s : la deuxième dessous (%d et %d)" % [titre, _haut(une), _haut(autre)])
		une.actualiser(5)
		une.enerver()
		await _images(2)
		_verifier(_haut(une) == HAUT and _sous(une, autre), "%s : furieux, rien ne bouge" % titre)
		une.visible = false
		await _images(2)
		_verifier(_haut(autre) == HAUT, "%s : la première meurt, l'autre remonte (%d)" % [titre, _haut(autre)])
		une.visible = true
		await _images(2)
		_verifier(_haut(autre) == HAUT and _sous(autre, une), "%s : relevé, il passe dessous (%d et %d)" % [titre, _haut(autre), _haut(une)])
		autre.free()
		await _images(2)
		_verifier(_haut(une) == HAUT, "%s : la première disparaît avec son boss, l'autre remonte (%d)" % [titre, _haut(une)])
		une.free()


# Le cadre de la cible et son message au-dessus, l'annonce et le butin dessous.
func _voisins(taille: Vector2i) -> void:
	var barres := _deux_barres()
	var annonce: Label = _vagues._titre
	var place_annonce := annonce.global_position.y
	var place_butin: float = _butin._messages.position.y  # la sienne : un titre au milieu le fait descendre en plus
	_cible.montrer("Cethiel", 50, 100)
	_cible.message("Hors de portée", 60.0)
	_vagues._annoncer("VAGUE 10")
	_butin.message("Potion")
	for visibles in [1, 2]:
		barres[visibles - 1].visible = true
		await _images(2)
		var zones := {"cible": _cible.cadre.get_global_rect(), "message": _cible.etiquette_message.get_global_rect(),
			"annonce": annonce.get_global_rect(), "butin": _butin._messages.get_global_rect()}
		var couverts := []
		for i in visibles:
			for nom: String in zones:
				if zones[nom].size.y > 0.0 and barres[i].cadre.get_global_rect().intersects(zones[nom]):
					couverts.append("%s sur la barre %d" % [nom, i + 1])
		_verifier(couverts.is_empty() and annonce.visible, "%s, %d barre(s) : rien ne se recouvre %s" % [taille, visibles, couverts])
	for barre in barres:
		barre.free()
	await _images(2)
	_verifier(is_equal_approx(annonce.global_position.y, place_annonce)
			and is_equal_approx(_butin._messages.position.y, place_butin),
		"%s, plus de boss : l'annonce et le butin reprennent leur place (%d et %d)" % [taille,
			annonce.global_position.y, _butin._messages.position.y])
	_cible.cacher()


# Cethiel et le dragon vert ensemble : le conseil du chevalier reste lisible.
func _sur_jeanzantest() -> void:
	_scene = load(Cartes.CARTES["jeanzantest"]["scene"]).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(20)
	var encaisse: Node = get_first_node_in_group("joueur").get_node("CombatJoueur").pouvoirs.encaisse
	for taille in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = taille
		await _images(2)
		var barres := _deux_barres()
		encaisse._montrer()
		for barre in barres:
			barre.visible = true
			await _images(2)
			var couverts: Array = encaisse._texte.get_children().filter(func(ligne: Label) -> bool:
				return barres.any(func(b: CanvasLayer) -> bool: return b.visible and b.cadre.get_global_rect().intersects(ligne.get_global_rect())))
			_verifier(couverts.is_empty() and encaisse._texte.is_visible_in_tree(), "%s, %d barre(s) : « Ta cuirasse a encaissé ! » se lit dessous (%d)" % [
				taille, barres.find(barre) + 1, encaisse._texte.get_global_rect().position.y])
		for barre in barres:
			barre.free()
		encaisse.finir()
	_scene.free()


func _deux_barres() -> Array:
	var barres := []
	for nom in ["Cethiel", "Dragon vert"]:
		var barre := BarreBoss.new()
		_scene.add_child(barre)
		barre.definir(nom, 10)
		barres.append(barre)
	return barres


func _haut(barre: CanvasLayer) -> float:
	return barre.cadre.get_global_rect().position.y


func _sous(haute: CanvasLayer, basse: CanvasLayer) -> bool:
	return _haut(basse) >= haute.cadre.get_global_rect().end.y


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
