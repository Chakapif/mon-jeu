extends "res://scripts/test_mur_cassable.gd"
## =============================================================================
## test_chateau_cassable.gd — Les murs et les trois portes du château : casser, réparer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_chateau_cassable.gd
## Le système est forcé : il peut être éteint sur la carte d'essai. Code 1 si échec.

const AReparer := preload("res://scripts/a_reparer.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Sauvegarde := preload("res://scripts/sauvegarde.gd")
const Joueur := preload("res://scripts/joueur.gd")
const FICHIER := "user://test_chateau_cassable.json"
const SYSTEME := "chateau_cassable"
const FICHE_CHATEAU := "res://scripts/bdd/data/fiches_essais/chateau_cassable.json"

const PLACES_DEVANT := 15  # celles de _arretes_devant()

var _chateau: Node3D
var _porte: Node3D   # celle qu'on essaie
var _recul: float    # m, du milieu de son mur à ses battants
var _haut: float     # m, d'un battant
var _demi: float     # m, demi-largeur sans danger du passage
var _sauvegarde: Node
var _sac: Inventaire
var _camera: Camera3D
var _lignes: Array[String] = []


func _tout_tester() -> void:
	AReparer.duree_forcee = 0.0  # réparer tout de suite : le temps de réparer est essayé dans test_reparer_en_combat.gd
	_sauvegarde = root.get_node("Sauvegarde")
	_sauvegarde.actif = false
	_personnage = root.get_node("Joueur").personnage
	_sac = root.get_node("Joueur").inventaire
	root.size = Vector2i(1280, 720)
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	for carte: String in ["jeu", "jeanzantest"]:
		await _tester_un_chateau_intact(carte)

	print("-- Carte d'essai --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme(SYSTEME, true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	await _ouvrir_le_chateau()
	_verifier(Catalogue.lister_erreurs().is_empty(), "données sans faute : %s" % [Catalogue.lister_erreurs()])
	_verifier(_chateau.murs.size() == _chateau.reglages["pans"].size() and _chateau.murs.size() == 7,
		"les sept pans droits se cassent : %s" % [_chateau.murs.keys()])
	_verifier(_chateau.portes.size() == 3 and _chateau.portes.values().all(
		func(porte: Node) -> bool: return porte.ouverte and not porte.est_perce()) and _sauvegarde.chateau.is_empty(),
		"au départ : trois portes ouvertes, tout est entier, rien à enregistrer")
	_tester_les_cotes()
	await _tester_les_arches()
	for nom: String in _chateau.portes:
		_choisir_la_porte(nom)
		print("\n===== %s =====" % _porte.reglages["nom"])
		await _tester_la_place_de_la_porte()
		await _tester_les_chemins_de_la_porte()
		await _tester_ouvrir_et_fermer()
		await _tester_enfoncer()
		await _tester_reparer_la_porte()
		await _tester_la_forcer()
		_porte.reparer()
	_choisir_la_porte("GrandePorte")
	await _tester_la_porte_la_plus_courte()
	await _tester_reparer_un_mur()
	await _tester_les_breches_du_chateau()
	await _tester_l_elephant("Mur_Sud_1", COTE)
	await _tester_l_elephant("Mur_Sud_2", -COTE)
	for nom: String in ["PorteGauche", "GrandePorte"]:
		_choisir_la_porte(nom)
		await _tester_l_elephant_devant_une_porte_tombee()
	await _tester_la_sauvegarde()
	await _tester_la_mort()
	_tester_la_trace()


# Le décor est commun aux trois cartes : le château doit y rester celui de chateau.tscn,
# pièce par pièce, système forcé ou non.
func _tester_un_chateau_intact(carte: String) -> void:
	print("-- %s : le château ne change pas --" % Cartes.CARTES[carte]["nom"])
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	_verifier(not Catalogue.systeme_actif(SYSTEME), "le système y est éteint")
	# Eux ouvrent le donjon et la tour de guet, sur Jeanzantest aussi : ce n'est pas ce
	# qu'on regarde ici, et le reste se compare pièce par pièce. La gare, revenue sur la
	# carte de jeu (80fcf50e6), perce exprès l'arche de Mur_Sud_2 (gare.gd, _percer_le_mur) :
	# c'est son décor à elle, essayé dans ses propres tests.
	for autre: String in ["donjon_ouvert", "tour_ouverte", "gare"]:
		Catalogue.forcer_systeme(autre, false)
	await _ouvrir(carte)
	var modele: Node = (load("res://scenes/chateau.tscn") as PackedScene).instantiate()
	var voulu := _portrait(modele)
	modele.free()
	var ici := _portrait(current_scene.get_node("Chateau"))
	var ecarts := voulu.keys().filter(func(nom: String) -> bool: return ici.get(nom) != voulu[nom]) \
		+ ici.keys().filter(func(nom: String) -> bool: return not voulu.has(nom))
	_verifier(voulu.size() > 50 and ecarts.is_empty(), "ses %d pièces sont celles du décor commun (%s)" % [voulu.size(), ecarts.slice(0, 5)])
	_verifier(get_nodes_in_group(SYSTEME).is_empty() and get_nodes_in_group("portes_du_chateau").is_empty()
		and current_scene.find_children("*", "Area3D", true, false).all(func(n: Node) -> bool: return n.scene_file_path != AReparer.SCENE),
		"ni mur cassable, ni porte, ni cloche")


# Chaque pièce : sa place, son modèle ou sa forme.
func _portrait(chateau: Node) -> Dictionary:
	var pieces := {}
	for noeud: Node in chateau.find_children("*", "Node3D", true, false):
		var piece := [noeud.get_class(), (noeud as Node3D).transform]
		if noeud is MeshInstance3D:
			piece.append((noeud as MeshInstance3D).mesh)
		elif noeud is CollisionShape3D:
			piece.append_array([(noeud as CollisionShape3D).shape, (noeud as CollisionShape3D).disabled])
		pieces[str(chateau.get_path_to(noeud))] = piece
	return pieces


func _choisir_la_porte(nom: String) -> void:
	_porte = _chateau.portes[nom]
	_recul = _porte.reglages["recul_m"]
	_haut = _porte.reglages["battant_m"]
	_demi = _porte.ouverture.x / 2.0 - 0.27


# En regardant la grande porte depuis la rue, la gauche est au nord.
func _tester_les_cotes() -> void:
	print("-- Une porte à gauche, une porte à droite --")
	var grande: Node3D = _chateau.portes["GrandePorte"]
	var vers_la_cour := -grande.global_basis.z
	var droite := vers_la_cour.cross(Vector3.UP)
	for nom: String in ["PorteGauche", "PorteDroite"]:
		var porte: Node3D = _chateau.portes[nom]
		var ou := (porte.global_position - grande.global_position).dot(droite)
		_verifier(ou * (1.0 if nom == "PorteDroite" else -1.0) > 15.0, "%s : à %.0f m de ce côté" % [porte.reglages["nom"], absf(ou)])
		_verifier(porte.ouverture.x < grande.ouverture.x and porte.ouverture.y < grande.ouverture.y, "plus petite que la grande")


# L'arche est vide dans la pierre et dans les collisions, le reste du mur est plein.
func _tester_les_arches() -> void:
	print("-- Les arches percées --")
	for nom: String in ["PorteGauche", "PorteDroite"]:
		var porte: Node3D = _chateau.portes[nom]
		_mur = porte.mur_autour
		var x := float(porte.reglages["arche_m"])
		var bord: float = porte.ouverture.x / 2.0
		_verifier(not _plein(x, 1.0) and not _plein(x, porte.ouverture.y - 0.1) and _plein(x, porte.ouverture.y + 0.6)
			and _plein(x - bord - 0.8, 1.0) and _plein(x + bord + 0.8, 1.0), "%s : la pierre est ouverte à sa taille" % nom)
		_verifier(_libre(x, 1.0) and _libre(x - bord + 0.1, 1.0) and not _libre(x, porte.ouverture.y + 0.3)
			and not _libre(x - bord - 0.2, 1.0) and not _libre(x + bord + 0.2, 1.0), "%s : on passe là, et seulement là" % nom)
		var pente := 0.0
		for z in range(-6, 7):
			pente = maxf(pente, absf(_sous_l_arche(x, z) - _sous_l_arche(x, 0)))
		_verifier(pente < 0.5, "%s : le sol est plat sur 12 m (%.2f m d'écart)" % [nom, pente])
		_verifier(not _mur.encaisser(99, _pres(x, 1, 1), Vector3.FORWARD) and _mur.etat() == [0, 0], "%s : ce côté du mur ne se casse pas" % nom)


func _ouvrir_le_chateau() -> void:
	await _ouvrir("essai")
	_chateau = get_first_node_in_group(SYSTEME)
	_choisir_la_porte("GrandePorte")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_camera = Camera3D.new()
	current_scene.add_child(_camera)
	_camera.make_current()


# --- Outils ---------------------------------------------------------------------

func _placer(point: Vector3) -> void:
	_joueur.global_position = point
	_joueur.reset_physics_interpolation()
	await _images(3)


# Un point autour de la porte : z positif vers la rue.
func _devant_la_porte(x: float, y: float, z: float) -> Vector3:
	return _porte.to_global(Vector3(x, y, z))


# La hauteur du sol. _sol() part de trop haut : dans l'arche, elle trouverait le haut du mur.
func _sous_l_arche(x: float, z: float) -> float:
	return PlaceDeCombat.terrain(_mur, _pres(x, 1.5, z))


func _passe_t_on(x: float, y: float) -> bool:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		_devant_la_porte(x, y, 4), _devant_la_porte(x, y, -4), Calques.DECOR)).is_empty()


