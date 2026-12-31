extends "res://scripts/test_elephant.gd"
## =============================================================================
## test_points_tenus.gd — Un camp : l'alerte, le chef, le coffre, la reprise
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_points_tenus.gd
## Carte d'essai, système « camps » (allumé là, éteint ailleurs). Code 1 si échec.

const PointsTenus := preload("res://scripts/points_tenus.gd")
const CoffreDeCamp := preload("res://scripts/coffre_de_camp.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Butin := preload("res://scripts/butin.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const CHEMIN := "user://test_points_tenus.json"
const GUETTEUR := "camp_ouest_0"
const AUTRE_GUETTEUR := "camp_ouest_1"
const CHEF := "camp_ouest_8"

var _points: Node3D
var _camp: Dictionary
var _bulle: Node
var _lignes: Array[String] = []


func _tout_tester() -> void:
	var auto := root.get_node("Sauvegarde")
	auto.actif = false
	_personnage = root.get_node("Joueur").personnage
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	print("-- Éteint : rien ne change --")
	for carte in ["jeu", "essai"]:
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		Catalogue.forcer_systeme("camps", false)  # allumé sur la carte d'essai : éteint pour le témoin
		await _ouvrir(carte)
		_verifier(get_nodes_in_group(PointsTenus.GROUPE).is_empty() and _noms().has("Poste007"), "carte « %s » : aucun camp, les postes de la plaine sont là" % carte)
	var avant := _noms().size()

	print("-- Carte d'essai, système allumé --")
	Catalogue.forcer_systeme("camps", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	await _ouvrir_le_camp()
	_verifier(_noms().size() == avant, "autant d'ennemis qu'avant sur la carte : %d" % avant)
	_tester_la_place()
	await _tester_alerte_arretee()
	await _tester_alerte_donnee()
	await _tester_le_calme()
	await _tester_la_prise()
	_tester_le_coffre()
	await _tester_la_sauvegarde()
	await _tester_la_reprise()
	_tester_les_lignes()
	await _tester_le_grand_siege()


# Une carte sans postes d'ennemis : le système allumé n'y installe rien, et le dit.
func _tester_le_grand_siege() -> void:
	print("-- Le grand siège, sans postes d'ennemis --")
	Catalogue.choisir_reglages(Cartes.CARTES["grand_siege"]["reglages"])
	Catalogue.forcer_systeme("camps", true)
	_lignes.clear()
	await _ouvrir("grand_siege")
	_verifier(get_first_node_in_group("postes_ennemis") == null, "cette carte n'a pas de postes d'ennemis")
	_verifier(get_nodes_in_group(PointsTenus.GROUPE).is_empty() and current_scene.find_child("PointsTenus", true, false) != null,
		"le camp est posé, mais n'installe rien")
	_verifier(_lignes.any(func(l: String) -> bool: return "aucun camp" in l), "et l'écrit au journal")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])


func _ouvrir_le_camp() -> void:
	await _ouvrir("essai")
	_personnage.invulnerable = true
	_points = get_first_node_in_group(PointsTenus.GROUPE)
	_camp = _points.camps[0]
	_bulle = _bulle_de_la_carte()


func _bulle_de_la_carte() -> Node:
	return get_first_node_in_group("postes_ennemis")


func _noms() -> Array:
	return _bulle_de_la_carte()._postes.map(func(p) -> String: return String(p.nom))


# À x et z mètres du centre du camp.
func _aller(x: float, z: float) -> void:
	_joueur.global_position = _points._place(_camp, x, z) + Vector3.UP * 0.1
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


# Tous les ennemis du camp dans la scène : la bulle en crée un par image.
func _faire_apparaitre() -> void:
	_bulle.set_physics_process(true)
	await _images(40)
	_bulle.set_physics_process(false)


func _membres() -> Array:
	return _camp["membres"].keys().map(_bulle.noeud_de).filter(func(e) -> bool: return e != null)


