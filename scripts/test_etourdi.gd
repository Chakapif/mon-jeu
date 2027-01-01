extends SceneTree
## =============================================================================
## test_etourdi.gd — Étourdissement visible, et jamais figé touche tenue
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_etourdi.gd
##
## Les touches sont de vrais évènements clavier : W reste enfoncée d'un bout à
## l'autre de chaque cas, sans jamais être relâchée puis rappuyée.

const Cartes := preload("res://scripts/cartes.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Terminal := preload("res://scripts/terminal_test.gd")
const MenuPause := preload("res://scripts/menu_pause.gd")
const PLACE := Vector3(-180.0, 60.0, -180.0)

var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _lecteur: AnimationPlayer
var _combat: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _w(appui: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_W
	e.pressed = appui
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Mètres parcourus à plat en une demi-seconde.
func _avance() -> float:
	var depart := _joueur.global_position
	await _images(30)
	var ecart := _joueur.global_position - depart
	return Vector2(ecart.x, ecart.z).length()


func _replacer() -> void:
	_joueur.global_position = PLACE + Vector3(0, 0.1, 0)
	_joueur.velocity = Vector3.ZERO
	await _images(20)


func _lancer() -> void:
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _images(60)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_scene = current_scene
	_joueur = _scene.find_child("Player", true, false)
	_lecteur = _joueur.get_node("AnimationPlayer")
	_combat = _joueur.get_node("CombatJoueur")
	# Une grande dalle loin de tout : rien ne gêne la marche ni n'attaque.
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(200, 1, 200)
	sol.add_child(forme)
	_scene.add_child(sol)
	sol.global_position = PLACE + Vector3(0, -0.5, 0)

	await _tester_etourdissement()
	await _tester_terminal()
	await _tester_menu()
	await _tester_mort()
	await _tester_sort()
	await _tester_carte()
	await _tester_vol()

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_etourdissement() -> void:
	await _replacer()
	_w(true)
	_verifier(await _avance() > 1.0, "W tenue : le héros marche")
	Etourdissement.appliquer(_joueur, 3.0)
	await _images(2)
	var etat := _joueur.get_node(Etourdissement.NOM)
	var depart := _joueur.global_position
	_verifier(_lecteur.current_animation == "etourdi/Death_A",
		"étourdi : il tombe (%s)" % _lecteur.current_animation)
	_verifier(etat.se_voit() and etat._calque.visible, "son signe et le temps affichés")
	var arbre := _joueur.get_node_or_null("ArbreAnimation") as AnimationTree
	var images := 2
	var releve_a := -1.0
	var animations := {}
	while Etourdissement.est_etourdi(_joueur) and images < 400:
		await _images(1)
		images += 1
		# L'arbre s'efface à l'image affichée, et Godot peut calculer 8 images de
		# physique entre deux : à la dixième, il y en a eu une.
		if images == 12:
			_verifier(arbre == null or not arbre.active, "l'arbre d'animation ne masque pas la chute")
		if Etourdissement.est_etourdi(_joueur):
			animations[String(_lecteur.current_animation)] = true
			if releve_a < 0.0 and _lecteur.current_animation == "etourdi/Lie_StandUp":
				releve_a = images / 60.0
	_verifier(absf(images / 60.0 - 3.0) < 0.1, "durée : %.2f s" % (images / 60.0))
	_verifier(releve_a > 1.5 and releve_a < 2.2, "il se relève à partir de %.2f s" % releve_a)
	_verifier(not animations.has("kaykit/Idle_A"), "jamais au repos pendant ce temps : %s" % [animations.keys()])
	var ecart := _joueur.global_position - depart
	_verifier(Vector2(ecart.x, ecart.z).length() < 0.05, "aucun déplacement pendant l'étourdissement")
	await _images(3)
	_verifier(not String(_lecteur.current_animation).begins_with("etourdi/"),
		"à la fin, l'animation normale revient (%s)" % _lecteur.current_animation)
	_verifier(not etat.se_voit() and not etat._calque.visible, "son signe et le temps disparus")
	_verifier(await _avance() > 1.0, "il repart sans relâcher W")
	_w(false)
	await _images(5)


func _tester_terminal() -> void:
	await _replacer()
	var trouves := root.get_children().filter(func(n): return n.get_script() == Terminal)
	if trouves.is_empty():
		_verifier(false, "terminal absent de la carte d'essai")
		return
	_w(true)
	await _images(5)
	trouves[0].ouvrir()
	await _images(10)
	trouves[0].fermer()
	await _images(5)
	_verifier(await _avance() > 1.0, "terminal refermé, W toujours tenue : il repart")
	_w(false)
	await _images(10)
	_verifier(await _avance() < 0.05, "W relâchée : il s'arrête")


func _tester_menu() -> void:
	await _replacer()
	var trouves := _scene.get_children().filter(func(n): return n.get_script() == MenuPause)
	if trouves.is_empty():
		_verifier(false, "menu de pause absent")
		return
	_w(true)
	await _images(5)
	trouves[0].ouvrir()
	await _images(10)
	trouves[0].fermer()
	await _images(5)
	_verifier(await _avance() > 1.0, "menu refermé, W toujours tenue : il repart")
	_w(false)
	await _images(10)


func _tester_mort() -> void:
	await _replacer()
	_w(true)
	await _images(5)
	Etourdissement.appliquer(_joueur, 3.0)
	await _images(20)
	_combat.tuer()
	await _images(10)
	_verifier(not Etourdissement.est_etourdi(_joueur), "la mort lève l'étourdissement")
	_verifier(_lecteur.current_animation == "mort_joueur/Death_A",
		"la chute de la mort n'est pas coupée (%s)" % _lecteur.current_animation)
	while _joueur.get_node("RetourAuSpawn").en_cours():
		await _images(1)
	_joueur.global_position = PLACE + Vector3(0, 0.1, 0)
	await _images(20)
	_verifier(_combat.est_vivant(), "il est réapparu")
	_verifier(await _avance() > 1.0, "après la mort, W toujours tenue : il repart")
	_w(false)
	await _images(10)


func _tester_sort() -> void:
	await _replacer()
	_w(true)
	_combat.lancer("boule_de_feu")
	await _images(90)
	_verifier(await _avance() > 1.0, "après un sort, W toujours tenue : il marche")
	_w(false)


func _tester_carte() -> void:
	await _replacer()
	_w(true)
	await _images(5)
	var carte := _scene.get_node("Carte")
	carte.basculer()
	await _images(10)
	carte.basculer()
	await _images(5)
	_verifier(await _avance() > 1.0, "carte refermée, W toujours tenue : il marche")
	_w(false)
	await _images(10)


func _tester_vol() -> void:
	await _replacer()
	_w(true)
	var vol := _joueur.get_node("VolPlane")
	vol.decoller()
	var images := 0
	await _images(5)
	while vol.actif() and images < 3600:
		await _images(1)
		images += 1
	await _images(60)
	_verifier(not vol.actif() and _joueur.is_on_floor(), "retombé au sol (%.1f s de vol)" % (images / 60.0))
	# Le plané peut finir contre un obstacle : on le ramène au dégagé, W tenue.
	_joueur.global_position = PLACE + Vector3(0, 0.1, 0)
	await _images(10)
	_verifier(await _avance() > 1.0, "retour au sol, W toujours tenue : il marche")
	_w(false)