# Ce qu'un clic droit au centre de l'écran toucherait, en regardant [param cible].
func _sous_le_clic(oeil: Vector3, cible: Vector3) -> Node3D:
	_camera.global_position = oeil
	_camera.look_at(cible)
	await _images(2)
	return ToucheFouiller.sous(current_scene, Vector2(640, 360))


func _calmer() -> void:
	_joueur.get_node("Regeneration").avancer_temps(60.0)


func _messages() -> String:
	var butin := ToucheFouiller.butin_joueur(_joueur)
	return " | ".join(butin._messages.get_children().map(func(n: Node) -> String: return n.text))


func _a_reparer(mur: Node, cote: int) -> Area3D:
	return mur.get_children().filter(func(n: Node) -> bool: return n is AReparer and signf(n.position.x) == cote)[0]


# Les torches posées contre la tour de ce mur.
func _torches(mur: Node) -> Array:
	return get_nodes_in_group(MurCassable.ACCROCHES).filter(func(n: Node3D) -> bool:
		var ici: Vector3 = mur.pan.to_local(n.global_position)
		return absf(ici.x) < 2.5 and absf(ici.z) < 3.5)


# --- La porte -------------------------------------------------------------------

func _tester_la_place_de_la_porte() -> void:
	print("-- Dans son arche --")
	_verifier(_passe_t_on(0, 1.0) and _passe_t_on(-_demi, 1.0) and _passe_t_on(_demi, 1.0), "ouverte, on passe sur %.1f m" % (_demi * 2.0))
	var cour := Vector3(_chateau.reglages["centre"][0], 0, _chateau.reglages["centre"][1])
	_verifier(_devant_la_porte(0, 0, 5).distance_to(cour) > _porte.global_position.distance_to(cour), "+Z est dehors")
	for battant: Node3D in _porte._battants:
		var vue: MeshInstance3D = battant.get_child(0)
		var boite := _porte.global_transform.affine_inverse() * vue.global_transform * vue.get_aabb()
		_verifier(boite.end.z < 0.3 - _recul and boite.position.z < -1.0 - _recul and absf(boite.get_center().x) > _demi - 0.1 and boite.end.y > _haut - 0.25,
			"battant ouvert rangé dans la cour, contre la pierre : %s" % boite)
	await _placer(_devant_la_porte(0, 0.2, -4))
	_porte.basculer()
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _images(3)
	var ensemble := AABB(Vector3(0, 1, -_recul), Vector3.ZERO)
	for battant: Node3D in _porte._battants:
		var vue: MeshInstance3D = battant.get_child(0)
		ensemble = ensemble.merge(_porte.global_transform.affine_inverse() * vue.global_transform * vue.get_aabb())
	_verifier(ensemble.size.x > _porte.ouverture.x - 0.15 and ensemble.size.y > _haut - 0.25 and ensemble.size.z < 0.6,
		"fermée, ses battants bouchent l'arche : %s" % ensemble)
	_verifier(not _porte.ouverte and not _passe_t_on(0, 1.0) and not _passe_t_on(-_demi - 0.1, 0.5) and not _passe_t_on(_demi, 2.8),
		"fermée, elle arrête tout")
	_porte.basculer()
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)