func _tester_la_place() -> void:
	var manquants: Array = _camp["remplace"].filter(func(nom: String) -> bool: return nom in _noms())
	_verifier(manquants.is_empty() and _camp["remplace"].size() == _camp["ennemis"].size(),
		"neuf ennemis du camp pour neuf postes retirés")
	var plus_haut := -INF
	var plus_bas := INF
	for corps: Node in _points.get_children():
		if corps is StaticBody3D:
			plus_haut = maxf(plus_haut, corps.global_position.y)
			plus_bas = minf(plus_bas, corps.global_position.y)
	# Le terrain monte doucement d'ouest en est : 1,7 m sur une vingtaine de mètres.
	_verifier(plus_haut - plus_bas < 2.0 and plus_bas > PlaceDeCombat.NIVEAU_EAU + 0.1,
		"tentes, feu, bannière et coffre au sec, sur une pente douce : de %.1f à %.1f m" % [plus_bas, plus_haut])
	var places: Array = _camp["membres"].keys().map(func(nom: String) -> Vector3: return _bulle._poste(nom).transforme.origin)
	var genes := places.filter(func(p: Vector3) -> bool: return _points.get_children().any(func(c: Node) -> bool:
		return c is StaticBody3D and c.global_position.distance_to(p) < 1.2))
	_verifier(genes.is_empty(), "aucun ennemi dans une tente ni dans le feu")
	_verifier(_points.obtenir_points() == [{"position": _camp["centre_3d"], "nom": "Le camp de l'ouest", "tenu": true}],
		"la carte connaît le camp")


func _tester_alerte_arretee() -> void:
	print("-- Un guetteur sonne, on le frappe --")
	_aller(45.0, -5.0)
	await _faire_apparaitre()
	_verifier(_membres().size() == 9, "les neuf sont là de près : %d" % _membres().size())
	var guetteur: CharacterBody3D = _bulle.noeud_de(GUETTEUR)
	_aller(26.0, -5.0)
	var vu := await _attendre(func() -> bool: return _camp["cor"] >= 0.0, 2.0)
	_verifier(vu >= 0.0 and _camp["sonneur"] == guetteur, "il voit le héros à 12 m et sonne")
	var ici := guetteur.global_position
	await _images(60)
	_verifier(guetteur.danse() and guetteur.global_position.distance_to(ici) < 0.2 and guetteur.has_node("Souffle"),
		"il s'arrête, les bras levés, son souffle au-dessus de lui")
	_verifier(guetteur.lecteur.is_playing() and guetteur.lecteur.current_animation.ends_with(PointsTenus.GESTE_DU_COR),
		"son geste se joue : %s" % guetteur.lecteur.current_animation)
	guetteur.subir_degats(1)
	_verifier(_camp["cor"] < 0.0 and not _camp["alerte"] and not guetteur.danse(), "un coup suffit : alerte arrêtée")
	await _images(int((float(_points.reglages["cor_s"]) + 1.0) * 60.0))
	_verifier(not _camp["alerte"] and _camp["cor"] < 0.0, "il ne sonne pas une seconde fois : il se bat")
	guetteur.subir_degats(99999)
	await _images(2)


func _tester_alerte_donnee() -> void:
	print("-- L'autre guetteur va au bout --")
	_aller(23.0, 9.0)
	var sonne := await _attendre(func() -> bool: return _camp["alerte"], 6.0)
	_verifier(sonne >= float(_points.reglages["cor_s"]) - 0.1 and _camp["sonneur"] == null,
		"alerte donnée après %.1f s" % sonne)
	var renforts: Array = _camp["renforts_venus"]
	_verifier(renforts.size() == 4 and renforts.all(func(e: Node3D) -> bool:
		return e.global_position.x < _camp["centre_3d"].x - 15.0), "quatre renforts, du côté opposé au héros")
	await _images(5)
	var calmes := (_membres() + renforts).filter(func(e: CharacterBody3D) -> bool:
		return e.est_vivant() and e.etat in [e.Etat.REPOS, e.Etat.RETOUR])
	_verifier(calmes.is_empty(), "tous arrivent : %d restent sur place" % calmes.size())


