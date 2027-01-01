extends SceneTree
## Le bruit sans fin en arrivant chez Garm. Dix secondes vraies dans la cour, sans rien faire,
## avec une pause de trois secondes au milieu (l'arbre arrêté, comme le chat, une fenêtre ou
## le menu) : la liste, seconde par seconde, de tout ce qui sonne. Rien ne part plus d'une
## fois, sauf la musique et l'ambiance ; rien ne part pendant la pause ; le portail ne sonne
## qu'à son ouverture ; la forêt de la carte s'est tue, la cour a son vent.
## Puis chaque son qui revient avec un compte (sons.gd, repeter : le crépitement de la
## barrière) est mis en pause au milieu : il se tait, son temps compte en vrai, il finit à
## l'heure ; il s'arrête aussi quand la barrière s'ouvre, quand elle part, quand son lieu s'arrête.
##   godot --headless --audio-driver Dummy --path . -s res://scripts/test_bruit_chez_garm.gd

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const Barriere := preload("res://scripts/barriere_foudre.gd")
const COUR := "cour_de_garm"
const DUREE_S := 10.0
const PAUSE_DE := 4.0
const PAUSE_A := 7.0
## Ce qui a le droit de tourner : la musique et l'ambiance.
const BOUCLES_PERMISES := ["musique_exploration", "musique_combat", "ambiance_cour_de_garm"]

var _echecs := 0
var _lignes: Array[String] = []
var _sons: Node
var _partis: Array = []   # [ms, évènement, en pause]
var _monde: Node3D
var _heros: CharacterBody3D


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


func _jusqu_a(condition: Callable, limite_s: float) -> bool:
	var fin := Time.get_ticks_msec() + roundi(limite_s * 1000.0)
	while Time.get_ticks_msec() < fin:
		if condition.call():
			return true
		await process_frame
	return condition.call()


func _journal(debut: String) -> Array[String]:
	return _lignes.filter(func(l: String) -> bool: return l.begins_with(debut))


func _lancer() -> void:
	_sons = root.get_node("Sons")
	root.get_node("Debug").ligne_notee.connect(func(l: String) -> void: _lignes.append(l))
	_sons.joue.connect(func(evenement: String) -> void: _partis.append([Time.get_ticks_msec(), evenement, paused]))
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_monde = Node3D.new()
	root.add_child(_monde)
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(40.0, 2.0, 40.0)
	sol.position.y = -1.0
	sol.add_child(forme)
	_monde.add_child(sol)
	_heros = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_heros)
	_heros.global_position = Vector3(3.0, 0.2, 5.0)
	await _attendre_ms(1500)
	_verifier(_sons.lecteur_boucle("ambiance_foret") != null and _sons.lecteur_boucle("ambiance_foret").playing,
		"sur la carte, la forêt s'entend")
	await _chez_garm()
	await _barriere_en_pause()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# --- Dix secondes chez Garm --------------------------------------------------