func _fermer() -> void:
	await _placer(_devant_la_porte(0, 0.2, -5))
	if _porte.ouverte:
		_porte.basculer()
		await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _images(4)


# Où en est la carte : elle change quand Godot la refait, voir _carte_a_jour().
func _tour(navigation: Node) -> int:
	return NavigationServer3D.map_get_iteration_id(navigation._carte)


# Longueur du chemin de la rue à la cour ; INF s'il n'y mène pas.
func _chemin_par_la_porte(navigation: Node) -> float:
	var but := _devant_la_porte(0, 0, -7)
	var route: PackedVector3Array = navigation.chemin(_devant_la_porte(0, 0, 7), but)
	return _longueur(route) if not route.is_empty() and route[-1].distance_to(but) < 1.5 else INF


func _tester_les_chemins_de_la_porte() -> void:
	print("-- Les ennemis et la porte --")
	var navigation := Navigation.pour(_porte)
	await _attendre(navigation.est_prete, 120.0)
	await _images(5)
	var longueur := _chemin_par_la_porte(navigation)
	_verifier(longueur < 16.0, "ouverte, ils entrent tout droit : %.1f m" % longueur)
	var rates := _demi_tours(_porte, navigation, 0.0, _demi - 0.3)
	_verifier(rates.is_empty(), "engagés sous l'arche, ils continuent (%d demi-tours : %s)" % [rates.size(), rates.slice(0, 3)])
	var tour := _tour(navigation)
	await _fermer()
	await _carte_a_jour(navigation, tour)
	_verifier(_chemin_par_la_porte(navigation) < 16.0, "fermée, ils y viennent encore : ils la casseront")
	var perdus := _arretes_devant(navigation, 9.0)
	_verifier(perdus.is_empty(), "arrêtés contre ses battants, ils la poussent encore, sans se croire perdus (%s)" % [perdus.slice(0, 3)])
	var voisin: Node = _porte.mur_autour if _porte.mur_autour != null else _chateau.murs["Mur_Ouest"]
	tour = _tour(navigation)
	for cote: int in [-1, 1]:
		voisin.encaisser(99, voisin.milieu(cote), Vector3.RIGHT)
	await _carte_a_jour(navigation, tour)
	longueur = _chemin_par_la_porte(navigation)
	_verifier(longueur > 16.0 and longueur < INF, "une brèche à côté : ils la prennent plutôt (%.0f m)" % longueur)
	_verifier(_arretes_devant(navigation, 9.0).size() == PLACES_DEVANT, "même ceux qui la poussaient déjà")
	var gros := Navigation.pour_un_gros(_porte, 1.35, 4.6, -0.5)
	await _attendre(gros.est_prete, 120.0)
	tour = _tour(navigation)
	voisin.reparer()
	_porte.basculer()
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _carte_a_jour(navigation, tour)
	_verifier(_chemin_par_la_porte(navigation) < 16.0 and _chemin_par_la_porte(gros) == INF,
		"rouverte, ils reviennent ; un éléphant, lui, n'y passe jamais")


