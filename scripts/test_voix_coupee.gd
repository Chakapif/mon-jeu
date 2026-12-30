extends SceneTree
## La voix reste calée sur les phrases malgré le passage sauté. En temps réel
## (pas de --fixed-fps) :
## godot --headless --path . -s res://scripts/test_voix_coupee.gd
##
## Sur une machine chargée, le son prend du retard sur la scène, et le jeu n'y est pour
## rien : la voix est comparée à un son témoin, qui prend le même retard qu'elle.

const ECART_MAX := 0.1  # s, entre la voix et son témoin partis dans la même image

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
	var coupe: Dictionary = ev._coupe_de_la_voix(flux)
	_verifier(not coupe.is_empty(), "le son long (%.1f s) est coupé" % flux.get_length())
	if coupe.is_empty():
		quit(1)
		return
	var court := AudioStreamWAV.new()
	court.mix_rate = 8000
	court.data.resize(8000 * 25)
	_verifier(ev._coupe_de_la_voix(court).is_empty(), "un son déjà court se lit d'un trait")
	var reprise: float = coupe["a_s"] - coupe["fondu_s"] / 2.0
	# L'image en cours compte aussi pour l'animation qui fait la coupe.
	var horloge := [root.get_process_delta_time()]
	process_frame.connect(func(): horloge[0] += root.get_process_delta_time())
	ev._jouer_la_voix()
	var temoin := _temoin(flux, 0.0)
	# [instant de la scène, endroit du son qu'on doit entendre]
	for point in [[2.0, 2.0], [8.0, 8.0], [14.5, 23.0], [20.5, 29.0]]:
		if point[0] > reprise and horloge[0] < reprise:
			while horloge[0] < reprise:
				await process_frame
			# La voix reprend dans cette image : un nouveau témoin part avec elle, d'où
			# elle doit reprendre pour que cette phrase tombe juste.
			temoin.queue_free()
			temoin = _temoin(flux, reprise + point[1] - point[0])
		while horloge[0] < point[0]:
			await process_frame
		var lecteurs := ev.get_children().filter(func(n): return n is AudioStreamPlayer and n.playing)
		var ecart: float = lecteurs[-1].get_playback_position() - temoin.get_playback_position() \
				if not lecteurs.is_empty() else INF
		_verifier(absf(ecart) <= ECART_MAX, "à %.1f s de la scène, la voix est à %.2f s de son témoin (retard du son sur la scène : %.2f s)" % [
				point[0], ecart, point[1] - temoin.get_playback_position()])
		_verifier(lecteurs.size() == 1, "un seul lecteur à %.1f s" % point[0])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


## Le même son, muet, lu d'un trait à partir de [param debut] : il subit les mêmes retards.
func _temoin(flux: AudioStream, debut: float) -> AudioStreamPlayer:
	var lecteur := AudioStreamPlayer.new()
	lecteur.stream = flux
	lecteur.volume_db = -80.0
	root.add_child(lecteur)
	lecteur.play(debut)
	return lecteur
