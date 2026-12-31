extends SceneTree
## =============================================================================
## test_tornades.gd — Les tornades du duel contre Vorndrak (tornades.gd, tornade.gd)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_tornades.gd
##   … -- duree=600        le temps simulé pour la portée (300 s sinon)
##
## Sans la carte : un sol plat, un héros réduit à ce que la tornade et le souffle chaud lisent
## de lui (planant ou non, blessé, relancé). Le combat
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
	await _a_pied_jete()
	await _jamais_dans_un_mur()
	await _souffles_chauds()
	await _voile_en_tombant()
	await _ce_qu_on_voit()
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


func _poser(qui: Array, sec := Callable()) -> Node3D:
	var tornades := Tornades.new()
	tornades.hasard.seed = 7
	root.add_child(tornades)
	tornades.preparer(func(_p: Vector3) -> float: return 0.0, qui, func(m: String) -> void: _journal.append(m), sec)
	tornades.commencer()
	await _images(2)  # nées d'emblée, vives à l'image suivante
	return tornades


# D'où qu'on soit dans le disque du combat, à « garantie_m » du sol, une tornade vive est à
# portée de vol plané : pendant tout le combat, même quand Vorndrak en éteint.
func _toujours_a_portee() -> void:
	_journal.clear()
	var tornades: Node3D = await _poser([])
	var r: Dictionary = tornades.reglages
	var centre := Vector3(float(r["centre"][0]), 0.0, float(r["centre"][2]))
	var rayon := float(r["rayon_zone_m"])
	var points: Array[Vector3] = []
	for x in range(-8, 9):
		for z in range(-8, 9):
			var p := Vector3(x * rayon / 8.0, 0.0, z * rayon / 8.0)
			if p.length() <= rayon:
				points.append(centre + p + Vector3.UP * float(r["garantie_m"]))
	# Relancé par un souffle chaud, en haut de son bond : une tornade à portée aussi.
	var bond := float(r["souffles"]["elan"]["hauteur_saut"])
	for souffle: Node3D in tornades.souffles:
		points.append(souffle.pied() + Vector3.UP * bond * 0.9)
	_verifier(tornades.souffles.size() == int(r["souffles"]["nombre"]), "%d souffles chauds autour du lac" % tornades.souffles.size())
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
	_verifier(trous == 0, "toujours une tornade à portée de vol plané, de %d points, à %.0f m du sol, et du haut des souffles chauds (%d manques)" % [
		points.size(), float(r["garantie_m"]), trous])
	_verifier(moins >= int(r["nombre"]) - 1 and moins >= 3, "jamais deux éteintes à la fois : au moins %d vives" % moins)
	_verifier(eteintes_par_lui > 0 and eteintes > eteintes_par_lui, "Vorndrak en éteint (%d), le temps aussi (%d)" % [
		eteintes_par_lui, eteintes - eteintes_par_lui])
	_verifier(annoncees >= eteintes - 1 and nees >= eteintes, "chaque éteinte renaît, annoncée par le vent au sol (%d, %d)" % [annoncees, nees])
	var dans_le_disque: bool = tornades.tornades.all(func(t: Node3D) -> bool:
		return Vector2(t.pied().x - centre.x, t.pied().z - centre.z).length() <= rayon)
	_verifier(dans_le_disque, "elles restent dans le disque du combat")
	tornades.arreter()
	tornades.queue_free()
	await _images(2)