# D'où, sous l'arche fermée, côté rue, le chemin vers la cour ne va pas droit dans ses battants.
func _arretes_devant(navigation: Node, dedans: float) -> Array[Vector2]:
	var rates: Array[Vector2] = []
	var but := _devant_la_porte(0, 0, -dedans)
	for pas_x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for pas_z: float in [1.2, 1.6, 2.0]:
			var ici := Vector2(pas_x * _demi, pas_z - _recul)
			var de := _devant_la_porte(ici.x, 0, ici.y)
			var route: PackedVector3Array = navigation.chemin(de, but)
			if route.size() < 2 or route[-1].distance_to(but) > 1.5 or _porte.to_local(_prochain(de, route)).z > ici.y:
				rates.append(ici)
	return rates


func _tester_ouvrir_et_fermer() -> void:
	print("-- Le clic droit --")
	await _placer(_devant_la_porte(0, 0.2, -6))
	_verifier(not _porte.a_portee(), "à 6 m, trop loin")
	await _placer(_devant_la_porte(0, 0.2, -2.2 - _recul))
	var battant: MeshInstance3D = _porte._battants[0].get_child(0)
	var milieu := battant.to_global(battant.get_aabb().get_center())
	var trouve := await _sous_le_clic(_devant_la_porte(0, 1.8, -5), milieu)
	_verifier(trouve == _porte and _porte.a_portee(), "le clic sur un battant ouvert est pour elle")
	_verifier(_porte.clic_droit(), "elle se ferme")
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _images(3)
	trouve = await _sous_le_clic(_devant_la_porte(0, 1.8, -5), _devant_la_porte(0.5, 1.5, -_recul))
	_verifier(trouve == _porte and not _porte.ouverte, "fermée, le clic est encore pour elle")
	_verifier(_porte.clic_droit(), "et elle s'ouvre")
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _placer(_devant_la_porte(0, 0.2, -_recul))
	_verifier(_porte.basculer(), "le héros sous l'arche : elle se ferme quand même")
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	_verifier(not _porte.ouverte and _porte._a_ecarter(_joueur) == 0.0, "et l'écarte du passage")
	_porte.basculer()
	await _attendre(func() -> bool: return not _porte._mouvement.is_running(), 3.0)
	await _placer(_devant_la_porte(0, 0.2, -2.5))
	var squelette := Apparition.creer("squelette_guerrier")
	squelette.position = _devant_la_porte(0.4, 0.1, 0.2 - _recul)
	squelette.process_mode = Node.PROCESS_MODE_DISABLED
	squelette.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
	current_scene.add_child(squelette)
	await _images(3)
	_verifier(not _porte.basculer() and _porte.ouverte, "un ennemi sous l'arche : non plus")
	squelette.free()
	await _images(2)


func _tester_enfoncer() -> void:
	print("-- Ils l'enfoncent --")
	var navigation := Navigation.pour(_porte)
	_verifier(not _porte.encaisser(1, _porte.global_position, Vector3.RIGHT) and _porte.etat()["coups"] == 0,
		"ouverte, les coups ne l'abîment pas")
	await _fermer()
	_verifier(MurCassable.de(_porte) == _porte, "elle se frappe comme un mur")
	_verifier(MurCassable.en_travers(_joueur, _devant_la_porte(0, 0, 8), _devant_la_porte(0, 0, -5), 18.0).get("mur") == _porte.mur_autour,
		"mais un éléphant ne la charge pas : il s'en prend au mur, s'il y en a un autour")
	_porte.reglages = _porte.reglages.merged({"se_refait_s": 1.0}, true)
	_porte.encaisser(1, _porte.global_position, Vector3.RIGHT)
	_verifier(_porte.etat() == {"coups": 1, "ouverte": false} and not _passe_t_on(0, 1.0), "un coup : abîmée, elle tient")
	await _images(90)
	_verifier(_porte.etat() == {"coups": 0, "ouverte": false}, "sans autre coup, elle se remet seule")
	_porte.reglages = _chateau.reglages["portes"][String(_porte.name)]
	_verifier("Usage" in _chateau.commande(PackedStringArray(["?"])) and "Abîmée : %s." % _porte.reglages["nom"] == _chateau.commande(PackedStringArray()),
		"/porte frappe la plus proche")
	var modeles: Array = _chateau.cloche.find_children("*", "", true, false).map(func(n: Node) -> String: return n.scene_file_path.get_file())
	_verifier("cloche_de_bronze.glb" in modeles and "portique_de_cloche.glb" in modeles
		and _chateau.cloche.get_node("Portique").find_children("*", "CollisionShape3D", false, false).size() == 2,
		"la cloche est en bronze, sous un portique de poutres brutes ; deux poteaux à contourner, comme avant")
	_verifier(not _chateau.cloche.sonne(), "la cloche se tait encore")
	for i in int(_porte.reglages["coups"]) - 1:
		_porte.encaisser(1, _porte.global_position, Vector3.RIGHT)
	await _images(60)
	_verifier(_porte.est_perce() and _passe_t_on(0, 1.0) and _passe_t_on(_demi, 2.0), "au dernier coup, elle tombe : on passe")
	_verifier(_chateau.cloche.sonne() and absf(_chateau.cloche._battant.rotation.x) > 0.01, "la cloche sonne et se balance")
	for battant: Node3D in _porte._battants:
		var haut := _porte.to_local(battant.to_global(Vector3(0, _haut, 0)))
		_verifier(haut.y < 0.6 and haut.z < -_recul - _haut * 0.85, "battant couché dans la cour : %s" % haut)
		_verifier(await _sous_le_clic(_devant_la_porte(0, 5, -9 - _recul), battant.to_global(Vector3(-signf(battant.position.x) * 0.6, _haut * 0.65, 0))) == null,
			"et il ne se clique plus")
	_verifier(_chemin_par_la_porte(navigation) < 16.0, "les ennemis entrent par là")
	_verifier(not _porte.basculer() and not _porte.a_portee(), "elle ne s'ouvre ni ne se ferme plus")
	var tu := await _attendre(func() -> bool: return not _chateau.cloche.sonne(), 6.0)
	_verifier(tu >= 0.0 and is_zero_approx(_chateau.cloche._battant.rotation.x), "puis la cloche s'arrête")