func _tester_le_calme() -> void:
	print("-- Le héros s'en va --")
	_aller(120.0, 0.0)
	for ennemi: CharacterBody3D in _membres() + _camp["renforts_venus"]:
		ennemi.oublier_joueur()  # comme à la mort du héros : sans attendre qu'ils se lassent
	var calme := await _attendre(func() -> bool: return not _camp["alerte"], 60.0)
	var agites: Array = (_membres() + _camp["renforts_venus"]).filter(func(e) -> bool:
		return is_instance_valid(e) and e.est_vivant() and e.etat != e.Etat.REPOS).map(func(e: CharacterBody3D) -> String:
			return "%s état %d à %.0f m de son poste" % [e.name, e.etat, Bulle.distance_a_plat(e.global_position, e.poste)])
	_verifier(calme >= 0.0 and _camp["renforts_venus"].is_empty() and _camp["tenu"],
		"chacun rentre, les renforts repartent, le camp guette de nouveau (%.0f s ; pas encore calmes : %s)" % [calme, agites])


func _tester_la_prise() -> void:
	print("-- Le chef --")
	var coffre: StaticBody3D = _camp["coffre_3d"]
	_verifier(coffre.clic_droit() and coffre.etat == CoffreDeCamp.Etat.GARDE and not coffre.fenetre.est_ouverte(),
		"le coffre reste fermé tant que le chef est debout")
	var chef: CharacterBody3D = _bulle.noeud_de(CHEF)
	var garde: CharacterBody3D = _bulle.noeud_de("camp_ouest_2")
	_verifier(chef.personnage.obtenir_nom() == "Le chef du camp" and chef.pv_max > garde.pv_max * 2,
		"plus solide que ses hommes : %d points de vie contre %d" % [chef.pv_max, garde.pv_max])
	_aller(8.0, 0.0)
	await _images(10)
	chef.subir_degats(9999999)
	await _images(2)
	_verifier(not _camp["tenu"] and coffre.etat == CoffreDeCamp.Etat.OUVRABLE and not _camp["alerte"], "le chef mort, le camp est pris")
	_verifier(garde._fuit and garde.etat == garde.Etat.RETOUR, "les autres s'enfuient")
	var loin := garde.global_position.distance_to(_joueur.global_position)
	garde.subir_degats(1)
	garde.provoquer(5.0)
	await _images(180)  # frappé, il bronche un instant (règle de main), puis reprend sa fuite
	_verifier(garde.etat == garde.Etat.RETOUR and garde.global_position.distance_to(_joueur.global_position) > loin + 5.0,
		"frappé dans le dos, il ne se retourne pas : à %.0f m, puis %.0f (état %d, vitesse %s, but à %.0f m, route de %d points)" % [loin,
		garde.global_position.distance_to(_joueur.global_position), garde.etat, garde.velocity,
		Bulle.distance_a_plat(garde.global_position, garde.poste), garde._chemin.size()])
	var restent := await _attendre(func() -> bool:
		return not _membres().any(func(e: CharacterBody3D) -> bool: return e.est_vivant()), 10.0)
	_verifier(restent >= 0.0 and is_instance_valid(chef), "ils disparaissent ; le corps du chef reste, avec son butin")
	_verifier(_camp["banniere_3d"].rotation_degrees.x > float(_points.reglages["banniere_tombee_deg"]) - 1.0 and not _camp["feu_3d"].get_node("Fumee").emitting
		and not _points.obtenir_points()[0]["tenu"], "bannière au sol, plus de fumée, gris sur la carte")


