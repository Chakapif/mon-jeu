extends SceneTree
## =============================================================================
## test_ennemis_coinces.gd — Où les ennemis se coincent, où ils vont
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_coinces.gd
## Un ennemi réellement coincé : une paire de lignes. Un ennemi qui attend
## exprès : aucune. Et le relevé des trajets (debug_deplacements.gd).

const Cartes := preload("res://scripts/cartes.gd")

var _nb := 0
var _echecs := 0
var _debug: Node
var _journal: Node
var _releve: Node
var _lues := 0
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_debug = root.get_node("Debug")
	_journal = load("res://scripts/debug_log.gd").new()
	_journal.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_journal.verbosite = "minimal"
	root.add_child(_journal)
	_debug._modules["log"] = _journal
	_releve = load("res://scripts/debug_deplacements.gd").new()
	_releve.fichiers_gardes = 0
	root.add_child(_releve)
	_debug._modules["deplacements"] = _releve
	await _ouvrir("jeu")
	await _tester_coince()
	_verifier(_releve.chemin == "" and _releve._tampon.is_empty(), "carte de jeu : trajets éteints, blocages notés")
	await _ouvrir("essai")
	await _tester_coince()
	await _tester_court_sur_place()
	await _tester_mort()
	await _tester_ceux_qui_attendent()
	await _tester_boss()
	_tester_trajets()
	await _mesurer()
	_tester_plafond()
	_tester_purge()
	var fichiers: Array = [_journal._premier_fichier, _journal._chemin_fichier, _releve.chemin]
	_debug._modules.clear()
	_releve.free()
	_journal.free()
	for fichier: String in fichiers:
		DirAccess.remove_absolute(fichier)
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _ouvrir(carte: String) -> void:
	print("\n-- Carte : %s --" % carte)
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.is_node_ready() and i > 10:
			break
	for groupe in ["postes_ennemis", "vagues"]:
		for noeud in get_nodes_in_group(groupe):
			noeud.set_physics_process(false)
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur = current_scene.get_node("Player")
	_joueur.set_physics_process(false)
	root.get_node("Joueur").personnage.invulnerable = true
	await _attendre(1.0)


func _attendre(secondes: float) -> void:
	for i in roundi(secondes * 60.0):
		await physics_frame


## Les lignes de blocage écrites depuis le dernier appel.
func _nouvelles() -> Array:
	var toutes := FileAccess.get_file_as_string(_journal._chemin_fichier).split("\n", false)
	var vues: Array = []
	for ligne in toutes.slice(_lues):
		if "[ennemi] coincé" in ligne or "[ennemi] dégagé" in ligne:
			vues.append(ligne.get_slice("[INFO] ", 1))
	_lues = toutes.size()
	return vues