func _tester_la_forcer() -> void:
	print("-- Un squelette contre la porte fermée --")
	await _fermer()
	await _placer(_devant_la_porte(0, 0.2, -9))
	_personnage.restaurer_tout()
	var squelette := Apparition.creer("squelette_guerrier")
	squelette.position = _devant_la_porte(0.6, 0.1, 9)
	squelette.set_meta("poste_bulle", true)
	current_scene.add_child(squelette)
	squelette._changer_etat(squelette.Etat.POURSUITE)
	var contact := await _attendre(func() -> bool: return _porte._pousse > 0.0, 12.0)
	_verifier(contact >= 0.0 and squelette.lecteur.current_animation.ends_with(squelette.anim_attaque),
		"il arrive à la porte en %.1f s et la frappe (%s)" % [contact, squelette.lecteur.current_animation])
	var au_bois: float = _porte.to_local(squelette.global_position).z + _recul
	_verifier(au_bois > 0.9 and au_bois < 1.6, "à %.2f m du bois : ni sa tête ni son bras ne le traversent" % au_bois)
	var tient: float = _porte.reglages["tient_s"]
	var tombe := await _attendre(func() -> bool: return _porte.est_perce(), tient * 2.0)
	_verifier(tombe > tient * 0.8 and tombe < tient * 1.3, "seul, il l'enfonce en %.0f s (réglé à %.0f)" % [tombe, tient])
	var entre := await _attendre(func() -> bool: return _porte.to_local(squelette.global_position).z < -3.0 - _recul, 8.0)
	_verifier(entre >= 0.0, "puis il entre, en %.1f s" % entre)
	squelette.free()
	_personnage.restaurer_tout()
	await _images(2)


func _tester_reparer_la_porte() -> void:
	print("-- Relever la porte : des bûches --")
	var prix := int(_porte.reglages["reparer"])
	var place: Area3D = _porte.get_children().filter(func(n: Node) -> bool: return n is AReparer)[0]
	_sac.vider()
	_sac.ajouter("buche", prix - 1)
	await _placer(_devant_la_porte(0, 0.2, -2.5 - _recul))
	_calmer()
	await _images(2)
	_verifier(place._invite.visible and "(%d bûches," % prix in place._invite.text, "le texte dit le prix : « %s »" % place._invite.text)
	var trouve := await _sous_le_clic(_devant_la_porte(0, 1.8, -6), _devant_la_porte(0, 1.5, -_recul))
	_verifier(trouve == place, "le clic dans l'arche vide est pour la réparation")
	_verifier(not place.clic_droit() and _porte.est_perce() and _sac.compter("buche") == prix - 1,
		"il manque une bûche : refusé, rien n'est pris (%s)" % _messages())
	_sac.ajouter("buche", 2)
	_verifier(place.clic_droit() and _sac.compter("buche") == 1 and _porte.etat() == {"coups": 0, "ouverte": true},
		"%d bûches : relevée, ouverte" % prix)
	await _images(3)
	_verifier(not place._invite.visible and place.collision_layer == 0, "il n'y a plus rien à réparer")


# Trois portes : un ennemi prend celle qui raccourcit son chemin, dehors comme dedans.
func _tester_la_porte_la_plus_courte() -> void:
	print("-- Chacun prend la porte la plus proche --")
	var navigation := Navigation.pour(_porte)
	for nom: String in _chateau.portes:
		var porte: Node3D = _chateau.portes[nom]
		for sens: float in [1.0, -1.0]:
			var route: PackedVector3Array = navigation.chemin(porte.to_global(Vector3(2, 0, 9 * sens)), porte.to_global(Vector3(-2, 0, -9 * sens)))
			var ecart := INF
			for i in range(1, route.size()):
				ecart = minf(ecart, Geometry3D.get_closest_point_to_segment(porte.global_position, route[i - 1], route[i]).distance_to(porte.global_position))
			_verifier(ecart < 1.5 and _longueur(route) < 25.0, "%s, en %s : il passe dessous (%.0f m)" % [
				porte.reglages["nom"], "entrant" if sens > 0.0 else "sortant", _longueur(route)])


# --- Les murs --------------------------------------------------------------------

