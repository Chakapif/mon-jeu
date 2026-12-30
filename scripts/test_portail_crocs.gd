extends SceneTree
## =============================================================================
## test_portail_crocs.gd — Les portails entre des crocs de pierre
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_portail_crocs.gd
## Des portails seuls, sans carte. Sans écran, on ne juge pas l'image.

const PortailCrocs := preload("res://scripts/portail_crocs/portail_crocs.gd")
const Ovale := preload("res://scripts/portail_foudre.gd")
const Prechauffage := preload("res://scripts/prechauffage_evenement.gd")

var _echecs := 0
var _lignes: Array[String] = []  # le journal, depuis la dernière ouverture


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(_lignes.append)
	_tester_les_cartes()
	Catalogue.choisir_reglages("essai")
	for cas: Array in [["vide", 5.0, 7.0, 0.7], ["braise", 10.0, 11.0, 2.5], ["vide", 3.5, 4.5, 0.7]]:
		await _tester_un_portail(cas[0], Vector2(cas[1], cas[2]), cas[3])
	await _tester_une_pente()
	await _tester_un_depart_rapide()
	await _tester_le_bruit()
	await _tester_le_prechauffage()
	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _tester_les_cartes() -> void:
	print("\n=== Seulement sur la carte d'essai ===")
	for cas: Array in [["", false], ["essai", true], ["essai+jeanzantest", false]]:
		Catalogue.choisir_reglages(cas[0])
		for genre: String in ["vide", "braise"]:
			var porte: Node3D = PortailCrocs.nouveau(genre)
			_verifier(porte is Ovale and (porte is PortailCrocs) == cas[1], "réglages « %s », %s : %s" % [cas[0], genre, "des crocs" if cas[1] else "l'ovale d'avant"])
			porte.free()


func _tester_un_portail(genre: String, taille: Vector2, duree: float) -> void:
	print("\n=== %s, %.1f m sur %.1f ===" % [genre, taille.x, taille.y])
	var porte: Ovale = PortailCrocs.nouveau(genre)
	porte.largeur = taille.x
	porte.hauteur = taille.y
	porte.duree_ouverture = duree
	porte.sons_ouverture = []
	porte.sons_crepitement = []
	porte.sons_fermeture = []
	root.add_child(porte)
	_verifier(not porte.visible and _sorties(porte).max() == 0.0, "invisible, ses crocs sous terre")
	_verifier(porte._bouche.get_shader_parameter("passage") * 2.0 == taille, "le passage garde sa taille")
	_verifier(porte.find_children("*", "CollisionObject3D", true, false).is_empty(), "rien où se cogner")
	_verifier(porte._gravats.size() == 8 and porte._gravats.all(func(g: Node3D) -> bool: return not g.visible), "aucun gravat avant l'heure")
	var compte := {"ouvert": 0, "ferme": 0}
	porte.ouvert.connect(func() -> void: compte["ouvert"] += 1)
	porte.ferme.connect(func() -> void: compte["ferme"] += 1)
	_lignes.clear()
	porte.ouvrir()
	_verifier(_lignes == ["[portail] crocs de pierre (%s), %.1f m de large : il s'ouvre" % [genre, taille.x]], "écrit au journal %s" % [_lignes])
	# Les crocs l'un après l'autre, puis le passage.
	var departs := {}
	var trop_tot := false
	var temps := 0.0
	while compte["ouvert"] == 0 and temps < duree + 1.0:
		await process_frame
		temps += root.get_process_delta_time()
		var sorties := _sorties(porte)
		for i in sorties.size():
			if sorties[i] > 0.0 and not departs.has(i):
				departs[i] = temps
		trop_tot = trop_tot or (_ouverture(porte) > 0.0 and sorties.min() < 0.99)
	var ordre := true
	for i in range(1, departs.size()):
		ordre = ordre and departs[i] >= departs[i - 1]
	_verifier(departs.size() == 8 and ordre and departs[7] > departs[0] + duree * 0.3, "huit crocs, l'un après l'autre")
	_verifier(not trop_tot, "le passage attend que les crocs soient sortis")
	_verifier(absf(temps - duree) < 0.1, "ouvert en %.2f s, comme l'ovale (%.1f)" % [temps, duree])
	_verifier(_ouverture(porte) == 1.0 and _sorties(porte).min() == 1.0 and porte._lumiere.light_energy > 1.0, "ouvert en grand, il éclaire")
	_verifier(porte._gravats.all(func(g: Node3D) -> bool: return g.visible and absf(g.position.y) < 0.01), "la terre est soulevée au pied de chaque croc")
	_verifier(porte._souffle.all(func(g: CPUParticles3D) -> bool: return g.emitting), "il souffle")
	porte.fermer()
	trop_tot = false
	temps = 0.0
	while compte["ferme"] == 0 and temps < 3.0:
		await process_frame
		temps += root.get_process_delta_time()
		trop_tot = trop_tot or (_sorties(porte).min() < 0.9 and _ouverture(porte) > 0.5)
	_verifier(compte == {"ouvert": 1, "ferme": 1} and not porte.visible, "fermé en %.2f s, plus rien à voir" % temps)
	_verifier(not trop_tot and _sorties(porte).max() == 0.0 and porte._gravats.all(func(g: Node3D) -> bool: return not g.visible), "le passage d'abord, puis les crocs rentrent")
	porte.queue_free()
	await process_frame


