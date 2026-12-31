extends SceneTree
## =============================================================================
## test_pluie_d_etoiles.gd — L'étoile : où et quand elle tombe, son gardien, son métal
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_pluie_d_etoiles.gd
## Sur la vraie carte d'essai. Les coups du gardien : test_gardien_etoile.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const ScriptSauvegarde := preload("res://scripts/sauvegarde.gd")
const Horloge := preload("res://scripts/horloge_du_monde.gd")
const CHEMIN := "user://test_pluie_d_etoiles.json"
const DEPARTS := [Vector3(-90.0, 0.0, 60.0), Vector3(-100.0, 0.0, -70.0), Vector3(20.0, 0.0, 140.0), Vector3(-40.0, 0.0, -150.0), Vector3(0.0, 0.0, 0.0)]
const FER := "fer_etoile"
const ETOILES := "etoiles"  # son nom dans horloge_du_monde.json

var _echecs := 0
var _scene: Node
var _heros: CharacterBody3D
var _joueur: Node
var _pluie: Node3D
var _carnet: Node


class FausseVague extends Node:
	func en_cours() -> bool:
		return true


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== La pluie d'étoiles ===")
	_joueur = root.get_node("Joueur")
	await _cartes()
	_scene = current_scene
	_heros = _scene.get_node("Player")
	_pluie = _scene.get_node("Essais/PluieDEtoiles")
	_pluie.tirage.seed = 7
	_scene.get_node("Essais/Meteorites").set_physics_process(false)  # aucune météorite de hasard
	_ouvrir_le_journal()
	_au_repos()
	await _attendre_les_chemins()
	_endroits_refuses()
	await _maison()
	await _hasard()
	await _pas_maintenant()
	await _chute()
	await _reveil()
	await _metal()
	_sauvegarde()
	await _personne()
	await _a_l_horloge()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _cartes() -> void:
	var scenes := {"jeu": Cartes.CARTES["jeu"]["scene"], "essai": Cartes.CARTES["essai"]["scene"]}
	for carte: String in scenes:
		var chemin: String = scenes[carte]
		change_scene_to_file(chemin)
		while current_scene == null or current_scene.scene_file_path != chemin:
			await process_frame
		await _images(5)
		var allumee := get_nodes_in_group("pluie_d_etoiles").size() == 1
		_verifier(allumee == (carte == "essai") and ("/etoile " in " ".join(Commandes.lister())) == allumee,
			"carte %s : %s" % [carte, "allumée, avec /etoile" if carte == "essai" else "éteinte"])


func _au_repos() -> void:
	var entre: Array = _pluie.reglages()["entre_s"]
	_verifier(_pluie.prochaine_dans() > float(entre[0]) - 5.0 and _pluie.prochaine_dans() <= float(entre[1]),
		"la première est prévue dans %.0f s" % _pluie.prochaine_dans())
	_verifier(not _pluie.is_processing() and not _pluie.is_physics_processing() and _pluie._ronde.is_stopped()
		and _pluie.get_child_count() == 2, "d'ici là, rien ne calcule : une seule minuterie")


func _attendre_les_chemins() -> void:
	var navigation := Navigation.pour(_pluie)
	for i in 3600:
		if navigation.est_prete():
			break
		await physics_frame
	_verifier(navigation.est_prete(), "la carte des chemins est prête")


func _endroits_refuses() -> void:
	for cas: Array in [["le départ", Vector3.ZERO], ["la cour du château", Vector3(80.0, 0.0, 0.0)], ["le lac", Vector3(100.0, 0.0, -105.0)],
			["la mer à venir", Vector3(-150.0, 0.0, 60.0)], ["le départ de la marche", Vector3(-20.0, 0.0, 170.0)], ["la voie du train", Vector3(104.0, 0.0, 120.0)], ["le bord de la carte", Vector3(-230.0, 0.0, 10.0)]]:
		_verifier(_pluie.refus(_au_sol(cas[1]), []) != "", "%s : refusé (%s)" % [cas[0], _pluie.refus(_au_sol(cas[1]), [])])
	# Un chemin peint sur le sol : le premier point rouge loin de tout ce qui refuse déjà.
	var routes: RefCounted = _pluie._les_routes()
	var sur_route := Vector3.INF
	for x in range(-110, 210, 4):
		for z in range(-200, 200, 4):
			var ici := Vector2(x, z)
			if ici.length() > 85.0 and ici.distance_to(Vector2(90.0, 0.0)) > 95.0 and routes.deborde(ici, 1.0):
				sur_route = Vector3(x, 0.0, z)
	_verifier(sur_route != Vector3.INF, "l'image du sol donne des chemins, dont un en %s" % sur_route)
	if sur_route != Vector3.INF:
		_verifier(_pluie.refus(_au_sol(sur_route), []) == "sur un chemin", "sur ce chemin : refusé (%s)" % _pluie.refus(_au_sol(sur_route), []))
	var poste: Vector3 = _scene.get_node("BulleEnnemis").obtenir_postes()[10]["position"]
	_verifier(_pluie.refus(_au_sol(poste + Vector3(5.0, 0.0, 0.0))) != "", "à côté d'un poste d'ennemis : refusé")


