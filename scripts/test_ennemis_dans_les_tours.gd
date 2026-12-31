extends "res://scripts/test_tour_du_dome.gd"
## Les ennemis entrent chercher le héros (carte d'essai) : dans une tour du dôme, la tour
## de guet et le donjon, de la salle au toit. Ils forcent la porte, montent à plusieurs,
## et rentrent chez eux. Rien ne change sur les autres cartes.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_dans_les_tours.gd
## Code de sortie 1 si un test échoue.

const Naissance := preload("res://scripts/naissance_ennemis.gd")
const CarteHeritiere := preload("res://scripts/carte_heritiere.gd")
const SYSTEME := "ennemis_dans_les_tours"

var _navigation: Node
var _depart_au_plus_tot := -1.0  # m entre le départ demandé et celui du tout premier chemin


func _lancer() -> void:
	print("\n-- Une carte qui hérite de la carte d'essai : ils restent dehors --")
	CarteHeritiere.preparer()
	await _ouvrir("essai")
	var ouverts := get_nodes_in_group("batiments_ouverts").filter(func(b: Node) -> bool: return b.has_method("devant"))  # pas la maison
	_verifier(not Catalogue.systeme_actif(SYSTEME) and ouverts.size() == 6 and ouverts.all(func(b: Node) -> bool: return not b.ennemis_entrent),
		"six bâtiments ouverts, aucun où ils entrent %s" % [ouverts.map(func(b: Node) -> String: return "%s : %s" % [b.get_parent().name, b.ennemis_entrent])])
	await _tester_chemins_vers([_au(200, 4.0, SOL_TOUR), _au(30, 4.1, SOMMET)])
	CarteHeritiere.ranger()
	print("\n-- Carte de jeu --")
	await _ouvrir("jeu")
	_verifier(not Catalogue.systeme_actif(SYSTEME) and get_nodes_in_group("batiments_ouverts").is_empty(), "éteint, aucun bâtiment ouvert")

	print("\n-- Carte d'essai --")
	physics_frame.connect(_guetter_le_premier_chemin)
	await _ouvrir("essai")
	_calmer()
	_ouvrir_le_journal()
	_navigation = current_scene.get_node("NavigationEnnemis")
	var debut := Time.get_ticks_msec()
	while not _navigation.batiments_prets() and Time.get_ticks_msec() - debut < 60000:
		await physics_frame
	for i in 10:
		await physics_frame
	physics_frame.disconnect(_guetter_le_premier_chemin)
	_verifier(_depart_au_plus_tot >= 0.0 and _depart_au_plus_tot < 1.5,
		"dès que la carte se dit prête, un chemin dans la plaine part à %.1f m du point demandé" % _depart_au_plus_tot)
	print("MESURE lecture des bâtiments au chargement : %d ms, puis calcul en tâche de fond : %d ms (la grande carte : %d ms et %d ms)" % [
		_navigation.duree_dedans_ms, _navigation.duree_calcul_dedans_ms, _navigation.duree_lecture_ms, _navigation.duree_calcul_ms])
	var lieux := _lieux()
	debut = Time.get_ticks_msec()
	while not lieux.values().all(func(l: Dictionary) -> bool: return _interieur_en_place(l["noeud"])) and Time.get_ticks_msec() - debut < 10000:
		await physics_frame
	for nom: String in lieux:
		await _tester_batiment(nom, lieux[nom])
	await _tester_sous_les_coups(lieux["TourSud"])
	_tester_heros_qui_court(lieux["TourSud"])
	await _tester_en_groupe(lieux["TourSud"])
	await _tester_tireur(lieux["TourSud"])
	await _tester_les_coups(lieux["TourSud"])
	_tester_les_vagues(lieux)
	_finir()


