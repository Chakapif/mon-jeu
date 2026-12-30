extends SceneTree
## =============================================================================
## test_limite_rattrapage.gd — Trop lent, le jeu ralentit au lieu de saccader
## =============================================================================
##   godot --headless --path . -s res://scripts/test_limite_rattrapage.gd
## Sans --fixed-fps : avec lui, Godot n'applique aucune limite. Les durées sont donc
## réelles. D'abord sans rien d'autre, à vitesse normale puis sous une charge forcée,
## avec et sans la limite ; ensuite les trois cartes.

const Limite := preload("res://scripts/limite_rattrapage.gd")
const Cartes := preload("res://scripts/cartes.gd")
const D_ORIGINE := 8
const MESURE_S := 3.0
## La charge : ce que coûtent un pas de physique et une image, comme dans le journal du
## 29 décembre.
const PAS_LOURD_US := 11000
const IMAGE_LOURDE_US := 40000


## Occupe le processeur, et compte.
class Charge extends Node:
	var par_pas := 0
	var par_image := 0
	var pas := 0
	var images := 0
	func _physics_process(_delta: float) -> void:
		pas += 1
		if par_pas > 0:
			OS.delay_usec(par_pas)
	func _process(_delta: float) -> void:
		images += 1
		if par_image > 0:
			OS.delay_usec(par_image)


var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	print("=== Limite de rattrapage ===")
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("[fluidite] "):
			_lignes.append(ligne))
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	var limite := int(Catalogue.reglage("physique_pas_par_image"))
	_verifier(limite == 4, "réglage de la carte d'essai : %d pas par image" % limite)
	Engine.max_fps = 60
	await _vitesse_normale()
	await _sous_la_charge(limite)
	Engine.max_fps = 0
	await _les_cartes(limite)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# {pas et images par seconde}, avec ou sans la limite.
func _mesurer(avec: bool, par_pas: int, par_image: int) -> Dictionary:
	var charge := Charge.new()
	charge.par_pas = par_pas
	charge.par_image = par_image
	root.add_child(charge)
	var noeud: Node = null
	if avec:
		noeud = Limite.new()
		root.add_child(noeud)
	for i in 10:
		await process_frame
	charge.pas = 0
	charge.images = 0
	var debut := Time.get_ticks_usec()
	while Time.get_ticks_usec() - debut < MESURE_S * 1000000.0:
		await process_frame
	var duree := (Time.get_ticks_usec() - debut) / 1000000.0
	var fait := {"pas": charge.pas / duree, "images": charge.images / duree}
	charge.free()
	if noeud != null:
		noeud.free()
	return fait


func _vitesse_normale() -> void:
	_lignes.clear()
	var sans := await _mesurer(false, 0, 0)
	var avec := await _mesurer(true, 0, 0)
	_verifier(absf(avec["pas"] - 60.0) < 2.0 and absf(avec["pas"] - sans["pas"]) < 2.0,
		"vitesse normale : %.1f pas par seconde avec la limite, %.1f sans (%.0f et %.0f images)" % [
			avec["pas"], sans["pas"], avec["images"], sans["images"]])
	_verifier(_lignes.is_empty(), "vitesse normale : rien au journal %s" % [_lignes])
	_verifier(Engine.max_physics_steps_per_frame == D_ORIGINE, "retirée, elle remet le réglage de Godot : %d" % Engine.max_physics_steps_per_frame)


func _sous_la_charge(limite: int) -> void:
	_lignes.clear()
	var sans := await _mesurer(false, PAS_LOURD_US, IMAGE_LOURDE_US)
	_verifier(_lignes.is_empty(), "système absent : rien au journal")
	var avec := await _mesurer(true, PAS_LOURD_US, IMAGE_LOURDE_US)
	print("        sous la charge : %.1f images par seconde avec la limite de %d, %.1f sans ; vitesse du jeu %.0f %% et %.0f %%" % [
		avec["images"], limite, sans["images"], avec["pas"] / 0.6, sans["pas"] / 0.6])
	_verifier(avec["images"] > sans["images"] * 1.25, "sous la charge : nettement plus d'images avec la limite")
	_verifier(_lignes.size() >= 1 and _lignes.size() <= int(MESURE_S) + 2, "au journal, une ligne par seconde au plus : %s" % [_lignes])


func _les_cartes(limite: int) -> void:
	for carte: String in ["jeu", "jeanzantest", "essai"]:
		var voulu := limite if carte == "essai" else D_ORIGINE
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		change_scene_to_file(Cartes.CARTES[carte]["scene"])
		while current_scene == null or current_scene.scene_file_path != Cartes.CARTES[carte]["scene"]:
			await process_frame
		for i in 10:
			await process_frame
		_verifier(Engine.max_physics_steps_per_frame == voulu, "carte « %s » : %d pas par image au plus" % [
			carte, Engine.max_physics_steps_per_frame])