# Un endroit permis ne l'est plus dès qu'un mur s'y trouve.
func _maison() -> void:
	await _poser(DEPARTS[0])
	var ou: Variant = _pluie.chercher(_heros.global_position)
	_verifier(ou != null, "un endroit libre est trouvé")
	if ou == null:
		return
	var mur := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(4.0, 3.0, 0.3)
	mur.add_child(forme)
	mur.position = ou + Vector3(7.0, 1.5, 0.0)
	_scene.add_child(mur)
	await _images(3)
	_verifier(_pluie.refus(ou, []) == "trop près d'un mur ou d'un rocher", "un mur de maison à 7 m : refusé")
	mur.free()
	await _images(3)
	_verifier(_pluie.refus(ou, []) == "", "le mur parti : permis")


# Cent tirages, chacun contrôlé ici sans les fonctions du script.
func _hasard() -> void:
	var trouves := 0
	var tirages := 0
	var fautes := PackedStringArray()
	var temps := 0
	for depart: Vector3 in DEPARTS:
		await _poser(depart)
		for i in 20:
			tirages += 1
			var debut := Time.get_ticks_usec()
			var ou: Variant = _pluie.chercher(_heros.global_position)
			temps = maxi(temps, Time.get_ticks_usec() - debut)
			if ou == null:
				continue
			trouves += 1
			var loin := Vector2(ou.x - _heros.global_position.x, ou.z - _heros.global_position.z).length()
			if loin < 40.0 or loin > 96.0:
				fautes.append("à %.0f m du héros" % loin)
			if _pluie._les_routes().deborde(Vector2(ou.x, ou.z), 5.0):
				fautes.append("sur un chemin %s" % ou)
			if ou.y < -0.4:
				fautes.append("dans l'eau %s" % ou)
			if Vector2(ou.x, ou.z).length() < 70.0 or Vector2(ou.x - 90.0, ou.z).length() < 80.0:
				fautes.append("près du départ ou du château %s" % ou)
			for poste: Dictionary in _scene.get_node("BulleEnnemis").obtenir_postes():
				if poste["position"].distance_to(ou) < 28.0:
					fautes.append("près d'un ennemi %s" % ou)
			var regard := PhysicsRayQueryParameters3D.create(ou + Vector3.UP * 40.0, ou + Vector3.DOWN)
			var touche := root.get_world_3d().direct_space_state.intersect_ray(regard)
			if touche.is_empty() or absf(touche["position"].y - ou.y) > 0.3:
				fautes.append("quelque chose au-dessus %s" % ou)
	_verifier(fautes.is_empty(), "aucune sur un ennemi, dans l'eau, sous un toit ou près du château %s" % [fautes.slice(0, 5)])
	_verifier(trouves >= tirages * 0.6, "%d endroits trouvés sur %d" % [trouves, tirages])
	print("        la recherche la plus longue : %.1f ms" % (temps / 1000.0))


func _pas_maintenant() -> void:
	await _poser(DEPARTS[0])
	_calmer()
	_verifier(_pluie.pourquoi_pas(_heros) == "", "héros tranquille : c'est le moment")
	var vague := FausseVague.new()
	vague.add_to_group("vagues")
	_scene.add_child(vague)
	_pluie._heure.stop()
	_pluie._c_est_l_heure()
	_verifier(not _pluie.en_cours() and _pluie.prochaine_dans() > 0.0 and _pluie.prochaine_dans() <= 20.0, "pendant une vague : elle attend, et réessaie")
	_verifier("[étoile] attend : une vague" in _journal() and Commandes.executer("/etoile") == "Pas d'étoile maintenant : une vague.", "le journal et la commande disent pourquoi")
	vague.free()
	_heros.get_node("Regeneration").signaler_combat()
	_verifier(_pluie.pourquoi_pas(_heros) == "un combat", "en plein combat : non plus")
	_calmer()
	_heros.global_position.y += 60.0
	_verifier(_pluie.pourquoi_pas(_heros) != "", "en plein vol : non plus")