# Un héros qui plane dans sa colonne monte en tournant, vite ; une touche de course tenue
# l'en fait sortir, et il repart en planant. Au journal : entrée, sortie, hauteur gagnée.
func _aspire_et_relache() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var tornades: Node3D = await _poser([heros])
	var tornade: Node3D = tornades.vives()[0]
	var r: Dictionary = tornades.reglages
	_vol(heros).vole = true
	heros.global_position = tornade.pied() + Vector3(1.0, 0.5, 0.0)
	await _images(3)
	_verifier(tornade.porte(heros) and not heros.is_physics_processing() and not _vol(heros).vole,
		"pris en planant, au ras du sol : son vol s'arrête, elle le porte")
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
	_verifier(sorti > 0.0 and sorti < 1.5 and heros.is_physics_processing() and _vol(heros).vole
		and _vol(heros).origine == "tornade", "une touche tenue, il sort en %.1f s et repart en planant" % sorti)
	_verifier(_journal.any(func(m: String) -> bool: return m.begins_with("entrée dans la tornade"))
		and _journal.any(func(m: String) -> bool: return m.begins_with("sortie de la tornade") and "m gagnés" in m),
		"au journal : entrée et sortie, hauteur gagnée")
	# Tout de suite, la même ne le reprend pas.
	heros.set_meta("direction", Vector3.ZERO)
	heros.set_physics_process(true)
	heros.global_position = tornade.pied() + Vector3(0.5, 3.0, 0.0)
	await _images(3)
	_verifier(not tornade.porte(heros) and not tornade.jete_en_cours(heros), "elle ne le reprend pas tout de suite")
	await _images(int(float(r["reprend_apres_s"]) / PAS) + 5)
	_verifier(tornade.porte(heros), "un peu plus tard, si")
	# Vorndrak ne l'éteint pas tant qu'elle porte quelqu'un.
	_verifier(not tornades.vorndrak_passe(heros.global_position), "Vorndrak n'éteint pas celle qui porte le héros")
	heros.set_meta("direction", Vector3.RIGHT)
	await _images(120)
	# Éteinte, elle rend ceux qu'elle portait.
	heros.set_meta("direction", Vector3.ZERO)
	_vol(heros).vole = true
	heros.global_position = tornade.pied() + Vector3(0.5, 3.0, 0.0)
	await _images(int(float(r["reprend_apres_s"]) / PAS) + 5)
	var portait: bool = tornade.porte(heros)
	tornade.eteindre("test")
	_verifier(portait and not tornade.porte(heros) and heros.is_physics_processing(), "éteinte, elle le lâche")
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


# Venu à pied, il n'est pas aspiré : il perd une part de sa vie et il est projeté loin de l'axe.
func _a_pied_jete() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var tornades: Node3D = await _poser([heros])
	var tornade: Node3D = tornades.vives()[0]
	var r: Dictionary = tornades.reglages
	var depart: Vector3 = tornade.pied() + Vector3(1.5, 0.0, 0.0)
	heros.global_position = depart
	await _images(3)
	var combat: Node = heros.get_node("CombatJoueur")
	_verifier(not tornade.porte(heros) and tornade.jete_en_cours(heros) and not heros.is_physics_processing()
		and is_equal_approx(combat.recu, float(r["blesse_part"])),
		"à pied : pas emporté, blessé de %.0f %% de sa vie et jeté" % (combat.recu * 100.0))
	var plus_haut := 0.0
	for i in int(float(r["jet_s"]) / PAS) + 10:
		await physics_frame
		plus_haut = maxf(plus_haut, heros.global_position.y)
	var loin := Vector2(heros.global_position.x - depart.x, heros.global_position.z - depart.z).length()
	_verifier(loin > float(r["jet_m"]) - 1.5 and plus_haut > float(r["jet_haut_m"]) * 0.8 and heros.is_physics_processing()
		and not tornade.jete_en_cours(heros) and not _vol(heros).vole,
		"jeté à %.0f m, %.0f m de haut au plus, puis rendu à lui-même, au sol" % [loin, plus_haut])
	_verifier(_journal.any(func(m: String) -> bool: return "blessé" in m and "jeté" in m), "au journal : blessé et jeté")
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


# Jeté droit sur un mur, il retombe à côté, là où il tient debout : jamais dedans. Quatre
# directions, un mur chaque fois sur son point de chute, un sol sous tout le combat.
func _jamais_dans_un_mur() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var tornades: Node3D = await _poser([heros])
	var r: Dictionary = tornades.reglages
	var sol := _bloc(Vector3(float(r["centre"][0]), -0.5, float(r["centre"][2])), Vector3(400.0, 1.0, 400.0))
	var tornade: Node3D = tornades.vives()[0]
	var dedans := 0
	var debout := 0
	var pire := INF
	for sens: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var depart: Vector3 = tornade.pied() + sens * 1.5
		var mur := _bloc(depart + sens * float(r["jet_m"]) + Vector3.UP * 3.0, Vector3(4.0, 6.0, 4.0))
		await _images(2)
		heros.global_position = depart
		await _images(int(float(r["jet_s"]) / PAS) + 10)
		var chute := heros.global_position
		var ecart := (chute - mur.global_position).abs()
		var dans_le_mur := ecart.x < 2.0 and ecart.z < 2.0 and chute.y < 6.0
		dedans += int(dans_le_mur)
		debout += int(root.get_node("Sauvegarde").position_valide(heros, chute))
		pire = minf(pire, maxf(ecart.x, ecart.z))
		mur.queue_free()
		await _images(int(float(r["reprend_apres_s"]) / PAS) + 5)
	_verifier(dedans == 0 and debout == 4, "jeté sur un mur, 4 fois : jamais dedans (%d), toujours debout (%d sur 4), à %.1f m au moins de son milieu" % [
		dedans, debout, pire])
	sol.queue_free()
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