func _chez_garm() -> void:
	print("\n-- Dix secondes chez Garm, une pause au milieu --")
	var passage := PassageMonde.de(_heros)
	_partis.clear()
	_lignes.clear()
	var depart := Time.get_ticks_msec()
	_verifier(passage.partir(_heros, COUR), "le héros part chez Garm")
	_verifier(await _jusqu_a(func() -> bool: return passage.nom == COUR and not passage._en_route, 10.0), "il arrive dans la cour")
	if passage.nom != COUR:
		return
	var arrivee := Time.get_ticks_msec()
	var par_seconde := []   # pour chaque seconde : {nom: true} de ce qui s'entend
	for i in roundi(DUREE_S):
		par_seconde.append({})
	while Time.get_ticks_msec() - arrivee < roundi(DUREE_S * 1000.0):
		var t := (Time.get_ticks_msec() - arrivee) / 1000.0
		paused = t >= PAUSE_DE and t < PAUSE_A
		var seconde := mini(floori(t), roundi(DUREE_S) - 1)
		for nom: String in _ce_qui_s_entend():
			par_seconde[seconde][nom] = true
		await process_frame
	paused = false

	print("  (0 s : l'arrivée dans la cour ; pause de %d s à %d s, en vrai)" % [PAUSE_DE, PAUSE_A])
	var avant := _partis.filter(func(p: Array) -> bool: return p[0] < arrivee)
	print("  pendant le voyage (%.1f s) : partis %s" % [(arrivee - depart) / 1000.0, _noms(avant)])
	for i in roundi(DUREE_S):
		var dedans := _partis.filter(func(p: Array) -> bool: return p[0] >= arrivee + i * 1000 and p[0] < arrivee + (i + 1) * 1000)
		print("  %2d-%2d s%s : partis %s ; s'entend : %s" % [i, i + 1, " (pause)" if i >= PAUSE_DE and i < PAUSE_A else "",
			_noms(dedans), ", ".join(PackedStringArray(par_seconde[i].keys())) if not par_seconde[i].is_empty() else "rien"])

	var fois := {}
	for p: Array in _partis:
		fois[p[1]] = fois.get(p[1], 0) + 1
	var de_trop := fois.keys().filter(func(e: String) -> bool: return fois[e] > 1 and e not in BOUCLES_PERMISES)
	_verifier(de_trop.is_empty(), "rien ne part plus d'une fois, sauf la musique et l'ambiance %s" % [
		de_trop.map(func(e: String) -> String: return "%s ×%d" % [e, fois[e]])])
	var en_pause := _partis.filter(func(p: Array) -> bool: return p[2])
	_verifier(en_pause.is_empty(), "rien ne part pendant la pause %s" % [_noms(en_pause)])
	_verifier(fois.get("portail_ouverture", 0) <= 1, "le portail : un son à son ouverture, au plus (%d)" % fois.get("portail_ouverture", 0))
	_verifier(not fois.has("portail_boucle"), "le portail ne crépite pas")
	var accroches := get_nodes_in_group(_sons.ATTACHES).filter(func(n: Node) -> bool: return n.playing and n.can_process())
	_verifier(accroches.is_empty(), "aucune boucle accrochée ne tourne %s" % [accroches.map(func(n: Node) -> String: return n.get_meta("evenement"))])
	_verifier(_sons.revenants().is_empty(), "aucun son ne revient de lui-même %s" % [_sons.revenants()])
	_verifier(not _journal("[sons] ambiance du lieu : ambiance_cour_de_garm, le héros est dans « cour_de_garm »").is_empty(),
		"au journal : l'ambiance de la cour %s" % [_journal("[sons] ambiance du lieu")])
	var vent: AudioStreamPlayer = _sons.lecteur_boucle("ambiance_cour_de_garm")
	_verifier(vent != null and vent.playing, "la cour a son vent")
	_verifier(_sons._gains.get("ambiance_foret", 0.0) == 0.0, "la forêt de la carte s'est tue (gain %.2f)" % _sons._gains.get("ambiance_foret", 0.0))
	_verifier(_sons._cibles.get("ambiance_eau", 0.0) == 0.0, "l'eau de la carte aussi")
	_verifier(par_seconde[int(PAUSE_DE) + 1].keys().all(func(n: String) -> bool: return n.ends_with("(en pause, muet)")),
		"pendant la pause, tout se tait %s" % [par_seconde[int(PAUSE_DE) + 1].keys()])

	passage.revenir(_heros)
	_verifier(await _jusqu_a(func() -> bool: return not passage.ailleurs() and not passage._en_route, 10.0), "le héros rentre")
	_verifier(await _jusqu_a(func() -> bool: return _sons._gains.get("ambiance_cour_de_garm", 0.0) == 0.0, 4.0),
		"de retour, le vent de la cour se tait")
	_verifier(_sons._cibles.get("ambiance_foret", 0.0) == 1.0, "et la forêt revient")


# Ce qui s'entend à cet instant : les lecteurs qui jouent, et s'ils sont arrêtés par la pause.
func _ce_qui_s_entend() -> Array[String]:
	var noms: Array[String] = []
	for n: Node in root.find_children("*", "AudioStreamPlayer", true, false) \
			+ root.find_children("*", "AudioStreamPlayer3D", true, false) \
			+ root.find_children("*", "AudioStreamPlayer2D", true, false):
		if not n.playing or n.volume_db <= -60.0:
			continue
		noms.append(_nom(n) + ("" if n.can_process() else " (en pause, muet)"))
	return noms


