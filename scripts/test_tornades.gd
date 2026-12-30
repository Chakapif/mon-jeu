extends SceneTree
## =============================================================================
## test_tornades.gd — Les tornades du duel contre Vorndrak (tornades.gd, tornade.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tornades.gd
##   … -- duree=600        le temps simulé pour la portée (300 s sinon)
##
## Sans la carte : un sol plat, un héros réduit à ce que la tornade lit de lui. Le combat
## entier, au pilote, se joue dans test_duel_dragons.gd.

const Tornades := preload("res://scripts/duel_dragons/tornades.gd")
const Tornade := preload("res://scripts/duel_dragons/tornade.gd")
const PAS := 1.0 / 60.0

var _nb := 0
var _echecs := 0
var _journal: Array[String] = []
var _duree := 300.0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tornades contre Vorndrak ===")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("duree="):
			_duree = float(argument.trim_prefix("duree="))
	await _toujours_a_portee()
	await _aspire_et_relache()
	_reglages_de_la_carte()
	print("=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 or _nb == 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	_nb += 1
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _poser(qui: Array) -> Node3D:
	var tornades := Tornades.new()
	tornades.hasard.seed = 7
	root.add_child(tornades)
	tornades.preparer(func(_p: Vector3) -> float: return 0.0, qui, func(m: String) -> void: _journal.append(m))
	tornades.commencer()
	return tornades


# D'où qu'on soit dans le disque du combat, à « garantie_m » du sol, une tornade vive est à
# portée de vol plané : pendant tout le combat, même quand Vorndrak en éteint.
func _toujours_a_portee() -> void:
	_journal.clear()
	var tornades := _poser([])
	var r: Dictionary = tornades.reglages
	var centre := Vector3(float(r["centre"][0]), 0.0, float(r["centre"][2]))
	var rayon := float(r["rayon_zone_m"])
	var points: Array[Vector3] = []
	for x in range(-8, 9):
		for z in range(-8, 9):
			var p := Vector3(x * rayon / 8.0, 0.0, z * rayon / 8.0)
			if p.length() <= rayon:
				points.append(centre + p + Vector3.UP * float(r["garantie_m"]))
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 3
	var pire := INF
	var trous := 0
	var eteintes_par_lui := 0
	var moins := 99
	var images := int(_duree / PAS)
	for i in images:
		await physics_frame
		# Vorndrak passe sans cesse au travers de l'une d'elles, au hasard.
		if i % 30 == 0 and not tornades.vives().is_empty():
			var cible: Node3D = tornades.vives()[hasard.randi_range(0, tornades.vives().size() - 1)]
			eteintes_par_lui += int(tornades.vorndrak_passe(cible.pied() + Vector3.UP * 30.0))
		moins = mini(moins, tornades.vives().size())
		if i % 30 == 0:
			for p: Vector3 in points:
				if not tornades.a_portee(p):
					trous += 1
					pire = minf(pire, p.y)
	var nees := _journal.filter(func(m: String) -> bool: return " née " in m).size()
	var eteintes := _journal.filter(func(m: String) -> bool: return "éteinte" in m).size()
	var annoncees := _journal.filter(func(m: String) -> bool: return "le vent se lève" in m).size()
	print("     %.0f s : %d nées, %d éteintes dont %d par Vorndrak, %d annonces, jamais moins de %d vives" % [
		_duree, nees, eteintes, eteintes_par_lui, annoncees, moins])
	_verifier(trous == 0, "toujours une tornade à portée de vol plané, de %d points, à %.0f m du sol (%d manques)" % [
		points.size(), float(r["garantie_m"]), trous])
	_verifier(moins >= int(r["nombre"]) - 1 and moins >= 3, "jamais deux éteintes à la fois : au moins %d vives" % moins)
	_verifier(eteintes_par_lui > 0 and eteintes > eteintes_par_lui, "Vorndrak en éteint (%d), le temps aussi (%d)" % [
		eteintes_par_lui, eteintes - eteintes_par_lui])
	_verifier(annoncees >= eteintes - 1 and nees >= eteintes, "chaque éteinte renaît, annoncée par le vent au sol (%d, %d)" % [annoncees, nees])
	var dans_le_disque := tornades.tornades.all(func(t: Node3D) -> bool:
		return Vector2(t.pied().x - centre.x, t.pied().z - centre.z).length() <= rayon)
	_verifier(dans_le_disque, "elles restent dans le disque du combat")
	tornades.arreter()
	tornades.queue_free()
	await _images(2)


# Un héros posé dans sa colonne monte en tournant, vite ; une touche de course tenue l'en
# fait sortir. Au journal : entrée, sortie, hauteur gagnée.
func _aspire_et_relache() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var tornades := _poser([heros])
	var tornade: Node3D = tornades.vives()[0]
	var r: Dictionary = tornades.reglages
	heros.global_position = tornade.pied() + Vector3(1.0, 0.5, 0.0)
	await _images(3)
	_verifier(tornade.porte(heros) and not heros.is_physics_processing(), "pris au pied, à pied")
	var depart := heros.global_position
	var tours := 0.0
	var avant := atan2(heros.global_position.x - tornade.pied().x, heros.global_position.z - tornade.pied().z)
	for i in 120:
		await physics_frame
		var angle := atan2(heros.global_position.x - tornade.pied().x, heros.global_position.z - tornade.pied().z)
		tours += absf(angle_difference(avant, angle)) / TAU
		avant = angle
	var montee: float = heros.global_position.y - depart.y
	_verifier(absf(montee - 2.0 * float(r["aspire_m_s"])) < 2.0 and tours > 0.6,
		"en 2 s : %.0f m de monté, %.1f tour(s)" % [montee, tours])
	heros.set_meta("direction", Vector3.RIGHT)
	var sorti := -1.0
	for i in 180:
		await physics_frame
		if not tornade.porte(heros):
			sorti = i * PAS
			break
	_verifier(sorti > 0.0 and sorti < 1.5 and heros.is_physics_processing(), "une touche tenue, il sort en %.1f s, rendu à lui-même" % sorti)
	_verifier(_journal.any(func(m: String) -> bool: return m.begins_with("entrée dans la tornade"))
		and _journal.any(func(m: String) -> bool: return m.begins_with("sortie de la tornade") and "m gagnés" in m),
		"au journal : entrée et sortie, hauteur gagnée")
	# Tout de suite, la même ne le reprend pas.
	heros.set_meta("direction", Vector3.ZERO)
	heros.set_physics_process(true)
	heros.global_position = tornade.pied() + Vector3(0.5, 3.0, 0.0)
	await _images(3)
	_verifier(not tornade.porte(heros), "elle ne le reprend pas tout de suite")
	await _images(int(float(r["reprend_apres_s"]) / PAS) + 5)
	_verifier(tornade.porte(heros), "un peu plus tard, si")
	# Vorndrak ne l'éteint pas tant qu'elle porte quelqu'un.
	_verifier(not tornades.vorndrak_passe(heros.global_position), "Vorndrak n'éteint pas celle qui porte le héros")
	heros.set_meta("direction", Vector3.RIGHT)
	await _images(120)
	# Éteinte, elle rend ceux qu'elle portait.
	heros.set_meta("direction", Vector3.ZERO)
	heros.global_position = tornade.pied() + Vector3(0.5, 3.0, 0.0)
	await _images(int(float(r["reprend_apres_s"]) / PAS) + 5)
	var portait: bool = tornade.porte(heros)
	tornade.eteindre("test")
	_verifier(portait and not tornade.porte(heros) and heros.is_physics_processing(), "éteinte, elle le lâche")
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


# Ce que la tornade lit d'un héros : sa position, sa physique, la direction qu'il tient.
func _heros() -> CharacterBody3D:
	var script := GDScript.new()
	script.source_code = """extends CharacterBody3D
var cap := 0.0
func _physics_process(_delta: float) -> void:
	pass
func direction_demandee() -> Vector3:
	return get_meta("direction", Vector3.ZERO)
"""
	script.reload()
	var heros := CharacterBody3D.new()
	heros.set_script(script)
	heros.name = "Heros"
	return heros


# Seule la carte d'essai les a.
func _reglages_de_la_carte() -> void:
	for couches: String in ["", "essai"]:
		Catalogue.choisir_reglages(couches)
		_verifier(Tornades.actif() == (couches == "essai"), "réglages « %s » : tornades %s" % [couches,
			"allumées" if couches == "essai" else "éteintes"])