func _chute() -> void:
	await _poser(DEPARTS[0])
	_calmer()
	var reponse := Commandes.executer("/etoile")
	_verifier(reponse.begins_with("Une étoile tombe, ") and _pluie.en_cours(), "/etoile : %s" % reponse)
	_verifier("déjà là" in Commandes.executer("/etoile"), "une seule à la fois")
	_verifier(_pluie.prochaine_dans() == 0.0, "la suivante attendra que celle-ci finisse")
	await _images(3)
	var rocher: Node3D = _pluie.chute.find_child("Rocher", true, false)
	_verifier(rocher.global_position.distance_to(_pluie.point) > 300.0, "elle arrive de %.0f m" % rocher.global_position.distance_to(_pluie.point))
	var pv: int = _joueur.personnage.obtenir_pv()
	var images := 3
	while _pluie.etape == _pluie.Etape.CHUTE and images < 900:
		await physics_frame
		images += 1
	_verifier(absf(images / 60.0 - float(_pluie.reglages()["chute"]["annonce_s"])) < 0.2, "elle touche le sol après %.1f s" % (images / 60.0))
	_verifier(_joueur.personnage.obtenir_pv() >= pv, "sans blesser le héros")
	_verifier(_pluie.chute.global_position.distance_to(_pluie.point) < 0.01 and _pluie.chute.find_child("Cratere", true, false) != null, "au bon endroit, et le cratère est là")
	await _images(60)
	_verifier(not is_instance_valid(_pluie.gardien), "personne tant que le héros est loin")


func _reveil() -> void:
	await _poser(_pluie.point + Vector3(10.0, 0.0, 0.0))
	await _images(20)
	_verifier(is_instance_valid(_pluie.gardien) and _pluie.gardien.id_pnj == "gardien_etoile", "le héros approche : le gardien sort")
	await _images(int(float(_pluie.gardien.reglage["sortie_s"]) * 60.0) + 10)
	_verifier(_pluie.gardien.est_sorti() and _pluie.gardien.global_position.distance_to(_pluie.point) < 4.0, "debout dans son cratère")
	_verifier(_pluie.etape == _pluie.Etape.COMBAT, "le combat commence")


func _metal() -> void:
	var gardien: CharacterBody3D = _pluie.gardien
	_joueur.personnage.immortel = true
	gardien.subir_degats(gardien.pv_max * 2)
	_verifier(not gardien.est_vivant() and gardien.butin.get("id", "") == FER, "mort, il porte du fer d'étoile")
	_verifier("[étoile] gardien vaincu en" in _journal(), "le journal le dit")
	await _poser(gardien.global_position + Vector3(1.5, 0.0, 0.0))
	var avant: int = _joueur.inventaire.compter(FER)
	_scene.get_node("ButinJoueur").fouiller_autour()
	var pris: int = _joueur.inventaire.compter(FER) - avant
	var nombre: Array = _pluie.reglages()["fer"]["nombre"]
	_verifier(pris >= int(nombre[0]) and pris <= int(nombre[1]), "fouillé : %d dans le sac" % pris)
	_verifier(Catalogue.obtenir_objet(FER)["type"] in Catalogue.reglages_marchand()["tout_vendre_garde"], "« Tout vendre » le laisse dans le sac")
	var images := 0
	while _pluie.en_cours() and images < 60 * 60:
		await physics_frame
		images += 1
	_verifier(not _pluie.en_cours() and _pluie.prochaine_dans() > 400.0, "le corps parti après %.0f s, la suivante est prévue" % (images / 60.0))
	await _images(60 * 9)
	_verifier(_scene.find_children("Etoile*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.has_method("dans_la_zone")).is_empty(), "et le cratère s'est effacé")
	_joueur.personnage.immortel = false


func _sauvegarde() -> void:
	var avant: int = _joueur.inventaire.compter(FER)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHEMIN))
	var auto: Node = ScriptSauvegarde.new()
	auto.chemin = CHEMIN
	_verifier(auto.sauvegarder(Vector3.ZERO, _joueur), "partie de test écrite")
	_joueur.reinitialiser()
	_verifier(_joueur.inventaire.compter(FER) == 0, "partie neuve : plus de fer")
	auto.charger(_joueur)
	_verifier(avant > 0 and _joueur.inventaire.compter(FER) == avant, "relue : %d fers d'étoile, comme avant" % _joueur.inventaire.compter(FER))
	auto.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CHEMIN))