func _tester_reparer_un_mur() -> void:
	print("-- Réparer un mur : des pierres --")
	_mur = _chateau.murs["Mur_Sud_1"]
	var par_coup := int(_chateau.reglages["mur"]["par_coup"])
	var coups := int(_mur.reglages["coups"])
	var place := _a_reparer(_mur, 1)
	_sac.vider()
	_sac.ajouter("pierre", par_coup * coups)
	await _placer(_pres(COTE, 0.2, -3.0))
	_calmer()
	await _images(2)
	_verifier(not place._invite.visible and place.collision_layer == 0, "mur entier : aucun texte")
	_mur.encaisser(1, _pres(COTE, 2, 1), Vector3.FORWARD)
	await _images(3)
	_verifier("(%d pierres," % par_coup in place._invite.text and place._invite.visible, "fissuré : « %s »" % place._invite.text)
	_mur.encaisser(coups, _pres(COTE, 2, 1), Vector3.FORWARD)
	_mur.encaisser(1, _pres(-COTE, 2, 1), Vector3.FORWARD)
	await _images(3)
	_verifier(_mur.est_perce() and _chateau.cloche.sonne(), "percé : la cloche sonne")
	_verifier("(%d pierres," % (par_coup * coups) in place._invite.text, "une brèche : « %s »" % place._invite.text)
	var trouve := await _sous_le_clic(_pres(COTE, 1.8, -7), _pres(COTE, 1.0, 0))
	_verifier(trouve == place, "le clic dans la brèche est pour la réparation")

	_joueur.get_node("Regeneration").signaler_combat()
	await _images(2)
	_verifier(place.collision_layer != 0 and "Clic droit : réparer" in place._invite.text
		and _sac.compter("pierre") == par_coup * coups, "en plein combat aussi, il pourrait réparer : « %s »" % place._invite.text)
	_calmer()
	await _placer(_pres(COTE, 0.2, -12.0))
	_verifier(not place.a_portee() and not place._invite.visible, "de loin : rien")
	await _placer(_pres(COTE - 2.5, 0.2, -3.0))
	_verifier(place.a_portee() and place.clic_droit(), "du bord de la brèche, il répare")
	await _images(3)
	_verifier(_mur.etat() == [1, 0] and _sac.compter("pierre") == 0 and not _libre(COTE, 1.0) and _plein(COTE, 1.0),
		"%d pierres dépensées, la brèche est refermée ; l'autre moitié attend" % (par_coup * coups))
	_mur.reparer()

	print("-- Réparer la tour d'un mur --")
	var solidite := int(_mur.reglages["tour"]["coups"])
	var torches := _torches(_mur)
	place = _a_reparer(_mur, 0)
	_sac.ajouter("pierre", par_coup * solidite)
	_calmer()
	await _placer(_pres(0, 0.2, -4.5))
	for i in solidite:
		_verifier(not _mur._est_tombee(MurCassable.MILIEU), "coup %d : debout" % i)
		_mur.encaisser(1, _pres(0, 2, 3), Vector3.FORWARD)
	await _images(3)
	_verifier(_mur._est_tombee(MurCassable.MILIEU) and _libre(0, 1.0) and not _libre(COTE, 1.0), "la tour est tombée, on passe à sa place")
	_verifier(torches.all(func(n: Node3D) -> bool: return not n.visible), "ses torches (%d) sont parties avec elle" % torches.size())
	_verifier("la tour" in place._invite.text and "(%d pierres," % (par_coup * solidite) in place._invite.text, "« %s »" % place._invite.text)
	_verifier(place.a_portee() and place.clic_droit(), "il la relève")
	await _images(3)
	_verifier(_mur.etat() == [0, 0] and _sac.compter("pierre") == 0 and not _libre(0, 1.0)
		and torches.all(func(n: Node3D) -> bool: return n.visible), "debout, torches comprises, pierres dépensées")


func _tester_les_breches_du_chateau() -> void:
	print("-- Par toutes les brèches du château --")
	var cartes := {false: Navigation.pour(_porte), true: Navigation.pour_un_gros(_porte, 1.35, 4.6, -0.5)}
	var tours := {}
	for gros: bool in cartes:
		await _attendre(cartes[gros].est_prete, 120.0)
		tours[gros] = _tour(cartes[gros])
	var breches := 0
	for mur: Node in _chateau.murs.values():
		_mur = mur
		for cote: int in [-1, 1]:
			breches += int(mur.encaisser(99, _pres(cote * COTE, 2, 1), Vector3.FORWARD))
	_verifier(breches == 12, "%d moitiés de mur se percent, les deux qui portent une porte tiennent" % breches)
	for gros: bool in cartes:
		var navigation: Node = cartes[gros]
		await _carte_a_jour(navigation, tours[gros])
		var fautes := []
		for nom: String in _chateau.murs:
			for cote: int in [-1, 1]:
				if not _chateau.murs[nom].casse_ici(_chateau.murs[nom].milieu(cote)):
					continue
				var pan: Node3D = _chateau.murs[nom].pan
				var rates := _demi_tours(pan, navigation, cote * COTE, 1.4 if gros else 2.4)
				if not rates.is_empty():
					fautes.append("%s %d : %d, %s" % [nom, cote, rates.size(), rates.slice(0, 2)])
		_verifier(fautes.is_empty(), "%s ne fait demi-tour dans aucune des 12 brèches : %s" % [
			"un éléphant" if gros else "un ennemi ordinaire", fautes])
	for mur: Node in _chateau.murs.values():
		mur.reparer()
	await _images(5)


