extends SceneTree
## =============================================================================
## test_corps_au_sol.gd — Un corps attend d'être fouillé, sur la carte d'essai seulement
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_corps_au_sol.gd
## Les minutes d'attente sont passées d'un coup, par avancer().

const Cartes := preload("res://scripts/cartes.gd")
const CorpsAuSol := preload("res://scripts/corps_au_sol.gd")
const Metiers := preload("res://scripts/metiers.gd")
const Apparition := preload("res://scripts/apparition.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const BUTIN := {"id": "epee", "rarete": "commun", "quantite": 1}

var _echecs := 0
var _heros: CharacterBody3D
var _gardien: Node  # corps_au_sol.gd
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print("[OK]    " if condition else "[ECHEC] ", texte)
	_echecs += int(not condition)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void:
		if ligne.contains("disparu sans être pris"):
			_lignes.append(ligne))
	for carte: String in ["jeu", "jeanzantest"]:
		await _ouvrir(carte)
		var corps := _mort(Vector3(3, 0, 0), true)
		_verifier(_gardien == null and not CorpsAuSol.garde(corps), "%s : rien ne garde les corps, comme avant" % carte)
		await _images(5)  # sa naissance et sa mort finissent sur cette carte
	await _ouvrir("essai")
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(_gardien != null, "essai : les corps sont gardés")
	await _tester_avec_butin()
	await _tester_fouille()
	await _tester_sans_butin()
	await _tester_le_nombre()
	await _tester_fige()
	await _tester_la_serie_arretee()
	await _tester_la_bulle()
	await _tester_le_vide()
	_tester_les_boss()
	await _tester_la_carte_quittee()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if i > 10 and current_scene != null and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(30)
	_heros = current_scene.get_node("Player")
	_heros.get_node("CombatJoueur").intouchable = true
	_gardien = get_first_node_in_group("corps_au_sol")


## Un squelette tué à cet écart du héros. Le tirage est au hasard : ici, on choisit ce
## qu'il porte.
func _mort(ecart: Vector3, avec_butin: bool) -> CharacterBody3D:
	var ennemi := Apparition.creer("squelette_guerrier")
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = _heros.global_position + ecart + Vector3.UP * 0.1
	current_scene.add_child(ennemi)
	ennemi.subir_degats(ennemi.pv_max * 3)
	ennemi.butin = BUTIN.duplicate() if avec_butin else {}
	ennemi.autres_butins = []
	return ennemi


func _tout_retirer() -> void:
	for noeud: Node in _gardien._corps.keys():
		noeud.butin = {}
		noeud.free()
	_gardien.avancer(0.0)
	_lignes.clear()


func _tester_avec_butin() -> void:
	print("-- Avec un butin --")
	var corps := _mort(Vector3(3, 0, 0), true)
	await _images(20)
	_gardien.avancer(290.0)
	await _images(2)
	_verifier(is_instance_valid(corps) and not corps.butin.is_empty(), "après 290 s, il attend encore")
	_verifier(_lignes.is_empty(), "rien n'est perdu")
	_gardien.avancer(11.0)
	await _images(2)
	_verifier(not is_instance_valid(corps), "après cinq minutes, il part")
	_verifier(_lignes.size() == 1 and "epee commun ×1" in _lignes[0], "le journal dit ce qui est perdu : %s" % [_lignes])
	_tout_retirer()


func _tester_fouille() -> void:
	print("-- Fouillé --")
	var corps := _mort(Vector3(2, 0, 0), true)
	corps.autres_butins = [{"id": "piece", "rarete": "commun", "quantite": 5}]
	await _images(20)
	corps.prendre_butin()
	_gardien.avancer(20.0)
	await _images(2)
	_verifier(is_instance_valid(corps) and corps.butin.get("id", "") == "piece", "un objet pris sur deux : il reste")
	corps.prendre_butin()
	var reste := Metiers.corps_fouille_s()  # le temps de le dépecer, si les métiers sont là
	_gardien.avancer(reste - 1.0)
	await _images(2)
	_verifier(is_instance_valid(corps), "vidé : encore là après %d s" % roundi(reste - 1.0))
	_gardien.avancer(1.5)
	await _images(2)
	_verifier(not is_instance_valid(corps) and _lignes.is_empty(), "puis il part, comme avant, sans ligne au journal")
	_tout_retirer()


func _tester_sans_butin() -> void:
	print("-- Sans butin --")
	var corps := _mort(Vector3(3, 0, 0), false)
	await _images(20)
	_gardien.avancer(290.0)
	await _images(2)
	_verifier(is_instance_valid(corps), "après 290 s, il est encore là")
	_gardien.avancer(11.0)
	await _images(2)
	_verifier(not is_instance_valid(corps) and _lignes.is_empty(), "après cinq minutes, il part, sans ligne au journal")
	_tout_retirer()