# Les intérieurs arrivent avant la grande carte : prête trop tôt, elle ferait partir ce
# chemin de l'intérieur d'une tour, à 24 m de là.
func _guetter_le_premier_chemin() -> void:
	if _depart_au_plus_tot >= 0.0 or current_scene == null or current_scene.scene_file_path != Cartes.CARTES["essai"]["scene"]:
		return
	var navigation := current_scene.get_node_or_null("NavigationEnnemis")
	if navigation == null or not navigation.est_prete():
		return
	var tour: Node3D = get_first_node_in_group("dome_magique").get_node("TourSud")
	var ici := tour.to_global(Vector3(3, 1.5, 24))
	var route: PackedVector3Array = navigation.chemin(ici, tour.to_global(Vector3(-3, 1.5, 34)))
	_depart_au_plus_tot = INF if route.is_empty() else Vector2(route[0].x - ici.x, route[0].z - ici.z).length()


## Bâtiment -> {noeud, depart, buts} ; tout est dans le repère du monde.
func _lieux() -> Dictionary:
	var lieux := {}
	for nom: String in ["Sud", "Est"]:
		_choisir(nom)
		lieux["Tour" + nom] = {"noeud": _donjon, "depart": _monde(3, 1.5, 24), "buts": {
			"la salle": _au(200, 4.0, SOL_TOUR + 0.05), "le milieu de l'escalier": _sur_marche(700, 4.1), "le sommet": _au(30, 4.1, SOMMET + 0.05)}}
	var chateau: Node3D = current_scene.get_node("Chateau")
	var guet: Node3D = chateau.get_node("Tour_Guet")
	var marches: Node3D = guet.get_node("TourOuverte/Salle/Escalier")
	# À 11 m, dans la cour : à 14 m, c'est le mur sud, qui le rejetait dehors. Le sommet :
	# derrière le canon, là où l'on ressort parfois du fût.
	lieux["Tour_Guet"] = {"noeud": guet, "depart": guet.to_global(Vector3(3, 0.1, 11)), "buts": {
		"la salle": guet.to_global(Vector3(-1.5, 0.95, -4)), "le milieu de l'escalier": marches.to_global(marches.point(500, 2.4)),
		"le sommet": guet.to_global(Vector3(-1.7, 18.55, -3))}}
	var donjon: Node3D = chateau.get_node("Donjon")
	lieux["Donjon"] = {"noeud": donjon, "depart": donjon.to_global(Vector3(3, 0.1, 17)), "buts": {
		"la salle": donjon.to_global(Vector3(0, SOL + 0.05, 0)), "le milieu de l'escalier": donjon.to_global(Vector3(0, 7.05, -4.74)),
		"le toit": donjon.to_global(Vector3(3, 12.3, -3)), "l'estrade du toit": donjon.to_global(Vector3(-1, ESTRADE + 0.05, 4.8))}}
	return lieux


func _creer(id := "squelette_guerrier") -> CharacterBody3D:
	var e: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	e.id_pnj = id
	e.set_meta("poste_bulle", true)  # il ne réapparaît pas
	current_scene.add_child(e)
	return e


func _lancer_vers(e: CharacterBody3D, depart: Vector3) -> void:
	e.global_position = depart
	e.velocity = Vector3.ZERO
	e.poste = depart
	e._changer_etat(e.Etat.POURSUITE)


func _soigner_le_heros() -> void:
	var p: Personnage = root.get_node("Joueur").personnage
	p.definir_pv(p.obtenir_pv_max())


func _porte_de(noeud: Node3D) -> Node3D:
	return noeud.find_child("PorteBattante", true, false)


func _mettre_la_porte(noeud: Node3D, ouverte: bool) -> void:
	var porte := _porte_de(noeud)
	if porte.ouverte != ouverte:
		_poser(noeud.to_global(Vector3(0, 1.5, 40)))
		porte.basculer()
		for i in 90:
			await physics_frame


func _interieur_en_place(noeud: Node3D) -> bool:
	var derriere := NavigationServer3D.link_get_end_position(_navigation._liens[noeud])
	return NavigationServer3D.map_get_closest_point_owner(_navigation._carte, derriere) in _navigation.regions_dedans()