func _faire_venir(id: String, ecart: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	current_scene.add_child(ennemi)
	ennemi.global_position = _joueur.global_position + ecart
	ennemi.poste = ennemi.global_position
	return ennemi


## Quatre murs autour de lui, que la carte des chemins ne connaît pas.
func _enfermer(ennemi: Node3D, demi: float) -> Node3D:
	var enclos := Node3D.new()
	enclos.name = "Enclos"
	current_scene.add_child(enclos)
	enclos.global_position = ennemi.global_position
	for i in 4:
		var mur := _murer(enclos, "Mur_Essai_%d" % i, Vector3(demi * 2.0 + 1.0, 12.0, 1.0),
			enclos.global_position + Vector3(0.0, 0.0, demi + 0.5).rotated(Vector3.UP, i * PI / 2.0))
		mur.rotation.y = i * PI / 2.0
	return enclos


func _murer(parent: Node3D, nom: String, taille: Vector3, lieu: Vector3) -> StaticBody3D:
	var mur := StaticBody3D.new()
	mur.name = nom
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	mur.add_child(forme)
	parent.add_child(mur)
	mur.global_position = lieu
	return mur


func _tester_coince() -> void:
	_nouvelles()
	var ennemi := _faire_venir("squelette_hache", Vector3(6.0, 0.3, 0.0))
	var enclos := _enfermer(ennemi, 0.55)
	var id: String = _debug.id_de(ennemi)
	await _attendre(2.5)
	var vues := _nouvelles()
	var forme := RegEx.create_from_string("^\\[ennemi\\] coincé : %s en \\(\\S+, \\S+, \\S+\\), voulait aller en \\(\\S+, \\S+, \\S+\\), joueur en \\(\\S+, \\S+, \\S+\\), contre .*Mur_Essai_\\d" % id)
	_verifier(vues.size() == 1 and forme.search(vues[0]) != null, "coincé : %s" % [vues])
	await _attendre(3.0)
	_verifier(_nouvelles().is_empty(), "toujours coincé : pas d'autre ligne")
	enclos.free()
	ennemi.portee_attaque = 0.1
	await _attendre(2.0)
	vues = _nouvelles()
	forme = RegEx.create_from_string("^\\[ennemi\\] dégagé : %s en \\(.+\\), après (\\d+\\.\\d) s, (tout seul|déblocage)$" % id)
	var trouve := forme.search(vues[0]) if vues.size() == 1 else null
	_verifier(trouve != null and absf(float(trouve.get_string(1)) - 6.0) < 1.5, "dégagé : %s" % [vues])
	ennemi.free()


# Plus de place : il longe le mur dans un sens puis dans l'autre.
func _tester_court_sur_place() -> void:
	var ennemi := _faire_venir("squelette_hache", Vector3(7.0, 0.3, 0.0))
	var enclos := _enfermer(ennemi, 1.6)
	await _attendre(4.5)
	var vues := _nouvelles()
	_verifier(vues.size() == 1 and "coincé : %s " % _debug.id_de(ennemi) in vues[0], "court sur place : %s" % [vues])
	ennemi.free()
	enclos.free()
	await _attendre(0.5)
	vues = _nouvelles()
	_verifier(vues.size() == 1 and vues[0].ends_with(" s, disparu"), "retiré : %s" % [vues])


func _tester_mort() -> void:
	var ennemi := _faire_venir("squelette_guerrier", Vector3(6.0, 0.3, 0.0))
	var enclos := _enfermer(ennemi, 0.55)
	await _attendre(2.5)
	ennemi.subir_degats(1000000)
	await _attendre(1.0)
	var vues := _nouvelles()
	_verifier(vues.size() == 2 and "coincé : %s " % _debug.id_de(ennemi) in vues[0]
		and "dégagé : %s " % _debug.id_de(ennemi) in vues[1] and vues[1].ends_with(" s, mort"),
		"mort coincé : %s" % [vues])
	enclos.free()
	ennemi.free()


func _tester_ceux_qui_attendent() -> void:
	var frappe := _faire_venir("squelette_hache", Vector3(1.2, 0.1, 0.0))
	var tire := _faire_venir("squelette_arbaletrier", Vector3(0.0, 0.1, 9.0))
	var dort := _faire_venir("squelette_guerrier", Vector3(-5.0, 0.1, 0.0))
	dort.distance_detection = 0.0
	await _attendre(5.0)
	_verifier(frappe.etat == frappe.Etat.ATTAQUE and tire.etat == tire.Etat.ATTAQUE
		and dort.etat == dort.Etat.REPOS, "l'un frappe, l'autre tire, le troisième dort")
	_verifier(_nouvelles().is_empty(), "aucun des trois n'est dit coincé")
	for ennemi in [frappe, tire, dort]:
		ennemi.free()


# Il ne marche qu'entre deux attaques, et se dégage lui-même (boss.gd).
func _tester_boss() -> void:
	var scene: Node3D = load("res://scenes/essais/boss_dragon.tscn").instantiate()
	current_scene.add_child(scene)
	var boss: CharacterBody3D = get_nodes_in_group("boss").filter(
		func(b: Node) -> bool: return scene.is_ancestor_of(b) or b == scene)[0]
	boss.global_position = _joueur.global_position + Vector3(29.0, 0.5, 0.0)
	# Un long mur devant lui, hors de portée de son souffle : il pousse contre, puis
	# boss.gd le fait passer au travers.
	var enclos := Node3D.new()
	current_scene.add_child(enclos)
	_murer(enclos, "Mur_Essai", Vector3(1.0, 12.0, 60.0), _joueur.global_position + Vector3(22.0, 0.0, 0.0))
	boss.traquer()
	for i in 60:
		await _attendre(1.0)
		if not _debug.module("deplacements")._suivis[boss.get_instance_id()].coince and i > 5 \
				and "dégagé : %s " % _debug.id_de(boss) in FileAccess.get_file_as_string(_journal._chemin_fichier):
			break
	var vues := _nouvelles().filter(func(l: String) -> bool: return _debug.id_de(boss) in l)
	_verifier(vues.size() >= 2 and "coincé : dragon_boss#" in vues[0] and vues[0].ends_with("contre Mur_Essai")
		and "dégagé : " in vues[1] and vues[1].ends_with(" s, déblocage"), "boss contre un mur : %s" % [vues])
	enclos.free()
	scene.free()


func _tester_trajets() -> void:
	_releve._ecrire()
	var lignes := FileAccess.get_file_as_string(_releve.chemin).split("\n", false)
	_verifier(_releve.chemin.get_file() == _journal._chemin_fichier.get_file().replace("partie_",
		"deplacements_").replace(".log", ".csv"), "à côté du fichier de partie : %s" % _releve.chemin)
	_verifier(lignes[0] == "temps,id,x,y,z,but_x,but_y,but_z,etat,veut_avancer", "en-tête")
	var justes := 0
	var du_joueur := {}
	var coinces := 0
	var endormis := 0
	for i in range(1, lignes.size()):
		var cases := lignes[i].split(",")
		if cases.size() == 10 and cases[0].is_valid_float() and cases[2].is_valid_float():
			justes += 1
		if cases[1] == "joueur":
			du_joueur[cases[0]] = int(du_joueur.get(cases[0], 0)) + 1
		elif cases[9] == "1":
			coinces += 1
		elif cases[8] == "repos":
			endormis += 1
	_verifier(justes == lignes.size() - 1 and justes > 50, "%d lignes bien formées" % justes)
	_verifier(du_joueur.values().all(func(n: int) -> bool: return n == 1), "le joueur, une fois par relevé")
	_verifier(coinces > 20, "ceux qui veulent avancer sans y arriver y sont : %d lignes" % coinces)
	_verifier(endormis < 30, "ceux qui dorment n'y sont qu'une fois : %d lignes" % endormis)


# Le coût réel d'un regard, et la taille pour une heure à 40 ennemis en course.
func _mesurer() -> void:
	var ennemis: Array = []
	for i in 40:
		var ennemi := _faire_venir("squelette_hache", Vector3(12.0, 0.3, 0.0).rotated(Vector3.UP, i * TAU / 40.0))
		ennemi.portee_attaque = 0.0
		ennemis.append(ennemi)
	await _attendre(1.0)
	_releve._ecrire()
	var avant: int = _releve._octets
	var total := 0
	var pire := 0
	_releve.get_child(0).stop()
	for i in 80:  # 20 s de jeu
		await _attendre(0.25)
		var debut := Time.get_ticks_usec()
		_releve.regarder()
		var duree := Time.get_ticks_usec() - debut
		total += duree
		pire = maxi(pire, duree)
	_releve._ecrire()
	_releve.get_child(0).start()
	var heure: float = (_releve._octets - avant) / 20.0 * 3600.0 / 1048576.0
	print("        40 ennemis en course : %.2f ms par regard (4 par seconde), pire %.2f ms ; %.1f Mo par heure" % [
		total / 80.0 / 1000.0, pire / 1000.0, heure])
	_verifier(total / 80.0 < 5000.0, "un regard coûte moins de 5 ms")
	for ennemi in ennemis:
		ennemi.free()


func _tester_plafond() -> void:
	_releve.taille_max = _releve._octets + 100
	for i in 2:
		_releve._tampon.append("x".repeat(200))
		_releve._ecrire()
	var texte := FileAccess.get_file_as_string(_releve.chemin)
	_verifier(texte.count("x".repeat(200)) == 1, "plafond atteint : plus rien n'est écrit")


func _tester_purge() -> void:
	for i in 7:
		FileAccess.open("user://logs/essaipurge_%d.csv" % i, FileAccess.WRITE).store_line("x")
	_journal.purger("essaipurge_", ".csv", 5)
	var restent := Array(DirAccess.get_files_at("user://logs")).filter(
		func(f: String) -> bool: return f.begins_with("essaipurge_"))
	_verifier(restent.size() == 5 and "essaipurge_6.csv" in restent and not "essaipurge_1.csv" in restent,
		"les 5 plus récents sont gardés : %s" % [restent])
	_journal.purger("essaipurge_", ".csv", 0)
	var avant: String = _journal.chemin_a_cote("deplacements_", ".csv")
	_journal._basculer_fichier()
	_verifier(_journal.chemin_a_cote("deplacements_", ".csv") == avant and _journal._chemin_fichier != _journal._premier_fichier,
		"fichier de partie plein, un second commence : le relevé garde son nom")