func _bloc(centre: Vector3, taille: Vector3) -> StaticBody3D:
	var bloc := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	(forme.shape as BoxShape3D).size = taille
	bloc.add_child(forme)
	root.add_child(bloc)
	bloc.global_position = centre
	return bloc


# Tombé au sol, on redécolle sur un souffle chaud, sur la terre ferme ; il ne blesse pas.
func _souffles_chauds() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var centre_x: float = JSON.parse_string(FileAccess.get_file_as_string(Tornades.CHEMIN))["centre"][0]
	var tornades: Node3D = await _poser([heros], func(p: Vector3) -> bool: return p.x > centre_x)
	var r: Dictionary = tornades.reglages
	for tornade: Node3D in tornades.tornades:  # ici, seul le souffle compte
		tornade.joueurs = []
	var secs: bool = tornades.souffles.all(func(s: Node3D) -> bool: return s.pied().x > centre_x)
	_verifier(not tornades.souffles.is_empty() and secs, "%d souffles chauds, tous sur la terre ferme" % tornades.souffles.size())
	var souffle: Node3D = tornades.souffles[0]
	heros.global_position = souffle.pied() + Vector3(0.5, 0.0, 0.0)
	await _images(3)
	var vol: Node = _vol(heros)
	_verifier(vol.vole and vol.origine == "souffle chaud" and is_equal_approx(float(vol.propres["hauteur_saut"]),
		float(r["souffles"]["elan"]["hauteur_saut"])) and heros.get_node("CombatJoueur").recu == 0.0,
		"à pied sur un souffle chaud : il redécolle (bond de %.0f m), sans blessure" % float(vol.propres.get("hauteur_saut", 0.0)))
	_verifier(_journal.any(func(m: String) -> bool: return m.begins_with("souffle chaud") and "redécolle" in m),
		"au journal : souffle chaud, il redécolle")
	# En planant, il ne le relance pas.
	vol.origine = ""
	await _images(int(float(r["souffles"]["reprend_apres_s"]) / PAS) + 5)
	_verifier(vol.origine == "", "qui plane déjà n'est pas relancé")
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


# Posé haut, il en saute : la voile s'ouvre s'il tombe vite d'assez haut ; pas d'un petit saut.
func _voile_en_tombant() -> void:
	_journal.clear()
	var heros := _heros()
	root.add_child(heros)
	var tornades: Node3D = await _poser([heros])
	for tornade: Node3D in tornades.tornades:  # ici, seule la chute compte
		tornade.joueurs = []
	for souffle: Node3D in tornades.souffles:
		souffle.joueurs = []
	var r: Dictionary = tornades.reglages["en_tombant"]
	var vol: Node = _vol(heros)
	var cas := []
	for essai: Array in [[float(r["hauteur_m"]) + 20.0, -float(r["vitesse_m_s"]) - 4.0, true],
			[float(r["hauteur_m"]) * 0.5, -float(r["vitesse_m_s"]) - 4.0, false],
			[float(r["hauteur_m"]) + 20.0, -1.0, false]]:
		vol.vole = false
		vol.origine = ""
		heros.global_position = Vector3(0.0, essai[0], 0.0)
		heros.velocity = Vector3(0.0, essai[1], 0.0)
		await _images(2)
		cas.append(vol.vole and vol.origine == "voile ouverte en tombant")
		_verifier(cas[-1] == essai[2], "à %.0f m, en tombant à %.0f m/s : %s" % [essai[0], -essai[1],
			"la voile s'ouvre" if cas[-1] else "rien"])
	_verifier(_journal.any(func(m: String) -> bool: return "la voile s'ouvre" in m), "au journal : la voile s'ouvre")
	tornades.arreter()
	tornades.queue_free()
	heros.queue_free()
	await _images(2)


