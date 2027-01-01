extends SceneTree
## =============================================================================
## test_degats_recus.gd — La vie perdue reste grise un instant sur la barre du héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_degats_recus.gd

const Cartes := preload("res://scripts/cartes.gd")

var _echecs := 0
var _gris: Control
var _barre: ProgressBar
var _combat: Node
var _modele: Personnage
var _lignes: Array = []


## Un journal de partie qui garde ses lignes ici.
class FauxJournal:
	extends Node
	var lignes: Array
	func info(categorie: String, message: String) -> void:
		lignes.append("[%s] %s" % [categorie, message])


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame


func _ouvrir(carte: String) -> void:
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10 \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	var joueur := current_scene.get_node("Player")
	joueur.get_node("Regeneration").process_mode = Node.PROCESS_MODE_DISABLED
	_combat = joueur.get_node("CombatJoueur")
	_modele = root.get_node("Joueur").personnage
	_barre = current_scene.get_node("Hud").barre_pv
	_gris = _barre.get_node_or_null("DegatsRecus")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)


func _lancer() -> void:
	var journal := FauxJournal.new()
	journal.lignes = _lignes
	root.add_child(journal)
	root.get_node("Debug")._modules["log"] = journal
	# Chakapif : « avec les mêmes durées et les mêmes couleurs » (#316), « oui, pareil partout ».
	# La carte de jeu en dernier : changer de carte rallume un système éteint à la main.
	for carte in ["jeanzantest", "essai", "jeu"]:
		print("== Carte : %s ==" % carte)
		await _ouvrir(carte)
		_verifier(_gris != null, "posé sur la barre de vie")
		if _gris != null:
			await _tester_un_coup()
			await _tester_plusieurs_coups()
			await _tester_ce_qui_ne_compte_pas()
			await _tester_la_lecture()
			if carte == "jeanzantest":
				await _tester_avec_l_alerte_de_vie()
	Catalogue.forcer_systeme("degats_recus", false)
	await _ouvrir("jeu")
	_combat.recevoir_degats(10)
	_verifier(_gris == null and _barre.value == _modele.obtenir_pv(), "système éteint : la barre d'avant")
	root.get_node("Debug")._modules.erase("log")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _vie(pv: int, pv_max := 1000) -> void:
	_modele.definir_pv_max(pv_max)
	_modele.definir_pv(pv)


# Un vrai coup : l'armure passe avant. Renvoie la vie perdue.
func _recevoir(degats: int) -> int:
	var avant := _modele.obtenir_pv()
	_combat.recevoir_degats(degats)
	return avant - _modele.obtenir_pv()


func _vider() -> void:
	for i in 200:
		await process_frame
		if _gris.total == 0:
			return


func _tester_un_coup() -> void:
	print("-- Un coup --")
	_vie(1000)
	await _images(2)
	_lignes.clear()
	var pris := _recevoir(300)
	await _images(1)
	var gris: Rect2 = _gris.partie_grise()
	_verifier(_gris.texte() == "−%d" % pris and pris > 0, "le nombre est la vie perdue : %s" % _gris.texte())
	_verifier(absf(gris.position.x - _barre.size.x * (1000 - pris) / 1000.0) < 0.5
		and absf(gris.end.x - _barre.size.x) < 0.5, "grise de la vie qui reste à celle d'avant : %s" % gris)
	await _images(44)
	_verifier(_gris.reste() == 1.0, "0,75 s après, toujours grise")
	await _images(12)
	var milieu: float = _gris.reste()
	_verifier(milieu > 0.0 and milieu < 1.0, "puis elle se vide : il en reste %d %%" % roundi(milieu * 100.0))
	await _images(20)
	_verifier(_gris.total == 0 and not _gris.is_processing(), "et plus rien, sans calcul inutile")
	_verifier(_lignes.filter(func(l: String) -> bool: return l.begins_with("[degats_recus]"))
		== ["[degats_recus] barre grise : %d reçus en 1 coup, vie de 1000 à %d" % [pris, 1000 - pris]],
		"une ligne au journal : %s" % [_lignes.filter(func(l: String) -> bool: return "recus" in l)])


