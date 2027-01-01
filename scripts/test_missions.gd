extends "res://scripts/test_mur_cassable.gd"
## =============================================================================
## test_missions.gd — Un ennemi vise un coffre, un allié, une porte, et pas seulement le héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_missions.gd
## Dans la cour du château de la carte d'essai, le château cassable forcé : les portes se
## ferment. Code 1 si échec.

const Mission := preload("res://scripts/mission.gd")
const CibleDeMission := preload("res://scripts/cible_de_mission.gd")
const ROUTES := ["mission", "marche_de_vague", "marche_foule"]  # ce que porte « marche » d'ennemi.gd
const CHATEAU := "chateau_cassable"
const DEHORS := Vector3(44, 0.2, -10)
const DANS_LA_COUR := Vector3(74, 0.2, -2)
const LOIN := Vector3(90, 0.2, 20)
const TRES_LOIN := Vector3(20, 0.2, -10)

var _coffre: StaticBody3D
var _cible: Node3D
var _squelette: CharacterBody3D
var _grande: Node3D


func _tout_tester() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	Catalogue.forcer_systeme(CHATEAU, true)
	_tester_ce_que_l_ennemi_lui_demande()
	await _ouvrir("essai")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_grande = get_first_node_in_group(CHATEAU).portes["GrandePorte"]
	await _attendre(Navigation.pour(_joueur).est_prete, 120.0)
	await _tester_il_va_a_sa_cible()
	await _tester_le_heros_le_detourne()
	await _tester_un_coup_le_retourne()
	await _tester_la_suivante()
	await _tester_la_porte_fermee()
	await _tester_heros_mort()


# ennemi.gd lit toutes les routes de la même façon : ce qui manquerait à l'une d'elles
# arrêterait net chaque ennemi qui la suit, à chaque image.
func _tester_ce_que_l_ennemi_lui_demande() -> void:
	print("-- Chaque route a tout ce que l'ennemi lui demande --")
	var noms := {}
	for trouve in RegEx.create_from_string("\\bmarche\\.(\\w+)").search_all(FileAccess.get_file_as_string("res://scripts/ennemi.gd")):
		noms[trouve.get_string(1)] = true
	for route: String in ROUTES:
		var script: GDScript = load("res://scripts/%s.gd" % route)
		var siens := (script.get_script_property_list() + script.get_script_method_list()).map(func(fiche: Dictionary) -> String: return fiche["name"])
		var manquent := noms.keys().filter(func(nom: String) -> bool: return not nom in siens)
		_verifier(noms.has("doit_marcher") and manquent.is_empty(), "%s : %d noms lus, il manque : %s" % [route, noms.size(), manquent])


# Un coffre neuf dans la cour, un squelette neuf en mission, le héros ailleurs.
func _neuf_en_mission(depart: Vector3, heros: Vector3, vie := 60) -> void:
	for vieux: Node in [_squelette, _coffre]:
		if is_instance_valid(vieux):
			vieux.free()
	_personnage.restaurer_tout()
	_joueur.global_position = heros
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()
	_coffre = _boite(DANS_LA_COUR + Vector3.UP * 0.4, Vector3(1.9, 1.2, 1.5))
	_cible = CibleDeMission.poser(_coffre, "le coffre", vie, 1.0)
	_cible.position.y = -0.6
	_squelette = Apparition.creer("squelette_guerrier")
	_squelette.position = depart
	_squelette.set_meta("poste_bulle", true)
	current_scene.add_child(_squelette)
	Mission.donner(_squelette, _cible)
	await _images(5)


func _du_coffre() -> float:
	return Vector2(_squelette.global_position.x - DANS_LA_COUR.x, _squelette.global_position.z - DANS_LA_COUR.z).length()


func _tester_il_va_a_sa_cible() -> void:
	print("-- Il entre dans la cour et frappe le coffre --")
	await _neuf_en_mission(DEHORS, LOIN)
	var coups := []
	_cible.touchee.connect(func(pv: int, de: Node3D) -> void: coups.append([pv, de]))
	var arrive := await _attendre(func() -> bool: return _cible.pv < 60, 25.0)
	_verifier(arrive > 2.0, "parti de la rue, premier coup en %.1f s" % arrive)
	_verifier(_du_coffre() < 4.0 and coups[0][1] == _squelette and _cible.pv == 60 - int(_squelette.degats),
		"à %.1f m, il enlève ses %d points de dégâts" % [_du_coffre(), _squelette.degats])
	_verifier(_personnage.obtenir_pv() == _personnage.obtenir_pv_max(), "le héros, plus loin, n'a rien")
	var avant := coups.size()
	await _images(roundi(_squelette.cadence_attaque * 60.0 * 3.0))
	_verifier(absi(coups.size() - avant - 3) <= 1, "à sa cadence : %d coups en trois temps" % (coups.size() - avant))
	# Entre deux gestes, le lecteur est vide le temps d'une image.
	var vu := await _attendre(func() -> bool: return _squelette.lecteur.current_animation.ends_with(_squelette.anim_attaque), 0.2)
	_verifier(vu >= 0.0, "et on le voit frapper")