# Sur une pente, chaque tas de terre suit le sol.
func _tester_une_pente() -> void:
	print("\n=== Sur une pente ===")
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(40.0, 1.0, 40.0)
	sol.add_child(forme)
	root.add_child(sol)
	sol.rotation.z = 0.15
	sol.position = Vector3(50.0, -0.5, 0.0)
	var porte: Ovale = PortailCrocs.nouveau("vide")
	porte.sons_ouverture = []
	porte.sons_crepitement = []
	porte.sons_fermeture = []
	root.add_child(porte)
	porte.global_position = Vector3(50.0, 0.0, 0.0)
	porte.rotation.y = 0.7
	for i in 3:
		await physics_frame
	porte.ouvrir()
	await porte.ouvert
	var ecarts: Array = porte._gravats.map(func(g: Node3D) -> float:
		var ici: Vector3 = g.global_position
		return absf(ici.y - ((ici.x - 50.0) * tan(0.15) - 0.5 + 0.5 / cos(0.15))))
	_verifier(ecarts.max() < 0.02, "les tas sont posés sur la pente (%.3f m au pire)" % ecarts.max())
	porte.queue_free()
	sol.queue_free()
	await process_frame


# On le ferme avant qu'il soit ouvert : il repart d'où il en est, et finit fermé.
func _tester_un_depart_rapide() -> void:
	print("\n=== Fermé trop tôt ===")
	var porte: Ovale = PortailCrocs.nouveau("vide")
	root.add_child(porte)
	var compte := {"ouvert": 0, "ferme": 0}
	porte.ouvert.connect(func() -> void: compte["ouvert"] += 1)
	porte.ferme.connect(func() -> void: compte["ferme"] += 1)
	porte.ouvrir()
	for i in 12:
		await process_frame
	porte.fermer()
	var temps := 0.0
	while compte["ferme"] == 0 and temps < 3.0:
		await process_frame
		temps += root.get_process_delta_time()
	_verifier(compte == {"ouvert": 0, "ferme": 1} and not porte.visible, "il se ferme quand même %s" % [compte])
	porte.queue_free()


# Un portail reste ouvert des minutes : son crépitement ne dure que le temps de l'ouverture, et un
# son en boucle part avec ce qui le porte.
func _tester_le_bruit() -> void:
	print("\n=== Le bruit ===")
	var sons := root.get_node("Sons")
	sons.relever()
	var porte: Ovale = PortailCrocs.nouveau("vide")
	porte.sons_ouverture = []
	porte.sons_fermeture = []
	root.add_child(porte)
	porte.ouvrir()
	await _secondes(float(PortailCrocs.reglages()["crepite_s"]) + 1.0)
	var debut := _crepitements(sons)
	_verifier(debut >= 3 and debut <= 6, "il crépite en s'ouvrant : %d fois" % debut)
	await _secondes(5.0)
	_verifier(_crepitements(sons) == debut and porte.visible, "puis il se tait, toujours ouvert")
	var releve: String = sons.relever()
	_verifier(releve.contains("portail_boucle en (0, 0), %d fois" % debut), "le relevé le dit : %s" % releve)
	_verifier(not sons.relever().contains("portail_boucle"), "et repart de zéro")
	porte.fermer()
	await _secondes(2.0)
	_verifier(_crepitements(sons) == 0 and not porte.visible, "refermé : silence")
	porte.queue_free()
	var lieu := Node3D.new()
	root.add_child(lieu)
	var lecteur: AudioStreamPlayer3D = sons.attacher("cascade_boucle", lieu)
	_verifier(lecteur != null and sons.relever().contains("en boucle : cascade_boucle en (0, 0)"), "un son en boucle est au relevé")
	lieu.queue_free()
	await _secondes(0.2)
	_verifier(not is_instance_valid(lecteur) and sons.relever() == "", "son lieu parti, il s'arrête")


func _crepitements(sons: Node) -> int:
	var total := 0
	for nom: String in sons._joues:
		total += int(sons._joues[nom]) if nom.begins_with("portail_boucle") else 0
	return total


func _secondes(duree: float) -> void:
	var temps := 0.0
	while temps < duree:
		await process_frame
		temps += root.get_process_delta_time()


func _tester_le_prechauffage() -> void:
	print("\n=== Dessinés une fois à l'avance ===")
	var atelier := Node3D.new()
	atelier.set_script(Prechauffage)
	root.add_child(atelier)
	atelier._portails()
	var portes := atelier.get_children().filter(func(n: Node) -> bool: return n is PortailCrocs)
	_verifier(portes.map(func(p: Node) -> String: return p.genre) == ["vide", "braise"], "les deux matières")
	_verifier(portes.all(func(p: Node) -> bool: return p.visible and _ouverture(p) == 1.0 and p._souffle.all(func(g: CPUParticles3D) -> bool: return g.emitting)),
		"ouverts en grand, avec ce qui vole")
	atelier.queue_free()
	await process_frame


func _sorties(porte: Node) -> Array:
	return porte._pierres.map(func(m: ShaderMaterial) -> float: return m.get_shader_parameter("sortie"))


func _ouverture(porte: Node) -> float:
	return porte._bouche.get_shader_parameter("ouverture")
