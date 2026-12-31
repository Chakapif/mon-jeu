extends SceneTree
## =============================================================================
## test_clic_des_etais.gd — Le clic droit pris par un étai ne vise personne
## =============================================================================
##   godot --headless --path . -s res://scripts/test_clic_des_etais.gd
## La vraie carte du grand siège, au moment du bélier, tous ses systèmes. Le héros derrière la
## grande porte, un ennemi juste à côté de l'étai à l'écran. Le clic passe par le vrai chemin
## (souris, dialogue.gd, butin_joueur.gd, ciblage.gd) : l'étai se pose, personne n'est visé,
## et « Trop loin » ne s'affiche pas, même en recliquant pendant qu'il le pose ou quand la porte a
## tous ses étais : la ligne près du héros (refus.gd) dit qu'il n'y a rien à faire pour l'instant.
## Trop loin pour de vrai, il le dit encore.
## Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Nuit := preload("res://scripts/grand_siege/nuit.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Refus := preload("res://scripts/refus.gd")

var _echecs := 0
var _scene: Node
var _nuit: Node3D
var _heros: CharacterBody3D
var _camera: Camera3D
var _point := Vector2.ZERO
var _lignes: Array[String] = []


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


func _images(n := 4) -> void:
	for i in n:
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()


func _souris(evenement: InputEventMouse) -> void:
	evenement.position = _point
	evenement.global_position = _point
	root.push_input(evenement, true)


func _clic_droit() -> void:
	for appui: bool in [true, false]:
		var bouton := InputEventMouseButton.new()
		bouton.button_index = MOUSE_BUTTON_RIGHT
		bouton.pressed = appui
		_souris(bouton)
		await process_frame
	await _images()


## Ce qui s'affiche en ce moment : les lignes du butin et le message du cadre de cible.
func _messages() -> Array[String]:
	var dits: Array[String] = []
	for ligne: Label in _scene.get_node("ButinJoueur")._messages.get_children():
		if not ligne.is_queued_for_deletion():
			dits.append(ligne.text)
	var cadre = _heros.get_node("Ciblage")._cadre
	if cadre.etiquette_message.visible:
		dits.append(cadre.etiquette_message.text)
	return dits


func _effacer() -> void:
	for ligne in _scene.get_node("ButinJoueur")._messages.get_children():
		ligne.free()
	_heros.get_node("Ciblage")._cadre.etiquette_message.visible = false
	_heros.get_node("Ciblage").perdre()


func _tout() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	Nuit.sans_perte = true
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 60 * 60:
		await physics_frame
		if current_scene != null and current_scene.is_node_ready() and current_scene.get("nuit") != null:
			break
	_scene = current_scene
	_nuit = _scene.nuit
	_heros = _scene.get_node("Player")
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	_nuit.aller_au_moment(PackedStringArray(["belier"]))
	for i in 60 * 30:
		await _images(1)
		if _nuit.belier.brute != null:
			break
	_nuit.belier.set_physics_process(false)  # il ne frappe plus : la porte reste comme elle est
	_nuit.set_physics_process(false)         # l'heure est arrêtée, personne n'arrive
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var porte: Node3D = _nuit.porte
	_verifier(_nuit.belier_la() and porte.etais == 0, "le bélier est à la porte, aucun étai")
	_heros.set_physics_process(false)
	_heros.global_position = Vector3(12.3, 0.1, -1.6)
	# Un ennemi juste à côté de l'étai, à l'écran : le clic l'aurait visé.
	var voisin: CharacterBody3D = _nuit.creer("squelette_guerrier", Vector3(12.5, 0.1, -3.6), "essai")
	await _images(2)
	voisin.process_mode = Node.PROCESS_MODE_DISABLED
	_camera = Camera3D.new()
	_scene.add_child(_camera)
	_camera.global_position = Vector3(12.0, 2.6, 5.5)
	_camera.look_at(Vector3(12.0, 1.2, -2.95))
	_camera.make_current()
	_point = _camera.unproject_position(Vector3(12.0, 1.2, -2.95))
	await _images()
	var zone: Area3D = porte.find_children("ZoneACliquer", "", true, false)[0]
	var ciblage: Node = _heros.get_node("Ciblage")
	_verifier(ToucheFouiller.prend_le_clic(_scene, _point) == zone, "le clic tombe sur l'étai, assez près")
	_verifier(ciblage.ennemi_sous(_point) == voisin, "l'ennemi est juste à côté, à l'écran : il aurait été visé")
	_effacer()
	print("-- Le premier clic : l'étai --")
	await _clic_droit()
	_verifier(_nuit.effort.occupe() and _nuit.effort.quoi == "remettre un étai", "il commence à poser l'étai")
	_verifier(ciblage.cible_actuelle() == null, "personne n'est visé")
	_verifier(_messages().is_empty(), "aucun message : %s" % ", ".join(_messages()))
	print("-- Il reclique pendant qu'il le pose --")
	for i in 5:
		await _clic_droit()
	_verifier(ciblage.cible_actuelle() == null, "toujours personne de visé")
	_verifier(not Refus.texte(_heros).begins_with("Trop loin"), "près du héros, pas « Trop loin » : « %s »" % Refus.texte(_heros))
	_verifier(_messages().is_empty(), "ni « Trop loin » ni aucun refus : %s" % ", ".join(_messages()))
	await _images(60 * 4)
	_verifier(porte.etais == 1, "l'étai est posé : %d" % porte.etais)
	print("-- Jusqu'au dernier étai, puis encore --")
	for i in 2:
		await _clic_droit()
		await _images(60 * 4)
	_verifier(porte.etais == int(_nuit.reglages["porte"]["etais_max"]), "la porte a tous ses étais : %d" % porte.etais)
	for i in 3:
		await _clic_droit()
	_verifier(ciblage.cible_actuelle() == null and _messages().is_empty(), "plus rien à y faire : ni cible ni message (%s)" % ", ".join(_messages()))
	print("-- Trop loin pour de vrai --")
	_heros.global_position = Vector3(12.3, 0.1, 4.0)
	await _images()
	_verifier(ToucheFouiller.prend_le_clic(_scene, _point) == null, "à %.1f m, l'étai ne prend plus le clic" % _heros.global_position.distance_to(zone.global_position))
	var pris := _lignes.filter(func(l: String) -> bool: return "aucun ennemi visé" in l).size()
	var traces := _lignes.filter(func(l: String) -> bool: return "[clic_droit]" in l and "rien à faire ici" in l).size()
	_verifier(pris >= 9, "au journal, chaque clic pris par l'étai : %d ligne(s)" % pris)
	_verifier(traces >= 5, "et chaque clic sans effet, avec sa raison : %d ligne(s)" % traces)
	for l in _lignes:
		if "[clic_droit]" in l or "[cible]" in l or "étai" in l:
			print("   " + l)
	print("CLIC DES ÉTAIS : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)