func _tester_plusieurs_coups() -> void:
	print("-- Des coups rapprochés --")
	_vie(1000)
	var pris := _recevoir(100)
	await _images(30)
	pris += _recevoir(50)
	await _images(30)
	pris += _recevoir(50)
	await _images(1)
	_verifier(_gris.texte() == "−%d" % pris, "trois coups en une seconde : additionnés, %s" % _gris.texte())
	_verifier(absf(_gris.partie_grise().end.x - _barre.size.x) < 0.5, "la partie grise couvre les trois")
	await _vider()
	var seul := _recevoir(50)
	_verifier(_gris.texte() == "−%d" % seul, "plus tard : le compte repart, %s" % _gris.texte())
	_modele.modifier_pv(20)
	await _images(1)
	_verifier(absf(_gris.partie_grise().position.x - _barre.size.x * _barre.ratio) < 0.5,
		"un soin recouvre la partie grise")
	await _vider()


func _tester_ce_qui_ne_compte_pas() -> void:
	print("-- Ce qui n'est pas un coup --")
	_vie(1000)
	_modele.definir_pv_max(800)  # une armure enlevée, par exemple
	await _images(2)
	_verifier(_gris.total == 0, "maximum baissé : rien")
	_modele.modifier_pv(-100)
	_modele.modifier_pv(100)
	_verifier(_gris.total == 0, "vie changée sans coup : rien")
	_combat.stats.invincible = true
	_recevoir(100)
	_verifier(_gris.total == 0, "invincible : rien")
	_combat.stats.invincible = false


## Le nombre reste dans la barre et ne touche jamais les points de vie écrits.
func _tester_la_lecture() -> void:
	print("-- Lisible à tous les niveaux de vie --")
	var fautes: Array = []
	for vie in range(1000, 49, -50):
		_vie(vie)
		await _images(1)
		_recevoir(40)
		var place: Rect2 = _gris.place_du_nombre()
		if place.intersects(_gris._place_des_points_de_vie()) or place.position.x < 0.0 or place.end.x > _barre.size.x:
			fautes.append(vie)
		await _vider()
	_verifier(fautes.is_empty(), "20 niveaux de vie, gêné à : %s" % [fautes])
	_vie(11000, 11000)
	_recevoir(9000)
	await _images(1)
	var grand: Rect2 = _gris.place_du_nombre()
	_verifier(not grand.intersects(_gris._place_des_points_de_vie()) and grand.end.x <= _barre.size.x,
		"avec 11 000 points de vie aussi : %s" % _gris.texte())
	await _vider()


## Jeanzantest : le bord rouge de la vie basse et les nombres des ennemis restent à leur place.
func _tester_avec_l_alerte_de_vie() -> void:
	print("-- Avec la vie basse et les nombres de dégâts --")
	var bord: CanvasLayer = current_scene.get_node("Vagues/BordDeVieBasse")
	var nombres: CanvasLayer = current_scene.find_children("*", "CanvasLayer", true, false).filter(
		func(n: Node) -> bool: return n.get_script() == preload("res://scripts/chiffres_degats.gd"))[0]
	_vie(4000, 10000)
	await _images(60)
	var pris := _recevoir(1500)
	await _images(2)
	_verifier(bord.visible and bord.eclat > 0.0 and _gris.texte() == "−%d" % pris and _gris.reste() == 1.0,
		"à 25 %% de vie, un coup : le bord rouge s'allume et la barre garde %s en gris" % _gris.texte())
	_verifier(bord.layer < current_scene.get_node("Hud").layer, "le bord rouge passe sous la barre de vie")
	_verifier(nombres._actifs.is_empty(), "un coup reçu n'écrit rien au-dessus des ennemis")
	await _vider()
	_verifier(bord.visible and bord.bord > 0.0 and _gris.total == 0, "le gris parti, l'alerte reste tant que la vie est basse")
	# La foule d'une vague : cinq coups par seconde, pendant quatre secondes.
	_vie(10000, 10000)
	await _images(60)
	pris = 0
	for coup in 20:
		pris += _recevoir(300)
		await _images(12)
	var gris: Rect2 = _gris.partie_grise()
	_verifier(_gris.total == pris and absf(gris.end.x - _barre.size.x) < 0.5 and absf(gris.position.x - _barre.size.x * _barre.ratio) < 0.5,
		"une foule : un seul total, %s, sur toute la vie perdue" % _gris.texte())
	await _vider()
