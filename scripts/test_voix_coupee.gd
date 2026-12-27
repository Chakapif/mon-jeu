extends SceneTree
## La voix reste calée sur les phrases malgré le passage sauté. En temps réel
## (pas de --fixed-fps) :
## godot --headless --path . -s res://scripts/test_voix_coupee.gd

var _echecs := 0


func _init() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[OK] " if vrai else "[ECHEC] ", quoi)
	if not vrai:
		_echecs += 1


func _tout() -> void:
	var carte: Node = load("res://scenes/essai.tscn").instantiate()
	root.add_child(carte)
	for i in 30:
		await process_frame
	var ev: Node = carte.find_child("EvenementManche", true, false)
	var flux: AudioStream = ev._voix_de_la_scene()
	if flux == null:
		print("pas de son dans ce dépôt : rien à vérifier")
		quit(0)
		return
	_verifier(not ev._coupe_de_la_voix(flux).is_empty(), "le son long (%.1f s) est coupé" % flux.get_length())
	var court := AudioStreamWAV.new()
	court.mix_rate = 8000
	court.data.resize(8000 * 25)
	_verifier(ev._coupe_de_la_voix(court).is_empty(), "un son déjà court se lit d'un trait")
	var horloge := [0.0]
	ev._jouer_la_voix()
	process_frame.connect(func(): horloge[0] += root.get_process_delta_time())
	# [instant de la scène, endroit du son qu'on doit entendre]
	for point in [[2.0, 2.0], [8.0, 8.0], [14.5, 23.0], [20.5, 29.0]]:
		while horloge[0] < point[0]:
			await process_frame
		var lecteurs := ev.get_children().filter(func(n): return n is AudioStreamPlayer and n.playing)
		var ou: float = lecteurs[-1].get_playback_position() + AudioServer.get_time_since_last_mix() \
				if not lecteurs.is_empty() else -1.0
		# Sans carte son, Godot lit un peu trop lentement : 1 à 2 %, même pour un son
		# seul dans une scène vide, soit 0,1 s par passage de 6 s.
		_verifier(absf(ou - point[1]) <= 0.2, "à %.1f s de la scène, le son est à %.2f s (attendu %.1f)" % [point[0], ou, point[1]])
		_verifier(lecteurs.size() == 1, "un seul lecteur à %.1f s" % point[0])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
