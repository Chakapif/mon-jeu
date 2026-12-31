extends SceneTree
## La musique d'exploration provisoire (sons_provisoires.json, « morceaux ») : un morceau,
## un silence (« musique_silence_s » de sons.json, l'ambiance seule), puis un autre morceau ;
## jamais en boucle. L'ancienne, qui portait un coup aigu toutes les 1,2 s, reste dans le
## dépôt : elle revient là où les sons provisoires sont éteints.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_musique_en_morceaux.gd

const ANCIENNE := "res://assets/musiques/exploration/exploration_theme.ogg"

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print(("[OK] " if ok else "[ECHEC] ") + texte)
	if not ok:
		_echecs += 1


func _attendre_ms(ms: int) -> void:
	var fin := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < fin:
		await process_frame


func _journal(debut: String) -> Array[String]:
	return _lignes.filter(func(l: String) -> bool: return l.begins_with(debut))


func _lancer() -> void:
	var sons: Node = root.get_node("Sons")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	# Sans héros, sons_jeu.gd tairait la musique : on la règle ici, à la main.
	sons.get_node("Jeu").process_mode = Node.PROCESS_MODE_DISABLED
	var bornes: Array = sons.reglages.get("musique_silence_s", [])
	_verifier(bornes.size() == 2 and float(bornes[0]) >= 60.0 and float(bornes[1]) <= 180.0, "une à trois minutes de silence %s" % [bornes])
	Catalogue.choisir_reglages("essai")
	await _attendre_ms(200)
	var fiche: Dictionary = sons.evenements["musique_exploration"]
	_verifier(fiche.get("provisoire", false) and fiche.get("morceaux", false) and fiche.get("remplace", false)
		and not ANCIENNE in fiche.get("fichiers", []), "sur la carte d'essai, la musique provisoire, en morceaux")
	sons.reglages["musique_silence_s"] = [1.0, 1.5]
	sons.regler_boucle("musique_exploration", 1.0)
	await _attendre_ms(400)
	var lecteur: AudioStreamPlayer = sons.lecteur_boucle("musique_exploration")
	_verifier(lecteur != null and lecteur.playing and lecteur.stream.resource_path in fiche["fichiers"], "un morceau joue")
	if lecteur == null:
		_fin()
		return
	_verifier(not lecteur.stream.loop, "sans boucle")
	var premier: String = lecteur.stream.resource_path
	var son_id := lecteur.get_instance_id()
	_verifier(not _journal("[sons] musique musique_exploration : un morceau, ").is_empty(), "au journal : le morceau %s" % [_journal("[sons] musique")])
	# La fin du morceau : le silence, l'ambiance seule.
	lecteur.seek(lecteur.stream.get_length() - 0.2)
	await _attendre_ms(600)
	_verifier(not lecteur.playing, "le morceau fini, elle se tait")
	_verifier(not _journal("[sons] musique musique_exploration : se tait ").is_empty(), "au journal : le silence")
	await _attendre_ms(500)
	_verifier(not lecteur.playing, "toujours rien pendant le silence")
	await _attendre_ms(1500)
	_verifier(lecteur.playing and lecteur.stream.resource_path in fiche["fichiers"] and lecteur.stream.resource_path != premier,
		"puis un autre morceau (%s, puis %s)" % [premier.get_file(), lecteur.stream.resource_path.get_file()])
	premier = lecteur.stream.resource_path
	# Ailleurs, sans les sons provisoires, l'ancienne revient, en boucle.
	Catalogue.choisir_reglages("essai+jeanzantest")
	await _attendre_ms(400)
	var ancienne: AudioStreamPlayer = sons.lecteur_boucle("musique_exploration")
	_verifier(ancienne != null and ancienne.get_instance_id() != son_id and ancienne.stream.resource_name == ANCIENNE and ancienne.stream.loop,
		"sans les sons provisoires, l'ancienne revient %s" % [ancienne.stream.resource_name if ancienne != null else "rien"])
	sons.regler_boucle("musique_exploration", 0.0)
	_fin()


func _fin() -> void:
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