# [param x] : le héros et lui face à face, là le long du mur. Du côté d'une porte, il doit
# aller ouvrir l'autre moitié.
func _tester_l_elephant(nom: String, x: float) -> void:
	print("-- Un éléphant contre %s, à %.1f m du milieu --" % [nom, x])
	_mur = _chateau.murs[nom]
	var dehors := 1.0 if _pres(0, 0, 5).z > _pres(0, 0, 0).z else -1.0
	await _placer(_sol(x, -7.0 * dehors))
	_personnage.restaurer_tout()
	_elephant = Apparition.creer(ID)
	_elephant.position = _sol(x + 1.0, 15.0 * dehors)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	var perce := await _attendre(func() -> bool: return _mur.est_perce(), 90.0)
	_verifier(perce >= 0.0, "héros dans la cour : le mur est percé en %.0f s" % perce)
	var passe := await _attendre(func() -> bool: return _mur.pan.to_local(_elephant.global_position).z * dehors < -2.0, 20.0)
	_verifier(passe >= 0.0, "et il entre, en %.1f s" % passe)
	_elephant.free()
	_personnage.restaurer_tout()
	_mur.reparer()
	await _images(3)


# La porte est tombée et le héros se voit derrière : il ne tente pas l'arche, trop étroite,
# et ouvre tout de suite le mur d'à côté.
func _tester_l_elephant_devant_une_porte_tombee() -> void:
	print("-- Un éléphant devant %s, tombée --" % _porte.reglages["nom"])
	await _fermer()
	_porte.encaisser(int(_porte.reglages["coups"]), _porte.global_position, Vector3.RIGHT)
	_mur = _porte.mur_a_ouvrir
	await _placer(_devant_la_porte(0, 0.2, -7))
	_personnage.restaurer_tout()
	_elephant = Apparition.creer(ID)
	_elephant.position = Vector3(0, float(PlaceDeCombat.terrain(_porte, _devant_la_porte(0, 1.5, 14))) + 0.1, 0) \
		+ _devant_la_porte(0, 0, 14) * Vector3(1, 0, 1)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	_fins.clear()
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void: _fins.append([resultat, contre]))
	await _images(5)
	_verifier(_porte.est_perce() and _passe_t_on(0, 1.5) and not _elephant._voit_sa_cible(), "le héros est droit derrière l'arche : il ne le charge pas par là")
	var suivi := {"arche": INF, "plante": 0.0, "pire": 0.0}
	var dehors := signf(_mur.pan.to_local(_elephant.global_position).z)
	var suivre := func() -> void:
		suivi["arche"] = minf(suivi["arche"], _porte.to_local(_elephant.global_position).z)
		var bouge: bool = _elephant.charge != _elephant.Charge.AUCUNE or _elephant._recharge > 0.0 \
			or _elephant.get_real_velocity().length() > 0.2 or absf(angle_difference(_elephant._cap, _elephant._cap_voulu)) > 0.02
		suivi["plante"] = 0.0 if bouge else suivi["plante"] + 1.0 / Engine.physics_ticks_per_second
		suivi["pire"] = maxf(suivi["pire"], suivi["plante"])
	physics_frame.connect(suivre)
	var premier := await _attendre(func() -> bool: return _mur.etat().max() > 0, 20.0)
	_verifier(premier >= 0.0, "premier coup dans %s au bout de %.0f s" % [_mur.pan.name, premier])
	var perce := await _attendre(func() -> bool: return _mur.est_perce(), 60.0)
	physics_frame.disconnect(suivre)
	_verifier(perce >= 0.0 and _fins.all(func(f: Array) -> bool: return f == ["mur", _mur.pan]),
		"percé %.0f s plus tard, toutes ses charges contre lui : %s" % [perce, _fins.map(func(f: Array) -> String: return f[0])])
	_verifier(suivi["arche"] > 2.0, "il ne s'est jamais engagé sous l'arche (au plus près : %.1f m)" % suivi["arche"])
	_verifier(suivi["pire"] < 1.0, "ni resté planté (au plus %.1f s sans bouger)" % suivi["pire"])
	var passe := await _attendre(func() -> bool: return _mur.pan.to_local(_elephant.global_position).z * dehors < -2.0, 20.0)
	_verifier(passe >= 0.0, "et il entre par la brèche, en %.1f s" % passe)
	_elephant.free()
	_personnage.restaurer_tout()
	_mur.reparer()
	_porte.reparer()
	await _images(3)


# --- La partie ---------------------------------------------------------------------

func _lire() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FICHIER))


func _ecrire(donnees: Dictionary) -> void:
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	fichier.store_string(JSON.stringify(donnees))
	fichier.close()


func _nettoyer() -> void:
	for nom in DirAccess.get_files_at("user://"):
		if nom.begins_with(FICHIER.get_file()):
			DirAccess.remove_absolute("user://" + nom)


