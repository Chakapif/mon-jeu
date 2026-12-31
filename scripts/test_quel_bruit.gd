extends SceneTree
## « Quel est ce bruit ? » (fenetre_quel_bruit.gd, sons_qui_jouent.gd) : la liste de tout ce
## qui sonne, même hors de sons.gd ; « Couper » le fait taire et le note au journal (le son,
## son fichier, qui le jouait), même après une pause ; « Tout remettre » le rend. Et tout
## son en boucle, ou long, est noté au journal à son début et à sa fin.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_quel_bruit.gd

const Panneau := preload("res://scripts/panneau_essais.gd")
const FICHIER := "res://assets/sons/rpg/spell_01.ogg"

var _echecs := 0
var _lignes: Array[String] = []
var _sons: Node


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


func _journal(contient: String) -> Array[String]:
	return _lignes.filter(func(l: String) -> bool: return l.contains(contient))


func _lancer() -> void:
	_sons = root.get_node("Sons")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	Catalogue.choisir_reglages("essai")
	root.get_node("Sauvegarde").carte = "essai"  # le panneau « À tester » lit la carte ouverte
	var qui_joue: Node = _sons.get_node("QuiJoue")
	_verifier(qui_joue != null and qui_joue.process_mode == Node.PROCESS_MODE_ALWAYS, "sons.gd a son écoute, qui marche en pause")
	_sons.reglages["son_long_s"] = 1.0
	# Sans héros, sons_jeu.gd tairait la musique : on la règle ici, à la main.
	_sons.get_node("Jeu").process_mode = Node.PROCESS_MODE_DISABLED

	# Un bruit hors de sons.gd, en boucle, sur un nœud du décor.
	var decor := Node3D.new()
	decor.name = "Torche"
	root.add_child(decor)
	var inconnu := AudioStreamPlayer3D.new()
	inconnu.name = "BruitInconnu"
	var flux: AudioStream = load(FICHIER).duplicate()
	flux.loop = true
	flux.resource_name = FICHIER  # une copie perd son chemin : elle garde là son nom, comme dans sons.gd
	inconnu.stream = flux
	decor.add_child(inconnu)
	inconnu.play()
	_sons.regler_boucle("musique_exploration", 1.0)
	var theme: AudioStream = load("res://assets/musiques/exploration/exploration_theme.ogg")
	theme.loop = false  # long, sans boucle (la musique de sons.gd en a sa copie, qui boucle)
	_sons.evenements["essai_long"] = {"fichiers": ["res://assets/musiques/exploration/exploration_theme.ogg"], "volume_db": -30}
	var bref: AudioStream = load(FICHIER)
	bref.loop = true  # un bruitage dont le fichier bouclerait : il ne finirait jamais
	_sons.evenements["essai_boucle"] = {"fichiers": [FICHIER], "volume_db": -30}
	var lecteur_long: Node = _sons.jouer("essai_long")
	var lecteur_boucle: Node = _sons.jouer("essai_boucle")
	await _attendre_ms(1600)
	_verifier(lecteur_long != null and lecteur_boucle != null, "les deux bruitages partent")

	var liste: Array = qui_joue.lister()
	var noms := liste.map(func(d: Dictionary) -> String: return "%s (%s)" % [d["nom"], d["origine"]])
	print("  ce qui sonne : ", noms)
	var sien := liste.filter(func(d: Dictionary) -> bool: return d["noeud"] == inconnu)
	_verifier(sien.size() == 1 and sien[0]["origine"].begins_with("Torche/BruitInconnu") and sien[0]["fichier"] == "spell_01.ogg"
		and sien[0]["boucle"], "un lecteur hors de sons.gd est dans la liste, avec d'où il vient %s" % [sien])
	var musique := liste.filter(func(d: Dictionary) -> bool: return d["evenement"] == "musique_exploration")
	_verifier(musique.size() == 1 and musique[0]["nom"] == "la musique d'exploration" and "test_quel_bruit.gd" in musique[0]["origine"],
		"la musique, en clair, et qui l'a demandée %s" % [musique])
	# Les bruitages brefs de sons.gd, que debug_evenements.gd ne suit pas : un long, et un qui boucle.
	_verifier(not _journal("[sons] son qui dure : commence, essai long (exploration_theme.ogg), sons.gd (bruitage bref), plus de 1 s").is_empty(),
		"au journal : un bruitage bref qui dure %s" % [_journal("son qui dure")])
	_verifier(not _journal("[sons] son qui dure : commence, essai boucle (spell_01.ogg), sons.gd").is_empty()
		and _journal("[sons] son qui dure : commence, essai boucle")[0].contains("en boucle"), "au journal : un bruitage bref qui boucle")
	_verifier(_journal("son qui dure : commence, spell 01").is_empty() and _journal("son qui dure : commence, la musique").is_empty(),
		"les autres, debug_evenements.gd les note déjà : pas deux fois")

	# Le panneau « À tester » : le bouton ouvre la fenêtre, qui écrit la liste au journal.
	var panneau: CanvasLayer = Panneau.new()
	root.add_child(panneau)
	await process_frame
	_verifier(panneau.quel_bruit != null and panneau.quel_bruit.text == "Quel est ce bruit ?", "le panneau a son bouton")
	panneau.quel_bruit.pressed.emit()
	await process_frame
	var fenetre: CanvasLayer = panneau.fenetre_quel_bruit
	_verifier(fenetre != null and fenetre.est_ouverte() and fenetre.is_in_group(&"fenetres_ouvertes"), "le bouton l'ouvre")
	_verifier(not _journal("[sons] quel est ce bruit ? ").is_empty() and _journal("[sons] quel est ce bruit ? ")[0].contains("spell 01"),
		"l'ouverture écrit la liste au journal %s" % [_journal("quel est ce bruit")])
	var rangees: Array = fenetre.lignes.get_children()
	_verifier(rangees.size() >= 3 and rangees.all(func(r: Node) -> bool: return r.has_node("Couper")), "une ligne par son, chacune son bouton « Couper » (%d)" % rangees.size())

	# Couper, par le bouton de sa ligne.
	var la_sienne: Array = rangees.filter(func(r: Node) -> bool: return r.get_node("Texte").text.begins_with("Spell 01"))
	_verifier(la_sienne.size() == 1, "sa ligne : %s" % [rangees.map(func(r: Node) -> String: return r.get_node("Texte").text.get_slice("\n", 0))])
	if la_sienne.size() == 1:
		la_sienne[0].get_node("Couper").pressed.emit()
	_verifier(inconnu.stream_paused and qui_joue.est_coupe(inconnu), "coupé")
	_verifier(not _journal("[sons] coupé au bouton : spell 01, fichier spell_01.ogg, joué par Torche/BruitInconnu").is_empty(),
		"au journal : le son, son fichier, qui le jouait %s" % [_journal("coupé")])
	# La musique de sons.gd, coupée, ne repart pas d'elle-même.
	qui_joue.couper(_sons.lecteur_boucle("musique_exploration"))
	await _attendre_ms(700)
	_verifier(_sons.lecteur_boucle("musique_exploration").stream_paused, "la musique coupée ne repart pas")
	# Une pause (le chat) ne les relance pas.
	paused = true
	await _attendre_ms(600)
	paused = false
	await _attendre_ms(700)
	_verifier(inconnu.stream_paused and _sons.lecteur_boucle("musique_exploration").stream_paused, "après une pause, ils restent coupés")
	_verifier(fenetre.lignes.get_children().any(func(r: Node) -> bool: return r.has_node("Remettre")), "sa ligne dit « Remettre »")

	fenetre.bouton_tout_remettre.pressed.emit()
	await _attendre_ms(300)
	_verifier(not inconnu.stream_paused and not _sons.lecteur_boucle("musique_exploration").stream_paused and not qui_joue.est_coupe(inconnu),
		"« Tout remettre » les rend")
	_verifier(not _journal("[sons] tout remettre : 2 son(s) coupé(s)").is_empty() and not _journal("[sons] remis : spell 01").is_empty(),
		"au journal : remis")

	# La fin d'un bruitage qui dure.
	lecteur_long.stop()
	lecteur_boucle.stop()
	bref.loop = false
	theme.loop = true
	await _attendre_ms(700)
	_verifier(not _journal("[sons] son qui dure : fini, essai long, après").is_empty() and not _journal("[sons] son qui dure : fini, essai boucle, après").is_empty(),
		"au journal : leur fin %s" % [_journal("son qui dure : fini")])
	decor.queue_free()
	fenetre.fermer()
	_verifier(not fenetre.est_ouverte() and not fenetre.is_in_group(&"fenetres_ouvertes"), "fermée")
	_sons.regler_boucle("musique_exploration", 0.0)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