func _tester_batiment(nom: String, lieu: Dictionary) -> void:
	print("\n-- %s --" % nom)
	var noeud: Node3D = lieu["noeud"]
	await _mettre_la_porte(noeud, true)
	_verifier(_interieur_en_place(noeud), "derrière la porte, la carte des chemins est celle de l'intérieur")
	var e := _creer()
	for but: String in lieu["buts"]:
		var la: Vector3 = lieu["buts"][but]
		var route: PackedVector3Array = _navigation.chemin(lieu["depart"], la)
		var debut := Time.get_ticks_usec()
		for i in 20:
			_navigation.chemin(lieu["depart"], la)
		print("MESURE %s, %s : la route finit à %.1f m, longue de %d points, trouvée en %.2f ms" % [nom, but, route[-1].distance_to(la) if not route.is_empty() else INF, route.size(), (Time.get_ticks_usec() - debut) / 20000.0])
		if route.is_empty() or route[-1].distance_to(la) > 1.5:
			_verifier(false, "%s : une route y mène" % but)
			continue  # inutile d'attendre un squelette qui ne viendra pas
		_poser(la)
		_lancer_vers(e, lieu["depart"])
		var suivi := Suivi.new(e, _joueur)
		while not suivi.arrive and suivi.temps < 45.0:
			await physics_frame
			suivi.image()
		var ou: Vector3 = noeud.to_local(e.global_position).snappedf(0.1)
		_verifier(suivi.arrive and suivi.blocages.is_empty(), "%s : le squelette rejoint le héros en %.1f s, %d fois coincé (il est en %s)" % [but, suivi.temps, suivi.blocages.size(), ou])
	# Du dernier endroit, le plus haut, le héros s'en va : il redescend et rentre.
	e.global_position = lieu["buts"].values()[-1]
	await physics_frame
	_poser(lieu["depart"] + (lieu["depart"] - noeud.global_position) * Vector3(1, 0, 1) * 6.0)
	var images := 0
	while e.etat != e.Etat.REPOS and images < 90 * 60:
		await physics_frame
		images += 1
	_verifier(images > 60 and e.etat == e.Etat.REPOS and e.global_position.distance_to(e.poste) < 2.0, "héros parti : il redescend et rentre à son poste en %.0f s (il en est à %.1f m)" % [images / 60.0, e.global_position.distance_to(e.poste)])

	await _mettre_la_porte(noeud, false)
	_poser(lieu["buts"]["la salle"])
	_lancer_vers(e, lieu["depart"])
	var devant := -1
	images = 0
	while not _porte_de(noeud).ouverte and images < 20 * 60:
		await physics_frame
		images += 1
		if devant < 0 and _porte_de(noeud).to_local(e.global_position).length() < 1.6:
			devant = images
	_verifier(_porte_de(noeud).ouverte and devant > 0, "porte fermée : il la force en %.1f s" % ((images - devant) / 60.0))
	images = 0
	while e.etat != e.Etat.ATTAQUE and images < 15 * 60:
		await physics_frame
		images += 1
	_verifier(e.etat == e.Etat.ATTAQUE, "puis il attaque %.1f s plus tard" % (images / 60.0))
	var ici: Node = noeud.get_children().filter(func(n: Node) -> bool: return n.has_method("devant"))[0]
	var lignes := _lignes("tour").filter(func(l: String) -> bool: return l.contains("ennemi entré : " + ici.nom))
	_verifier(not lignes.is_empty() and _lignes("porte").any(func(l: String) -> bool: return l.contains("forcée par")),
		"le fichier de partie le note : %s" % [lignes.slice(-1)])
	e.free()