func _tester_le_nombre() -> void:
	print("-- Trop de corps --")
	var au_plus := int(_gardien._reglages["corps_max"])
	var pleins: Array = []
	for i in 5:
		pleins.append(_mort(Vector3(3, 0, i), true))
	var vides: Array = []
	for i in au_plus:
		vides.append(_mort(Vector3(4, 0, i * 0.2), false))
	_gardien.avancer(0.3)
	await _images(2)
	_verifier(_gardien.combien() == au_plus, "%d corps gardés, %d au plus" % [_gardien.combien(), au_plus])
	_verifier(pleins.all(func(c: Variant) -> bool: return is_instance_valid(c)), "les plus anciens portent un butin commun : ils restent")
	_verifier(not is_instance_valid(vides[0]) and is_instance_valid(vides[-1]), "les plus anciens sans butin partent d'abord")
	for i in au_plus:
		pleins.append(_mort(Vector3(5, 0, i * 0.2), true))
	_gardien.avancer(0.3)
	await _images(2)
	_verifier(pleins.all(func(c: Variant) -> bool: return is_instance_valid(c)) and _lignes.is_empty(),
		"%d corps avec un butin : aucun ne part à cause du nombre" % pleins.size())
	_tout_retirer()


func _tester_fige() -> void:
	print("-- Couché --")
	var corps := _mort(Vector3(3, 0, 0), true)
	await _images(3)
	_verifier(corps.collision.disabled, "il ne bloque plus le passage")
	_gardien.avancer(11.0)
	await _images(2)
	_verifier(not corps.can_process(), "son geste fini, il ne calcule plus rien")
	_verifier(corps in current_scene.get_node("ButinJoueur")._corps_marques(), "et il se fouille toujours")
	_tout_retirer()


func _tester_la_serie_arretee() -> void:
	print("-- Série de vagues arrêtée --")
	var vagues: Node = get_first_node_in_group("vagues")
	vagues.lancer(1)
	for i in 1200:
		await physics_frame
		if vagues.ennemis_vivants().size() >= 1:
			break
	var ennemi: CharacterBody3D = vagues.ennemis_vivants()[0]
	ennemi.subir_degats(ennemi.pv_max * 3)
	ennemi.butin = BUTIN.duplicate()
	await _images(3)
	vagues.arreter()
	await _images(3)
	_verifier(is_instance_valid(ennemi) and not ennemi.butin.is_empty(), "le corps d'un squelette de vague reste à fouiller")
	_verifier(vagues.ennemis_vivants().is_empty(), "les vivants, eux, s'en vont")
	_tout_retirer()


func _tester_la_bulle() -> void:
	print("-- Le héros s'éloigne, le poste se repeuple --")
	var bulle: Node = get_first_node_in_group("postes_ennemis")
	var poste: Variant = null
	for p: Variant in bulle._postes:
		if is_instance_valid(p.noeud) and p.vivant and p.noeud.reapparition > 0.0:
			poste = p
			break
	_verifier(poste != null, "témoin : un ennemi de poste près du héros")
	if poste == null:
		return
	var ici := _heros.global_position
	var corps: CharacterBody3D = poste.noeud
	corps.subir_degats(corps.pv_max * 3)
	corps.butin = BUTIN.duplicate()
	await _images(20)
	_heros.global_position = corps.global_position + Vector3(Bulle.RAYON_SORTIE_ENNEMIS + 20.0, 30.0, 0.0)
	poste.retour_dans = 0.1
	await _images(30)
	_verifier(is_instance_valid(corps) and not corps.butin.is_empty(), "parti loin : le corps attend")
	_verifier(poste.vivant, "et le poste se repeuple sans l'attendre")
	corps.prendre_butin()
	_heros.global_position = ici
	await _images(5)
	_tout_retirer()


func _tester_le_vide() -> void:
	print("-- En l'air, et dans le vide --")
	var navigation := Navigation.pour(current_scene)
	for i in 3600:
		if navigation.est_prete():
			break
		await physics_frame
	for cas: Array in [["à 12 m du sol", Vector3(3, 12, 0)], ["hors de la carte", Vector3(3000, 0, 0)], ["200 m plus haut", Vector3(4, 200, 0)]]:
		var corps := _mort(cas[1], true)
		await _images(20)
		var ou := corps.global_position
		_verifier(ou.distance_to(navigation.point_praticable(ou)) < 3.0, "%s : ramené en %s, là où l'on marche" % [cas[0], ou.round()])
	_tout_retirer()


func _tester_la_carte_quittee() -> void:
	print("-- Carte quittée --")
	_tout_retirer()
	_mort(Vector3(3, 0, 0), true)
	_mort(Vector3(4, 0, 0), false)
	await _images(20)
	await _ouvrir("jeu")
	_verifier(_lignes.size() == 1 and "epee commun ×1" in _lignes[0], "le butin laissé au sol a sa ligne, et lui seul : %s" % [_lignes])


func _tester_les_boss() -> void:
	print("-- Boss et gardiens --")
	var corps := _mort(Vector3(3, 0, 0), true)
	_gardien._corps.erase(corps)
	corps.remove_meta(CorpsAuSol.GARDE)
	corps.duree_cadavre = INF  # corps_boss.gd : jusqu'à la fouille
	_gardien.suivre(corps)
	_verifier(not CorpsAuSol.garde(corps) and corps.duree_cadavre == INF, "un corps qui attend sans limite garde sa règle")
	corps.free()