func _personne() -> void:
	await _poser(DEPARTS[1])
	_calmer()
	Commandes.executer("/etoile")
	while _pluie.etape == _pluie.Etape.CHUTE:
		await physics_frame
	_verifier(_pluie.etape == _pluie.Etape.CRATERE, "une deuxième étoile attend")
	_pluie._temps = float(_pluie.reglages()["reste_s"])
	await _images(30)
	_verifier(not _pluie.en_cours() and "[étoile] éteinte en" in _journal(), "personne n'est venu : elle s'éteint")


# Sur la carte d'essai, l'horloge du monde dit l'heure : sans signes, sans message.
func _a_l_horloge() -> void:
	Horloge.imposee = 1
	var horloge: Node = Horloge.de(_pluie)
	# Elle s'est mise à tourner après le chargement : personne n'a rappelé l'étoile.
	_verifier(_pluie._horloge == null and horloge.appeler(ETOILES) == "", "l'horloge part en cours de jeu, une étoile vient")
	await _images(30)
	_verifier(horloge.etat(ETOILES) == Horloge.ATTENTE and _pluie._horloge == horloge, "l'étoile la finit : elle ne bloque pas les vagues ni les dragons")
	_pluie._ecouter_l_horloge()
	_verifier(_pluie._horloge == horloge and _pluie.prochaine_dans() == 0.0, "l'horloge dit l'heure, plus sa minuterie")
	await _poser(DEPARTS[0])
	_calmer()
	_verifier(not _joueur.histoire.sait(_pluie.FIN_DE_L_HISTOIRE) and horloge.appeler(ETOILES) == "", "son heure vient en pleine histoire")
	await _images(30)
	_verifier(not _pluie.en_cours() and horloge.etat(ETOILES) == Horloge.ATTENTE and "l'histoire n'est pas finie" in _journal(),
		"tant que l'histoire dure, aucune ne tombe")
	_joueur.histoire.noter(_pluie.FIN_DE_L_HISTOIRE)
	var raison: String = horloge.appeler(ETOILES)
	var images := 0
	while not _pluie.en_cours() and images < 120:
		await physics_frame
		images += 1
	_verifier(raison == "" and _pluie.en_cours() and horloge.etat(ETOILES) == Horloge.LA,
		"son heure venue, elle tombe aussitôt (%.1f s) %s" % [images / 60.0, raison])
	_verifier(float(horloge.reglages["evenements"][ETOILES]["signes_s"]) == 0.0, "sans signes : rien ne la précède")
	_pluie._finir("éteinte")
	_verifier(horloge.etat(ETOILES) == Horloge.ATTENTE, "finie, l'horloge prévoit la suivante")
	Horloge.imposee = 0


# --- Aides ------------------------------------------------------------------------------

func _au_sol(point: Vector3) -> Vector3:
	var sol: Variant = PlaceDeCombat.terrain(_pluie, Vector3(point.x, 60.0, point.z))
	return Vector3(point.x, sol if sol != null else 0.0, point.z)


func _poser(point: Vector3) -> void:
	_heros.global_position = _au_sol(point) + Vector3.UP * 0.1
	_heros.velocity = Vector3.ZERO
	await _images(10)


func _calmer() -> void:
	_heros.get_node("Regeneration")._temps_calme = 100.0


func _ouvrir_le_journal() -> void:
	_carnet = load("res://scripts/debug_log.gd").new()
	_carnet.nb_logs_a_conserver = 0  # n'efface aucun ancien fichier
	_carnet.verbosite = "minimal"
	root.add_child(_carnet)
	root.get_node("Debug")._modules["log"] = _carnet


func _journal() -> String:
	return FileAccess.get_file_as_string(_carnet._chemin_fichier)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)