## Le héros au sommet le blesse pendant qu'il monte : il continue, il ne rentre pas.
func _tester_sous_les_coups(lieu: Dictionary) -> void:
	print("\n-- Blessé dans l'escalier --")
	await _mettre_la_porte(lieu["noeud"], true)
	_poser(lieu["buts"]["le sommet"])
	var e := _creer()
	_lancer_vers(e, lieu["buts"]["la salle"])
	e.poste = lieu["depart"]
	var images := 0
	var rentre := 0
	var trop_haut := 0  # blessé, le héros bien au-dessus : dehors, il renoncerait
	while e.etat != e.Etat.ATTAQUE and images < 45 * 60:
		await physics_frame
		images += 1
		if images % 60 == 0 and images <= 300:
			e.subir_degats(1)
		var ecart := _joueur.global_position - e.global_position
		trop_haut += int(e.etat == e.Etat.TOUCHE and ecart.y > maxf(e.hauteur_abandon, Vector2(ecart.x, ecart.z).length()))
		if e.etat == e.Etat.RETOUR:
			rentre += 1
	_verifier(rentre == 0 and trop_haut > 0 and e.etat == e.Etat.ATTAQUE, "blessé cinq fois, il arrive quand même en haut en %.1f s (%d images à rentrer chez lui)" % [images / 60.0, rentre])
	e.free()


## Devancer un héros qui court le long du mur mènerait l'ennemi dehors.
func _tester_heros_qui_court(lieu: Dictionary) -> void:
	print("\n-- Le héros court dans la salle --")
	var la: Vector3 = lieu["buts"]["la salle"]
	_poser(la)
	var e := _creer()
	_lancer_vers(e, lieu["depart"])
	e._trouver_le_joueur()
	e.route._anticipation = 1.0
	_joueur.velocity = Vector3(10, 0, 0)
	e._physics_process(1.0 / 60.0)
	_joueur.velocity = Vector3.ZERO
	_verifier(e.route._but_de_la_route.distance_to(la) < 0.5, "l'ennemi vise le héros, pas dix mètres devant lui (%.1f m d'écart)" % e.route._but_de_la_route.distance_to(la))
	e.free()


## Six à la fois : ils montent tous, personne n'attend en bas.
func _tester_en_groupe(lieu: Dictionary) -> void:
	print("\n-- À six dans l'escalier --")
	await _mettre_la_porte(lieu["noeud"], true)
	var la: Vector3 = lieu["buts"]["le sommet"]
	_poser(la)
	var tous: Array[CharacterBody3D] = []
	for i in 6:
		tous.append(_creer(["squelette_guerrier", "squelette_hache", "squelette_bretteur"][i % 3]))
		_lancer_vers(tous[i], lieu["depart"] + Vector3((i - 3) * 1.5, 0, 0))
	var arrives := {}
	var images := 0
	while arrives.size() < 6 and images < 60 * 60:
		await physics_frame
		images += 1
		_soigner_le_heros()
		for e in tous:
			if e.global_position.distance_to(la) < 4.0:
				arrives[e] = true
	_verifier(arrives.size() == 6, "%d sur 6 autour du héros, au sommet, en %.1f s" % [arrives.size(), images / 60.0])
	for e in tous:
		e.free()


func _tester_tireur(lieu: Dictionary) -> void:
	print("\n-- Un arbalétrier --")
	var e := _creer("squelette_arbaletrier")
	_poser(lieu["buts"]["le milieu de l'escalier"])
	_lancer_vers(e, lieu["depart"])
	var tirs := [0]
	e.coup_donne.connect(func() -> void: tirs[0] += 1)
	var images := 0
	while tirs[0] == 0 and images < 40 * 60:
		await physics_frame
		images += 1
	_verifier(tirs[0] > 0, "il entre et tire au bout de %.1f s, de %s" % [images / 60.0, lieu["noeud"].to_local(e.global_position).snappedf(0.1)])
	e.free()


