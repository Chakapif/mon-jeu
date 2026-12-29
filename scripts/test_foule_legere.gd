extends SceneTree
## =============================================================================
## test_foule_legere.gd — En foule, des décisions espacées, et le même combat
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_foule_legere.gd
## Le temps est compté en entier, un petit groupe décide à chaque pas, une foule un pas sur
## trois ; le délai entre le geste et le coup ne change pas. Éteint sur les autres cartes.

const Cartes := preload("res://scripts/cartes.gd")
const Apparition := preload("res://scripts/apparition.gd")
const SYSTEME := "foule_legere"
const DALLE := Vector3(0, 300, 0)  # dans le ciel : rien d'autre ne gêne

var _echecs := 0
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Foule légère ===")
	root.get_node("Sauvegarde").actif = false
	for carte: String in ["jeu", "jeanzantest"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		_verifier(not Catalogue.systeme_actif(SYSTEME), "carte « %s » : éteint" % carte)
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		await process_frame
	await _images(10)
	for nom: String in ["EvenementManche", "BulleEnnemis"]:
		var noeud := current_scene.find_child(nom, true, false)
		if noeud != null:
			noeud.process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_poser_la_dalle()
	_heros = current_scene.get_node("Player")
	_heros.set_physics_process(false)
	_heros.global_position = DALLE + Vector3.UP * 0.05
	root.get_node("Joueur").personnage.invulnerable = true
	_qui_decide_toujours()
	await _un_groupe(4, 1.0, 1.0)
	await _un_groupe(12, 0.5, 0.9)
	await _un_groupe(24, 0.3, 0.75)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _poser_la_dalle() -> void:
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(80, 1, 80)
	corps.add_child(forme)
	corps.position = DALLE + Vector3.DOWN * 0.5
	current_scene.add_child(corps)


func _qui_decide_toujours() -> void:
	for cas: Array in [["squelette_guerrier", true], ["squelette_mage_feu", true], ["squelette_chevalier", false],
			["squelette_golem", false], ["infernal", false], ["elephant_guerre", false]]:
		var ennemi := Apparition.creer(cas[0])
		current_scene.add_child(ennemi)
		_verifier((ennemi._foule != null) == cas[1], "%s : %s" % [cas[0], "peut attendre son tour" if cas[1] else "décide à chaque pas"])
		ennemi.free()


# Dix secondes de combat : la part des pas où ils décident, et le délai entre geste et coup.
func _un_groupe(nombre: int, au_moins: float, au_plus: float) -> void:
	var ennemis: Array = []
	for i in nombre:
		var ennemi := Apparition.creer(["squelette_guerrier", "squelette_mage_feu"][i % 2])
		ennemi.set_meta("poste_bulle", true)
		ennemi.position = DALLE + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / nombre) * (4.0 + i % 5) + Vector3.UP * 0.05
		current_scene.add_child(ennemi)
		ennemi.distance_abandon = 0.0
		ennemi.distance_detection = 100.0
		ennemis.append(ennemi)
	await _images(60)
	var decisions := 0
	var pas := 0
	var temps := 0.0
	var partis := {}
	var delais: Array[float] = []
	for image in 600:
		var avant := ennemis.map(func(e: Node) -> float: return e._foule._attendu)
		await physics_frame
		for i in nombre:
			var ennemi: Node = ennemis[i]
			pas += 1
			if ennemi._foule._attendu <= 0.0:
				decisions += 1
				temps += avant[i] + 1.0 / 60.0
			if ennemi._impact_dans >= 0.0 and not partis.has(i):
				partis[i] = image
			elif ennemi._impact_dans < 0.0 and partis.has(i):
				delais.append((image - partis[i]) / 60.0 - ennemi.delai_impact)
				partis.erase(i)
	var part := float(decisions) / pas
	_verifier(part >= au_moins - 0.02 and part <= au_plus, "%d squelettes : ils décident à %.0f %% des pas" % [nombre, part * 100.0])
	_verifier(absf(temps - pas / 60.0) < nombre * 0.1, "tout le temps leur est compté : %.1f s sur %.1f" % [temps, pas / 60.0])
	delais.sort()
	var milieu := delais[delais.size() / 2] if not delais.is_empty() else INF
	_verifier(absf(milieu) <= 0.034, "du geste au coup, à deux pas près de la fiche : %.3f s d'écart, sur %d coups" % [milieu, delais.size()])
	for ennemi: Node in ennemis:
		ennemi.queue_free()
	for tir in get_nodes_in_group("projectiles_ennemis"):
		tir.queue_free()
	await _images(60)


func _images(nombre: int) -> void:
	for i in nombre:
		await process_frame