func _tester_le_coffre() -> void:
	print("-- Le coffre --")
	var coffre: StaticBody3D = _camp["coffre_3d"]
	var propose: Array[String] = coffre.objets().duplicate()
	var sorties := {}
	for cle in propose:
		var objet := Butin.objet_possede(cle)
		sorties[objet["id"]] = objet["rarete"]
	_verifier(sorties.size() == 1 and sorties.values().all(func(r: String) -> bool: return r != Butin.LEGENDAIRE),
		"sa pièce fixe, en une version par style d'arme, jamais légendaire : %s" % [propose])
	coffre.etat = CoffreDeCamp.Etat.OUVRABLE
	_verifier(coffre.objets() == propose, "relu, il propose les mêmes")
	_aller(0.0, 1.8)
	_verifier(coffre.a_portee() and coffre.clic_droit() and coffre.fenetre.est_ouverte()
		and coffre.fenetre.bouton_prendre.disabled, "un clic droit l'ouvre ; rien à prendre avant d'avoir choisi")
	coffre.fenetre.fermer()
	_verifier(coffre.etat == CoffreDeCamp.Etat.OUVRABLE, "« Plus tard » : il attend")
	coffre.clic_droit()
	var bouton: Button = coffre.fenetre.choix.boutons[mini(1, coffre.fenetre.choix.boutons.size() - 1)]
	bouton.button_pressed = true
	var cle: String = bouton.get_meta("cle")
	var sac: Inventaire = root.get_node("Joueur").inventaire
	var deja := sac.compter(cle)
	coffre.fenetre._prendre()
	_verifier(sac.compter(cle) == deja + 1 and coffre.etat == CoffreDeCamp.Etat.VIDE and not coffre.fenetre.est_ouverte(),
		"l'objet choisi va dans le sac, un seul")
	_verifier(not coffre.clic_droit() and not coffre.a_portee(), "puis il est vide")


func _tester_la_sauvegarde() -> void:
	print("-- Quitter et revenir --")
	var auto := root.get_node("Sauvegarde")
	auto.chemin = CHEMIN
	_verifier(auto.sauvegarder(Vector3.ZERO, root.get_node("Joueur")), "la partie s'écrit")
	var attendu: Dictionary = auto.camps_pris.duplicate(true)
	auto.camps_pris = {}
	auto.charger(root.get_node("Joueur"))
	_verifier(auto.camps_pris == attendu and attendu["camp_ouest"]["coffre"], "le camp pris revient avec elle : %s" % attendu)
	for fichier in [CHEMIN, CHEMIN + ".precedent"]:
		if FileAccess.file_exists(fichier):
			DirAccess.remove_absolute(fichier)
	await _ouvrir_le_camp()
	_verifier(not _camp["tenu"] and _camp["coffre_3d"].etat == CoffreDeCamp.Etat.VIDE, "carte rouverte : pris, coffre vide")
	_aller(30.0, 0.0)
	await _faire_apparaitre()
	_verifier(_membres().is_empty(), "et personne dedans")


func _tester_la_reprise() -> void:
	print("-- Dix minutes plus tard --")
	var garde: Dictionary = root.get_node("Sauvegarde").camps_pris["camp_ouest"]
	garde["retour_s"] = 1.0
	await _images(150)
	_verifier(not _camp["tenu"] and garde["retour_s"] == 0.0, "le héros tout près : personne ne revient sous ses yeux")
	_aller(120.0, 0.0)
	garde["coffre"] = false
	await _images(90)
	_verifier(not _camp["tenu"], "coffre encore plein : le camp reste pris, rien n'est perdu")
	garde["coffre"] = true
	await _images(90)
	_verifier(_camp["tenu"] and _camp["coffre_3d"].etat == CoffreDeCamp.Etat.GARDE
		and root.get_node("Sauvegarde").camps_pris.is_empty(), "parti, le camp est repris et le coffre refermé")
	_aller(40.0, 0.0)
	await _faire_apparaitre()
	_verifier(_membres().size() == 9, "les neuf sont de retour")


func _tester_les_lignes() -> void:
	var du_camp := _lignes.filter(func(l: String) -> bool: return l.contains("Le camp de l'ouest : "))
	for texte: String in ["alerte arrêtée", "alerte donnée", "le camp se calme", "pris", "coffre ouvert", "repris"]:
		_verifier(du_camp.any(func(l: String) -> bool: return l.contains(texte)), "journal : « %s »" % texte)
	_verifier(du_camp.size() < 12, "sans se répéter : %d lignes" % du_camp.size())