func _tester_les_coups(lieu: Dictionary) -> void:
	_choisir("Sud")
	_tester_coups_de_l_abri([["dans l'embrasure", _monde(0, SOL_TOUR, 7.6), true], ["dans la salle", lieu["buts"]["la salle"], true], ["au sommet", lieu["buts"]["le sommet"], true]])
	print("\n-- Un gros reste dehors --")
	var gros := _creer()
	gros.set_physics_process(false)
	gros.global_position = lieu["depart"]
	gros.rayon_corps = 2.5
	gros._trouver_le_joueur()
	_poser(lieu["buts"]["la salle"])
	_verifier(gros._hors_d_atteinte() and CoupDonne._depuis_un_abri(gros), "héros dans la salle : il rentre chez lui, et les coups ne le blessent pas")
	gros.free()
	print("\n-- Perché sur le plus haut créneau --")
	var haut := Vector3(0, SOMMET, 0)
	for angle in range(0, 360, 5):
		for rayon: float in [5.4, 5.7, 6.0, 6.3]:
			var dessus := _au(angle, rayon, SOMMET + 6.0)
			var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(dessus, dessus + Vector3.DOWN * 6.5, 1))
			if not sol.is_empty() and lieu["noeud"].to_local(sol.position).y > haut.y + 0.01:
				haut = lieu["noeud"].to_local(sol.position)
	var e := _creer()
	_poser(lieu["noeud"].to_global(haut + Vector3.UP * 0.05))
	_lancer_vers(e, lieu["buts"]["le sommet"])
	var frappe := false
	for i in 6 * 60:
		await physics_frame
		frappe = frappe or e.etat == e.Etat.ATTAQUE
	var perche: Vector3 = lieu["noeud"].to_local(_joueur.global_position)
	_verifier(frappe or CoupDonne._depuis_un_abri(e), "héros à %.1f m au-dessus du toit : %s" % [perche.y - SOMMET,
		"il se fait frapper" if frappe else "l'ennemi renonce, et les coups du héros ne le blessent pas"])
	e.free()


## Le héros en haut d'une tour, une vague arrive quand même, devant la porte.
func _tester_les_vagues(lieux: Dictionary) -> void:
	print("\n-- Les vagues --")
	var vagues: Node3D = current_scene.get_node("Vagues")
	vagues._joueur = _joueur
	for nom: String in lieux:
		_poser(lieux[nom]["buts"].values()[-1])
		var trouves: Array = range(40).map(func(_i: int) -> Variant: return vagues._lieu_libre(false)).filter(func(ou: Variant) -> bool: return ou != null)
		var noeud: Node3D = lieux[nom]["noeud"]
		var batiment: Node3D = noeud.get_children().filter(func(n: Node) -> bool: return n.has_method("devant"))[0]
		# Le héros dans l'enceinte du château : la vague part de dehors, devant sa porte (naissance_ennemis.gd).
		var porte := Naissance.vers_la_porte(self, _joueur.global_position)
		var devant: Vector3 = porte["depart"] if not porte.is_empty() else batiment.devant()
		var loin := 0.0
		for ou: Vector3 in trouves:
			loin = maxf(loin, ou.distance_to(devant))
		_verifier(trouves.size() > 5 and loin < 16.0 and trouves.all(func(ou: Vector3) -> bool: return noeud.to_local(ou).y < 3.0 and _navigation.mene_a(ou, lieux[nom]["buts"]["la salle"])),
			"%s, héros sur le toit : %d places sur 40 essais, au sol, à %.0f m de la porte au plus, et de là on entre" % [nom, trouves.size(), loin])
		# Un géant n'entre pas : il attend dehors, à sa distance de la porte. Dans la cour, il
		# peut n'avoir aucune place : des petits viennent alors à la sienne (vagues.gd).
		var gros: Array = range(40).map(func(_i: int) -> Variant: return vagues._lieu_d_un_gros(26.0)).filter(func(ou: Variant) -> bool: return ou != null)
		_verifier(gros.all(func(ou: Vector3) -> bool: return not batiment.porte(ou) and Vector2(ou.x - devant.x, ou.z - devant.z).length() < 31.5),
			"%s, héros sur le toit : %d places de géant sur 40 essais, toutes dehors, autour de la porte" % [nom, gros.size()])