func _nom(lecteur: Node) -> String:
	for evenement: String in _sons._boucles:
		if _sons._boucles[evenement] == lecteur:
			return evenement + " (boucle)"
	if lecteur.is_in_group(_sons.ATTACHES):
		return str(lecteur.get_meta("evenement")) + " (accroché)"
	if lecteur.has_meta("evenement"):
		return str(lecteur.get_meta("evenement"))
	var chemin := ""
	if lecteur.stream != null:
		chemin = lecteur.stream.resource_path if lecteur.stream.resource_path != "" else lecteur.stream.resource_name
	for evenement: String in _sons.evenements:
		if chemin in _sons.evenements[evenement].get("fichiers", []):
			return evenement
	return "%s (%s)" % [chemin.get_file(), lecteur.name]


func _noms(partis: Array) -> String:
	if partis.is_empty():
		return "rien"
	return ", ".join(PackedStringArray(partis.map(func(p: Array) -> String: return str(p[1]))))


# --- Le crépitement de la barrière, mis en pause au milieu -------------------

func _barriere_en_pause() -> void:
	print("\n-- La barrière fermée crépite quelques secondes vraies, pause comprise --")
	var duree_s := float(_sons.reglages.get("barriere_crepite_s", 4.0))
	var barriere := _barriere()
	_partis.clear()
	_lignes.clear()
	var debut := Time.get_ticks_msec()
	barriere.fermer()
	_verifier(not _journal("[sons] revient : barriere_boucle sur").is_empty(), "au journal : il revient %s" % [_journal("[sons] revient")])
	await _attendre_ms(roundi(duree_s * 250.0))
	var avant_pause := _crepitements().size()
	paused = true
	await _attendre_ms(roundi(duree_s * 500.0))
	var pendant := _crepitements().size() - avant_pause
	paused = false
	await _attendre_ms(roundi(duree_s * 750.0) + 500)
	var heures := _crepitements().map(func(p: Array) -> String: return "%.1f s" % ((p[0] - debut) / 1000.0))
	print("  crépitements à : ", ", ".join(PackedStringArray(heures)))
	_verifier(avant_pause >= 1, "il crépite avant la pause (%d)" % avant_pause)
	_verifier(pendant == 0, "rien pendant la pause (%d)" % pendant)
	_verifier(_crepitements().all(func(p: Array) -> bool: return p[0] - debut <= roundi(duree_s * 1000.0) + 100),
		"plus rien après %.1f s vraies, la pause comptée" % duree_s)
	_verifier(not _journal("[sons] ne revient plus : barriere_boucle, fini, après").is_empty(), "au journal : il a fini %s" % [_journal("[sons] ne revient plus")])
	_verifier(not _journal("[sons] ").filter(func(l: String) -> bool: return " s de pause : " in l and "barriere_boucle" in l).is_empty(),
		"au journal : la pause, et que son temps a compté")
	barriere.ouvrir(true)

	for comment: String in ["ouverte", "partie", "son lieu arrêté"]:
		barriere.fermer()
		await _attendre_ms(300)
		_partis.clear()
		match comment:
			"ouverte":
				barriere.ouvrir(true)
			"partie":
				barriere.queue_free()
			"son lieu arrêté":
				barriere.process_mode = Node.PROCESS_MODE_DISABLED
		await _attendre_ms(2000)
		_verifier(_crepitements().is_empty(), "la barrière %s : il ne crépite plus (%d)" % [comment, _crepitements().size()])
		if comment == "partie":
			_verifier(not _journal("[sons] ne revient plus : barriere_boucle, son porteur est parti").is_empty(), "au journal : son porteur est parti")
			barriere = _barriere()
		elif comment == "ouverte":
			_verifier(not _journal("[sons] ne revient plus : barriere_boucle, la barrière s'ouvre").is_empty(), "au journal : la barrière s'ouvre")
		else:
			_verifier(not _journal("[sons] se tait : barriere_boucle sur").is_empty(), "au journal : il se tait %s" % [_journal("[sons] se tait")])
	barriere.queue_free()


func _barriere() -> Node3D:
	var barriere: Node3D = Barriere.new()
	barriere.position = Vector3(0.0, 0.0, -6.0)
	_monde.add_child(barriere)
	return barriere


func _crepitements() -> Array:
	return _partis.filter(func(p: Array) -> bool: return p[1] == "barriere_boucle")
