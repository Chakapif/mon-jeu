extends SceneTree
## =============================================================================
## test_premiers_pas_panneau.gd — Une partie neuve montre ses Premiers pas, sans « À tester »
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_premiers_pas_panneau.gd

const PremiersPas := preload("res://scripts/premiers_pas.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Panneau := preload("res://scripts/premiers_pas_panneau.gd")
const Liste := preload("res://scripts/liste_a_tester.gd")
const NomsDeTouches := preload("res://scripts/noms_de_touches.gd")

var _echecs := 0
var _journal: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _a_note(morceau: String) -> bool:
	return _journal.any(func(l: String) -> bool: return l.contains(morceau))


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 1200:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	for i in 5:
		await process_frame


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _journal.append(l))
	DirAccess.remove_absolute(Liste.ETAT_PREMIERS_PAS)
	_verifier(not Panneau.voulu("essai", 2), "un héros qui a déjà joué (niveau 2) ne les voit pas")
	_verifier(not Panneau.voulu("jeu", 1), "la carte de jeu n'en a pas : rien n'y change")
	await _ouvrir("essai")
	var panneau := current_scene.get_node_or_null("PremiersPasPanneau")
	var a_tester := current_scene.get_node_or_null("Essais/PanneauEssais") as CanvasLayer
	_verifier(panneau != null and _a_note("[premiers_pas] à l'écran : "), "partie neuve sur la carte d'essai : les Premiers pas s'ouvrent seuls, et le journal le dit")
	_verifier(a_tester == null or not a_tester.visible, "le panneau « À tester » n'est pas à l'écran pendant ce temps")
	if panneau == null:
		_finir()
		return
	var premiere := panneau.find_child("pas_bouger", true, false) as Label
	var touche := NomsDeTouches.des_actions(["avancer"])
	_verifier(premiere != null and premiere.text.contains("Marche : " + touche) and not premiere.text.contains("{"),
		"la première ligne dit la vraie touche (%s)" % (premiere.text if premiere != null else "absente"))
	# Un héros neuf a ses sorts de départ : aucune touche inconnue. Sans le sort sur la barre, la
	# ligne dit quoi faire.
	var inconnues: Array = panneau.liste.lignes.filter(func(l: Dictionary) -> bool: return "?" in l["texte"]).map(func(l: Dictionary) -> String: return l["texte"])
	_verifier(inconnues.is_empty(), "partie neuve : chaque ligne nomme sa touche %s" % [inconnues])
	for carte: String in ["essai", "grand_siege"]:
		var sans: Array = PremiersPas.lignes_de(carte).map(func(l: Dictionary) -> String: return PremiersPas.texte_de(l, []))
		_verifier(sans.all(func(x: String) -> bool: return not "?" in x and not "{" in x), "%s, barre vide : ni « ? » ni accolade %s" % [carte, sans])
	# Le joueur change sa touche : la ligne suit.
	InputMap.action_erase_events("avancer")
	var nouvelle := InputEventKey.new()
	nouvelle.physical_keycode = KEY_UP
	InputMap.action_add_event("avancer", nouvelle)
	for i in 150:
		await process_frame
	premiere = panneau.find_child("pas_bouger", true, false) as Label
	var voulue := NomsDeTouches.lettre(KEY_UP)
	_verifier(premiere != null and premiere.text.contains("Marche : " + voulue), "touche changée : la ligne dit %s (%s)" % [voulue, premiere.text if premiere != null else "absente"])
	_verifier(_a_note("récrite avec les touches du joueur"), "la ligne récrite est au journal")
	var plus_tard := panneau.find_child("PlusTard", true, false) as Button
	plus_tard.pressed.emit()
	await process_frame
	await process_frame
	_verifier(not is_instance_valid(panneau) and _a_note("bouton « Plus tard »"), "« Plus tard » les cache, et le journal le dit")
	_verifier(a_tester == null or a_tester.visible, "le panneau « À tester » revient")
	_finir()


func _finir() -> void:
	DirAccess.remove_absolute(Liste.ETAT_PREMIERS_PAS)
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)