func _tester_la_sauvegarde() -> void:
	print("-- Dans la sauvegarde --")
	_nettoyer()
	await _fermer()
	_chateau.murs["Mur_Nord_1"].encaisser(99, _chateau.murs["Mur_Nord_1"].milieu(-1), Vector3.FORWARD)
	_chateau.murs["Mur_Est_2"].encaisser(2, _chateau.murs["Mur_Est_2"].milieu(1), Vector3.FORWARD)
	_chateau.murs["Mur_Sud_1"].encaisser(2, _chateau.murs["Mur_Sud_1"].milieu(0), Vector3.FORWARD)
	for i in int(_porte.reglages["coups"]):
		_porte.encaisser(1, _porte.global_position, Vector3.RIGHT)
	var attendu := {"murs": {"Mur_Nord_1": [3, 0], "Mur_Est_2": [0, 2], "Mur_Sud_1": [0, 0, 0, 0, 2, 0, 0]}, "portes": {
		"GrandePorte": {"coups": 3, "ouverte": false}, "PorteGauche": {"coups": 0, "ouverte": true}, "PorteDroite": {"coups": 0, "ouverte": true}}}
	_verifier(_sauvegarde.chateau == attendu, "les murs abîmés et les trois portes sont notés : %s" % [_sauvegarde.chateau])

	var auto := Sauvegarde.new()
	auto.chemin = FICHIER
	var joueur := Joueur.new()
	auto.sauvegarder(Vector3.ZERO, joueur)
	_verifier(not _lire()["partie"].has("chateau"), "château entier : rien de plus dans le fichier")
	auto.chateau = attendu.duplicate(true)
	auto.sauvegarder(Vector3.ZERO, joueur)
	auto.chateau = {}
	_verifier(auto.charger(joueur)["reussite"] and auto.chateau == attendu, "relu : %s" % [auto.chateau])
	var donnees := _lire()
	donnees["partie"]["chateau"]["murs"].merge({"a": "?", "b": [1.0], "c": [-1.0, 0.0], "d": [1e30, 0.0], "e": null, "f": [1.0, 2.0, 3.0]})
	_ecrire(donnees)
	_verifier(auto.charger(joueur)["reussite"] and auto.chateau == attendu, "murs illisibles ignorés")
	donnees["partie"]["chateau"] = [3]
	_ecrire(donnees)
	_verifier(auto.charger(joueur)["reussite"] and auto.chateau == {"murs": {}, "portes": {}}, "château illisible : comme neuf")
	donnees["partie"].erase("chateau")
	_ecrire(donnees)
	_verifier(auto.charger(joueur)["reussite"] and auto.chateau.is_empty(), "une ancienne sauvegarde se relit")
	auto.free()
	joueur.free()
	_nettoyer()

	_lignes.append("-- relecture --")
	var avant := _lignes.size()
	await _ouvrir_le_chateau()
	await _images(5)
	_verifier(_chateau.murs["Mur_Nord_1"].etat() == [3, 0] and _chateau.murs["Mur_Est_2"].etat() == [0, 2]
		and _chateau.murs["Mur_Sud_1"].etat() == [0, 0, 0, 0, 2, 0, 0] and _porte.est_perce(),
		"carte rouverte : les mêmes dégâts")
	_mur = _chateau.murs["Mur_Nord_1"]
	_verifier(_libre(-COTE, 1.0) and not _libre(COTE, 1.0) and _passe_t_on(0, 1.0), "on repasse par la brèche et par l'arche")
	# Les autres lignes de combat ne sont pas d'ici : un éléphant de la carte charge peut-être.
	var des_murs: Array = _chateau.murs.keys() + _chateau.portes.values().map(func(porte: Node) -> String: return porte.reglages["nom"])
	var bruits := _lignes.slice(avant).filter(func(l: String) -> bool:
		return l.begins_with("[château]") or des_murs.any(func(nom: String) -> bool: return l.begins_with("[combat] %s : " % nom)))
	_verifier(not _chateau.cloche.sonne() and bruits.is_empty(), "sans bruit : c'était déjà arrivé (%s)" % [bruits])
	var navigation := Navigation.pour(_porte)
	await _attendre(navigation.est_prete, 120.0)
	await _images(5)
	_verifier(_chemin_par_la_porte(navigation) < 16.0, "les ennemis le savent aussi")


func _tester_la_mort() -> void:
	print("-- La mort qui fait tout perdre --")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", true)
	_sauvegarde.chemin = FICHIER
	_sauvegarde.actif = true
	_sauvegarde.suivre(_joueur)  # la carte s'est ouverte sans sauvegarde : il n'était pas suivi
	_verifier(_sauvegarde._sauvegarder_partie() and _lire()["partie"].has("chateau"), "les dégâts sont dans la partie")
	_verifier(_sauvegarde.perdre_la_partie(Vector3.ZERO) and _sauvegarde.chateau.is_empty()
		and not _lire()["partie"].has("chateau"), "la partie neuve a un château neuf")
	_sauvegarde.actif = false
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_nettoyer()


func _tester_la_trace() -> void:
	print("-- Le journal de partie --")
	var trace := RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE_CHATEAU))["trace"])
	var vues := _lignes.filter(func(ligne: String) -> bool: return trace.search(ligne) != null)
	for morceau: String in ["Mur_Sud_2 : percé", "la grande porte : enfoncée",
			"la porte de gauche : enfoncée", "la porte de droite : enfoncée", "la cloche sonne", "réparé : le mur", "réparé : la grande porte"]:
		_verifier(vues.any(func(ligne: String) -> bool: return morceau in ligne), "la trace de sa fiche retrouve « %s »" % morceau)
	print("   exemples : %s" % [vues.slice(-3)])