func _tester_le_heros_le_detourne() -> void:
	print("-- Le héros tout près --")
	await _neuf_en_mission(DANS_LA_COUR + Vector3(-9, 0, 0), LOIN)
	await _attendre(func() -> bool: return _cible.pv < 60, 15.0)
	_joueur.global_position = _squelette.global_position + Vector3(-3.0, 0.1, 0)
	var vu := await _attendre(func() -> bool: return _squelette.marche.en_poursuite(), 1.0)
	_verifier(vu >= 0.0, "à 3 m, il s'en prend au héros")
	var blesse := await _attendre(func() -> bool: return _personnage.obtenir_pv() < _personnage.obtenir_pv_max(), 6.0)
	_verifier(blesse >= 0.0, "et le frappe")
	var pv: int = _cible.pv
	_joueur.global_position = LOIN
	var revenu := await _attendre(func() -> bool: return _cible.pv < pv, 12.0)
	_verifier(revenu >= 0.0, "le héros parti, il revient au coffre (%.1f s)" % revenu)


func _tester_un_coup_le_retourne() -> void:
	print("-- Un coup reçu de loin --")
	await _neuf_en_mission(DANS_LA_COUR + Vector3(-9, 0, 0), DANS_LA_COUR + Vector3(0, 0, 13), 5000)
	await _attendre(func() -> bool: return _cible.pv < 5000, 15.0)
	_squelette.subir_degats(1)
	await _images(3)
	_verifier(_squelette.marche.en_poursuite(), "frappé à 13 m, il se retourne contre le héros")
	# Trop loin pour qu'il le rejoigne avant la fin de sa rancune.
	_joueur.global_position = TRES_LOIN
	var rancune: float = _squelette.marche.reglages["rancune_s"]
	var fini := await _attendre(func() -> bool: return not _squelette.marche.en_poursuite(), rancune + 2.0)
	_verifier(absf(fini - rancune) < 0.5, "sa rancune dure %.1f s, puis il retourne au coffre" % fini)


func _tester_la_suivante() -> void:
	print("-- Le coffre détruit --")
	await _neuf_en_mission(DANS_LA_COUR + Vector3(-6, 0, 0), LOIN, 5)
	var autre := _boite(DANS_LA_COUR + Vector3(0, 0.4, 8), Vector3.ONE)
	var seconde: Node3D = CibleDeMission.poser(autre, "un allié", 5, 0.5)
	_squelette.marche.suivante = func(_lui: Node) -> Node3D: return seconde if is_instance_valid(seconde) and seconde.est_debout() else null
	var detruit := []
	_cible.detruite.connect(func(de: Node3D) -> void: detruit.append(de))
	var tombe := await _attendre(func() -> bool: return not _cible.est_debout(), 15.0)
	_verifier(tombe >= 0.0 and detruit == [_squelette], "détruit : dit une fois, et par qui")
	_verifier(await _attendre(func() -> bool: return not seconde.est_debout(), 15.0) >= 0.0, "il passe à la suivante")
	await _images(5)
	_verifier(_squelette.marche.en_poursuite() and _squelette.etat != _squelette.Etat.MARCHE, "plus rien à frapper : il s'en prend au héros")
	autre.free()


func _tester_la_porte_fermee() -> void:
	print("-- La grande porte fermée sur son chemin --")
	_joueur.global_position = LOIN
	await _images(3)
	_grande.basculer()
	await _attendre(func() -> bool: return not _grande._mouvement.is_running(), 3.0)
	_grande.reglages = _grande.reglages.merged({"tient_s": 3.0}, true)
	var fermees: Array = get_first_node_in_group(CHATEAU).portes.values().filter(func(p: Node) -> bool: return p != _grande)
	for porte: Node3D in fermees:
		porte.basculer()
		await _attendre(func() -> bool: return not porte._mouvement.is_running(), 3.0)
	await _neuf_en_mission(DEHORS, LOIN)
	var enfoncee := await _attendre(func() -> bool: return _grande.est_perce(), 20.0)
	_verifier(enfoncee >= 0.0, "il l'enfonce en %.1f s, héros loin de là" % enfoncee)
	_verifier(await _attendre(func() -> bool: return _cible.pv < 60, 20.0) >= 0.0, "puis il va au coffre")
	for porte: Node3D in fermees + [_grande]:
		porte.reparer()


func _tester_heros_mort() -> void:
	print("-- Le héros mort --")
	await _neuf_en_mission(DANS_LA_COUR + Vector3(-9, 0, 0), DANS_LA_COUR + Vector3(-9, 0, 3), 5000)
	await _attendre(func() -> bool: return _squelette.marche.en_poursuite(), 3.0)
	_joueur.get_node("CombatJoueur").tuer(true, "essai")
	var pv: int = _cible.pv
	_verifier(await _attendre(func() -> bool: return _cible.pv < pv, 15.0) >= 0.0, "il continue sa mission")
