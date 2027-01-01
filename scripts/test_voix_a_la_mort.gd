extends SceneTree
## La voix de la scène s'éteint à la mort, à la remise à zéro et en quittant la
## carte, puis repart du début. En temps réel (pas de --fixed-fps) :
##   godot --headless --path . -s res://scripts/test_voix_a_la_mort.gd

var _echecs := 0
var _horloge := 0.0


func _init() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[OK] " if vrai else "[ECHEC] ", quoi)
	if not vrai:
		_echecs += 1


func _attendre(secondes: float) -> void:
	var fin := _horloge + secondes
	while _horloge < fin:
		await process_frame


func _lecteurs(ev: Node) -> Array:
	return ev.get_children().filter(func(n): return n is AudioStreamPlayer and n.playing)


func _effets() -> int:
	var nombre := 0
	for nom in ["Musique", "Bruitages", "Ambiance"]:
		var bus := AudioServer.get_bus_index(nom)
		if bus >= 0:
			nombre += AudioServer.get_bus_effect_count(bus)
	return nombre


func _tout() -> void:
	process_frame.connect(func(): _horloge += root.get_process_delta_time())
	var carte: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(carte)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _attendre(1.0)
	var ev: Node = carte.find_child("EvenementManche", true, false)
	if ev._voix_de_la_scene() == null:
		print("pas de son dans ce dépôt : rien à vérifier")
		quit(0)
		return
	var effets := _effets()
	var personnage = root.get_node("Joueur").personnage
	for instant in [3.0, 14.0, 22.0]:
		ev._jouer_la_voix()
		await _attendre(0.2)
		var debut := _lecteurs(ev)
		_verifier(debut.size() == 1 and debut[0].get_playback_position() < 0.6, "avant %.0f s : la voix part du début" % instant)
		await _attendre(instant - 0.2)
		_verifier(not _lecteurs(ev).is_empty(), "à %.0f s : la voix parle" % instant)
		personnage.invulnerable = false
		personnage.modifier_pv(-1000000)
		await _attendre(0.45)
		_verifier(_lecteurs(ev).is_empty(), "mort à %.0f s : la voix s'est tue" % instant)
		_verifier(_effets() == effets, "mort à %.0f s : le reste retrouve son volume" % instant)
		# La remise à neuf a lieu quand l'écran est noir (voir retour_au_spawn.gd).
		while get_first_node_in_group("retour_au_spawn").en_cours():
			await process_frame
		await _attendre(13.0 - instant if instant < 12.0 else 0.5)
		_verifier(_lecteurs(ev).is_empty(), "mort à %.0f s : rien ne repart tout seul" % instant)

	ev._jouer_la_voix()
	await _attendre(3.0)
	ev._commencer()
	await _attendre(0.45)
	_verifier(_lecteurs(ev).is_empty() and _effets() == effets, "remise à zéro : silence")
	ev._jouer_la_voix()
	await _attendre(1.0)
	carte.queue_free()
	await _attendre(0.3)
	_verifier(_effets() == effets, "carte quittée : plus de baisse")
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