func _vol(heros: Node) -> Node:
	return heros.get_node("VolPlane")


# Ce que la tornade lit d'un héros : sa position, sa physique, la direction qu'il tient, son
# vol (plane-t-il ?) et sa vie (la part reçue).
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
	var vol := Node.new()
	vol.name = "VolPlane"
	vol.set_script(_script("""extends Node
var vole := false
var origine := ""
var propres := {}
func actif() -> bool:
	return vole
func arreter(_pourquoi := "") -> void:
	vole = false
func decoller(p := {}, _combat := false, o := "?") -> void:
	vole = true
	propres = p
	origine = o
"""))
	heros.add_child(vol)
	var combat := Node.new()
	combat.name = "CombatJoueur"
	combat.set_script(_script("""extends Node
var recu := 0.0
func est_vivant() -> bool:
	return true
func recevoir_part_de_vie(part: float, _attaque := "") -> void:
	recu += part
"""))
	heros.add_child(combat)
	return heros


func _script(source: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = source
	script.reload()
	return script


# Seule la carte d'essai les a, et l'histoire n'en veut pas (« dans_l_histoire ») : seulement
# l'essai « /dragons tornades » (essai_force).
func _reglages_de_la_carte() -> void:
	var histoire: bool = JSON.parse_string(FileAccess.get_file_as_string(Tornades.CHEMIN))["dans_l_histoire"]
	for couches: String in ["", "essai"]:
		Catalogue.choisir_reglages(couches)
		Tornades.essai_force = false
		var dans_l_histoire := Tornades.actif()
		Tornades.essai_force = true
		var a_l_essai := Tornades.actif()
		Tornades.essai_force = false
		_verifier(dans_l_histoire == (couches == "essai" and histoire) and a_l_essai == (couches == "essai"),
			"réglages « %s » : dans l'histoire %s, à l'essai %s" % [couches, "oui" if dans_l_histoire else "non", "oui" if a_l_essai else "non"])


# Ce qu'on voit correspond à ce qui porte : une colonne pleine du sol jusqu'en haut, de la
# largeur où l'on est pris tant qu'elle porte (un peu plus étroite au pied), évasée au-dessus
# seulement ; montrée vive, cachée éteinte.
func _ce_qu_on_voit() -> void:
	var tornades: Node3D = await _poser([])
	var r: Dictionary = tornades.reglages
	var une: Node3D = tornades.vives()[0]
	await _images(90)  # elle a fini de monter (« nait_s »)
	var rayon := float(r["rayon_m"])
	var pire := [INF, 0.0]
	var y := 0.0
	while y <= float(r["hauteur_m"]):
		var vu: float = une.rayon_vu(y)
		pire = [minf(pire[0], vu / rayon), maxf(pire[1], vu / rayon)]
		y += 5.0
	_verifier(pire[0] >= 0.7 and pire[1] <= 1.2,
		"là où elle porte, on la voit de %.2f à %.2f fois la largeur où l'on est pris" % pire)
	_verifier(une.rayon_vu(float(r["hauteur_vue_m"])) > rayon * 2.5 and float(r["hauteur_vue_m"]) > float(r["hauteur_m"]),
		"au-dessus de ce qui porte, elle s'évase en entonnoir (%.0f m de rayon à %.0f m)" % [
			une.rayon_vu(float(r["hauteur_vue_m"])), float(r["hauteur_vue_m"])])
	var tubes := une.find_children("Tube*", "MeshInstance3D", true, false)
	_verifier(tubes.size() == 2 and tubes.all(func(t: MeshInstance3D) -> bool:
			return t.visible and t.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),
		"vive : sa colonne se voit, de près et de loin (%d tubes), sans ombre" % tubes.size())
	une.eteindre("essai")
	await _images(60)
	_verifier(tubes.all(func(t: MeshInstance3D) -> bool: return not t.visible), "éteinte : sa colonne s'est défaite")
	tornades.arreter()
	tornades.queue_free()
	await _images(2)
