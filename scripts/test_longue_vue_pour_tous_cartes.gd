extends "res://scripts/test_longue_vue_pour_tous.gd"
## =============================================================================
## test_longue_vue_pour_tous_cartes.gd — La longue-vue simple sur toutes nos cartes,
## dans la découverte, et à la quête 14
## =============================================================================
##   godot --headless --path . -s res://scripts/test_longue_vue_pour_tous_cartes.gd
## La version des joueurs, partout où l'on peut jouer (cartes.gd, une carte neuve y entre seule).
## Jeanzantest, la carte du game designer, ne change pas : ni don, ni refus.

const PartieDecouverte := preload("res://scripts/partie_decouverte.gd")
const DECOUVERTE := "user://test_coffre_decouverte"
const PAS_ICI := "jeanzantest"


func _lancer() -> void:
	_preparer("user://test_longue_vue_pour_tous_cartes.cfg")
	_joueurs(true)
	await _tester_la_quete_14()
	for carte: String in Cartes.CARTES:
		if carte != PAS_ICI:
			await _tester_la_carte(carte)
	await _tester_jeanzantest()
	await _tester_la_decouverte()
	_finir()


func _tester_la_carte(carte: String) -> void:
	print("\n-- %s --" % Cartes.CARTES[carte]["nom"])
	await _rouvrir({"version": 5, "compte": {}}, carte)
	_une_seule("au sac", "%s, héros neuf" % carte)
	await _rouvrir({}, carte)
	_une_seule("au sac", "%s, rouverte" % carte)
	await _rouvrir(_partie({VUE: 1}), carte)
	_une_seule("au sac", "%s, une partie d'avant avec la divine" % carte)
	_verifier(_joueur.prendre_la_longue_vue() and _joueur.longue_vue_en_main, "%s : elle se prend en main" % carte)
	for i in 120:  # posé au sol, et la carte a fini de s'ouvrir
		await physics_frame
	var vue: Node = _scene.get_node("LongueVue")
	vue.ouvrir()
	_verifier(vue.est_ouverte() and paused and not _scene.get_node("Player/VolMJ").permis, "%s : elle regarde au loin, sans le vol" % carte)
	vue.fermer()
	await _images()
	_joueur.tenir_la_longue_vue(false)


func _tester_jeanzantest() -> void:
	print("\n-- Jeanzantest : rien ne change --")
	for cas: Array in [["un héros neuf", {"version": 5, "compte": {}}], ["une partie", _partie({"epee:rare": 1})], ["avec la divine", _partie({VUE: 1})]]:
		var ecrites := []
		for joueurs: bool in [false, true]:
			_joueurs(joueurs)
			await _rouvrir(cas[1].duplicate(true), PAS_ICI)
			ecrites.append([_joueur.inventaire.vers_dictionnaire(), _perso().equipement.vers_dictionnaire(), _joueur.cadeaux])
			_verifier(not _lignes.any(func(l: String) -> bool: return l.begins_with("[longue_vue]")) and _en_tout(COMMUNE) == 0,
				"%s, %s : ni don, ni refus" % [cas[0], "chez les joueurs" if joueurs else "chez nous"])
		_verifier(ecrites[0] == ecrites[1], "%s : le même sac dans les deux versions" % cas[0])
	_joueurs(true)


func _tester_la_decouverte() -> void:
	print("\n-- La découverte guidée --")
	DirAccess.make_dir_recursive_absolute(DECOUVERTE)
	for fichier in DirAccess.get_files_at(DECOUVERTE):
		DirAccess.remove_absolute(DECOUVERTE.path_join(fichier))
	PartieDecouverte.dossier = DECOUVERTE
	Catalogue.choisir_reglages("essai")
	_joueur.reinitialiser()
	_auto.coffre.vider()
	_auto.au_sol = []
	_auto._automatique = true
	_auto._autre_chemin = CHEMIN
	PartieDecouverte.commencer()
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	await _attendre_la_carte(false)
	for i in 60:
		await process_frame
	var guide := get_first_node_in_group("decouverte")
	_verifier(guide != null, "elle est ouverte")
	_une_seule("au sac", "premier chapitre")
	if guide != null:
		guide.aller_au_chapitre(guide.chapitre)
		for i in 10:
			await process_frame
		_une_seule("au sac", "chapitre recommencé")
	_auto._automatique = false
	PartieDecouverte.finir()


# --- La quête 14 ------------------------------------------------------------------

func _d():
	return root.get_node("Histoire").deroulement


func _poser(x: float, z: float) -> void:
	var heros: CharacterBody3D = _scene.get_node("Player")
	var rayon := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -20.0, z))
	rayon.exclude = [heros.get_rid()]
	var touche := heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	heros.velocity = Vector3.ZERO
	heros.global_position = Vector3(x, touche["position"].y + 0.1 if not touche.is_empty() else 5.0, z)
	heros.reset_physics_interpolation()
	for i in 30:
		await physics_frame


func _regarder() -> void:
	if not _joueur.longue_vue_en_main:
		await _touche_v(true)
		await _touche_v(false)
	var vue: Node = _scene.get_node("LongueVue")
	vue.ouvrir()
	await _images()
	vue.fermer()
	await _images()


func _tester_la_quete_14() -> void:
	print("\n-- Quête 14 : il se sert de la sienne au bord du lac --")
	await _rouvrir({"version": 5, "compte": {}})
	_perso().immortel = true
	for i in 120:
		await physics_frame
	_d().preparer(14)
	_d().relancer()
	_verifier(_d().etape_en_cours().get("id", "") == "longue_vue", "l'étape est là")
	_une_seule("au sac", "au début de la quête 14")
	await _poser(0.0, 150.0)
	await _regarder()
	_verifier(_au_journal("visée ouverte") and _d().etape_en_cours().get("id", "") == "longue_vue", "loin du lac, regarder ne compte pas")
	await _poser(62.0, -100.0)
	await _regarder()
	_verifier(_d().etape_en_cours().get("id", "") == "vorndrak", "au bord du lac, avec la sienne : l'étape est faite (%s)" % _d().etape_en_cours().get("id", ""))
	_une_seule("à sa place", "après l'étape, rien de plus dans le sac")

	print("\n-- Quête 14, sans longue-vue --")
	_joueur.desequiper(VUE)
	_joueur.inventaire.retirer(COMMUNE)
	_verifier(_en_tout(COMMUNE) == 0, "il ne l'a plus")
	_d().preparer(14)
	_d().relancer()
	await _poser(62.0, -100.0)
	for i in 60 * 45:
		await physics_frame
		if _d().etape_en_cours().get("id", "") != "longue_vue":
			break
	_verifier(_d().etape_en_cours().get("id", "") == "vorndrak", "resté au lac : l'histoire continue sans elle (%s)" % _d().etape_en_cours().get("id", ""))
	_perso().immortel = false
