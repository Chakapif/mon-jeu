extends "res://scripts/test_elephant.gd"
## =============================================================================
## test_mur_cassable.gd — Un mur se fissure, se perce, laisse passer, se répare
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_mur_cassable.gd
## Code 1 si échec.

const MurCassable := preload("res://scripts/mur_cassable.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const FICHE := "res://scripts/bdd/data/fiches_essais/murs_cassables.json"
const COTE := 6.3  # m, de la tour au milieu de la brèche

## Une carte des chemins où tout chemin s'arrête sur place : le héros est enfermé.
class Impasse extends Node:
	func chemin(de: Vector3, _a: Vector3) -> PackedVector3Array:
		return PackedVector3Array([de, de])
	func est_prete() -> bool:
		return true

var _mur: Node3D
var _impasse := Impasse.new()


func _tout_tester() -> void:
	root.get_node("Sauvegarde").actif = false
	_personnage = root.get_node("Joueur").personnage
	print("-- Carte de jeu : rien ne change --")
	await _ouvrir("jeu")
	_verifier(get_nodes_in_group(MurCassable.GROUPE).is_empty(), "système éteint : aucun mur cassable")
	_verifier(Navigation.pour(_joueur)._maillage.edge_max_length == 0.0, "et la même carte des chemins qu'avant")

	print("-- Carte d'essai --")
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	# Les murs du château ont leur propre test (test_chateau_cassable.gd).
	Catalogue.forcer_systeme("chateau_cassable", false)
	await _ouvrir("essai")
	var murs := get_nodes_in_group(MurCassable.GROUPE)
	_verifier(murs.size() == 1 and murs[0].pan.name == "MurIsole", "un seul mur cassable, à part")
	_mur = murs[0]
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	await _tester_les_etats()
	await _tester_les_chemins()
	await _tester_les_places_du_mur()
	await _tester_le_passage()
	await _tester_reparer()
	await _tester_la_charge()
	await _tester_contourner()
	await _tester_tout_abattre()
	await _tester_la_tour_seule()
	await _tester_rien_ne_resiste()
	await _tester_un_pan_du_chateau()
	await _tester_deux_pans_voisins()
	await _tester_un_pan_en_morceaux()


# Un point du mur : x le long du pan, y en hauteur, z devant (+) ou derrière (-).
func _pres(x: float, y: float, z: float) -> Vector3:
	return _mur.pan.to_global(Vector3(x, y, z))


# Au sol, à la même place.
func _sol(x: float, z: float) -> Vector3:
	var ici := _pres(x, 0, z)
	return Vector3(ici.x, float(PlaceDeCombat.terrain(_mur, ici + Vector3.UP * 5.0)) + 0.1, ici.z)


func _libre(x: float, y: float) -> bool:
	return _joueur.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
		_pres(x, y, 4), _pres(x, y, -4), Calques.DECOR)).is_empty()


# Le modèle a-t-il encore de la pierre à cet endroit ?
func _plein(x: float, y: float) -> bool:
	var maille: MeshInstance3D = _mur._maille
	var vers := maille.global_transform.affine_inverse()
	var tri := maille.mesh.generate_triangle_mesh()
	return not tri.intersect_ray(vers * _pres(x, y, 4), (vers.basis * (_pres(0, 0, -1) - _pres(0, 0, 0))).normalized()).is_empty()


func _tester_les_etats() -> void:
	print("-- Fissuré, puis percé --")
	var signaux := []
	_mur.fissure.connect(func(reste: int) -> void: signaux.append(reste))
	_mur.perce.connect(func() -> void: signaux.append("percé"))
	var lignes := []
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: lignes.append(ligne))
	var coups: int = _mur.reglages["coups"]
	_verifier(_plein(COTE, 1.0) and _plein(COTE, 5.0) and not _libre(COTE, 1.5), "entier : plein du sol au sommet")
	for i in coups - 1:
		_mur.encaisser(1, _pres(COTE, 2, 1), -_mur.pan.global_basis.z)
		await _images(3)
	_verifier(not _plein(COTE, 5.0) and _plein(COTE, 0.5) and _mur.has_node("Fissures"),
		"après %d coups : entaillé en haut, fissuré, encore debout" % (coups - 1))
	_verifier(not _libre(COTE, 1.5), "fissuré, il arrête toujours")
	_mur.encaisser(1, _pres(COTE, 2, 1), -_mur.pan.global_basis.z)
	await _images(3)
	_verifier(not _plein(COTE, 0.5) and not _plein(COTE, 5.0) and _mur.est_perce(), "au dernier coup, percé jusqu'au sol")
	_verifier(_libre(COTE, 1.0) and _libre(COTE - 2.5, 1.0) and _libre(COTE + 2.5, 1.0), "on y passe sur 5 m au moins")
	_verifier(_plein(0.0, 3.0) and not _libre(0.0, 1.0) and _plein(-COTE, 3.0) and not _libre(-COTE, 1.0),
		"la tour et l'autre moitié tiennent")
	_tester_la_pierre()
	_verifier(signaux == range(coups - 1, 0, -1) + ["percé"], "annoncés un par un : %s" % [signaux])
	var trace := RegEx.create_from_string(JSON.parse_string(FileAccess.get_file_as_string(FICHE))["trace"])
	lignes = lignes.filter(func(ligne: String) -> bool: return trace.search(ligne) != null)
	_verifier(lignes.size() == coups + 1 and "un reste de mur : écroulé" in lignes[-1],
		"la trace de sa fiche les retrouve tous dans le journal, et le bout trop petit tombé avec : %s" % [lignes])
	_verifier(not _mur.encaisser(1, _pres(COTE, 2, 1), Vector3.FORWARD), "percé, il n'encaisse plus")


# La carte d'essai habille ses murs d'une image de pierre : sans elle, l'intérieur
# et les débris sortent tout blancs.
func _tester_la_pierre() -> void:
	var mur: BaseMaterial3D = _mur._entier.surface_get_material(0)
	var eclats: CPUParticles3D = _mur.find_children("Eclats*", "CPUParticles3D", false, false)[-1]
	var pieces := {"intérieur": _mur.get_node("Tranche").material_override,
		"gravats": _mur.get_node("Gravats").material_override, "éclats": eclats.mesh.surface_get_material(0)}
	_verifier(mur.albedo_texture != null, "le mur a son image de pierre")
	# Un mur déplié à la main dit la taille de son image : les débris, eux, n'ont pas de dépliage.
	var a_la_main: bool = _mur.pan.has_meta(MurCassable.IMAGE)
	var taille: Vector3 = Vector3.ONE / float(_mur.pan.get_meta(MurCassable.IMAGE)) if a_la_main else mur.uv1_scale
	for nom: String in pieces:
		var matiere: BaseMaterial3D = pieces[nom]
		_verifier(matiere.albedo_texture == mur.albedo_texture and matiere.uv1_triplanar == (a_la_main or mur.uv1_triplanar)
			and matiere.normal_texture == mur.normal_texture and matiere.uv1_scale.is_equal_approx(taille),
			"%s : la même pierre que le mur" % nom)
		var de_plus: float = matiere.albedo_color.r / _mur._teinte_du_mur().r
		_verifier(matiere != mur and de_plus > 1.0 and de_plus < 1.2, "%s : à peine plus clair que lui (%.2f fois)" % [nom, de_plus])


func _longueur(route: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, route.size()):
		total += route[i].distance_to(route[i - 1])
	return total


# Godot refait la carte en tâche de fond : elle change 2 à 20 images plus tard, selon la
# charge de la machine. On attend qu'elle ait changé depuis [param avant], puis se taise.
func _carte_a_jour(navigation: Node, avant: int) -> void:
	var tour := avant
	var calme := 0
	for i in 600:
		await process_frame
		var ici: int = NavigationServer3D.map_get_iteration_id(navigation._carte)
		calme = calme + 1 if ici == tour else 0
		tour = ici
		# Deux cartes coup sur coup : la seconde attend son tour (navigation_ennemis.gd).
		if tour != avant and calme >= 10 and navigation.est_a_jour():
			return


func _tester_les_chemins() -> void:
	print("-- Les ennemis en tiennent compte --")
	for gros in [false, true]:
		var navigation: Node = Navigation.pour_un_gros(_mur, 1.35, 4.6, -0.5) if gros else Navigation.pour(_mur)
		var debut := Time.get_ticks_msec()
		while not navigation.est_prete() and Time.get_ticks_msec() - debut < 120000:
			await process_frame
		await _carte_a_jour(navigation, -1)  # le passage de la brèche est posé un peu après la carte
		var a := _pres(COTE, 0, 9)
		var b := _pres(COTE, 0, -9)
		var ouvert := _longueur(navigation.chemin(a, b))
		var tour: int = NavigationServer3D.map_get_iteration_id(navigation._carte)
		_mur.reparer()
		await _carte_a_jour(navigation, tour)
		var ferme := _longueur(navigation.chemin(a, b))
		tour = NavigationServer3D.map_get_iteration_id(navigation._carte)
		for i in int(_mur.reglages["coups"]):
			_mur.encaisser(1, _pres(COTE, 2, 1), -_mur.pan.global_basis.z)
		await _carte_a_jour(navigation, tour)
		var nom := "un gros" if gros else "un ennemi ordinaire"
		_verifier(navigation.est_prete() and ouvert > 15.0 and ouvert < 21.0 and ferme > ouvert + 1.0,
			"%s : %.1f m par la brèche, %.1f m quand le mur est entier" % [nom, ouvert, ferme])


# La carte des chemins est une grille : selon la place du mur, ses cases tombent
# autrement, et un éléphant engagé dans la brèche ressortait.
func _tester_les_places_du_mur() -> void:
	print("-- Engagé dans la brèche, il continue, où que soit le mur --")
	var pan: Node3D = _mur.pan
	var depart := pan.global_position
	for decalage: Vector3 in [Vector3.ZERO, Vector3(0.5, 0, 0), Vector3(0, 0, 0.5), Vector3(0.25, 0, 0.75), Vector3(1, 0, 1)]:
		pan.global_position = depart + decalage
		await _images(2)
		for gros: bool in [false, true]:
			var navigation := await _nouvelle_carte_des_chemins(gros)
			var rates := _demi_tours(_mur.pan, navigation, COTE, 1.4 if gros else 2.4)
			_verifier(rates.is_empty(), "mur décalé de %s, %s : aucun demi-tour (%d : %s)" % [
				decalage, "un gros" if gros else "un ennemi ordinaire", rates.size(), rates.slice(0, 3)])
	pan.global_position = depart
	await _images(2)
	for gros: bool in [false, true]:
		await _nouvelle_carte_des_chemins(gros)


func _nouvelle_carte_des_chemins(gros: bool) -> Node:
	var nom := Navigation.nom_d_un_gros(1.35, 4.6) if gros else Navigation.NOM
	if current_scene.has_meta(nom):
		current_scene.get_meta(nom).free()
		current_scene.remove_meta(nom)
	var navigation: Node = Navigation.pour_un_gros(_mur, 1.35, 4.6, -0.5) if gros else Navigation.pour(_mur)
	var debut := Time.get_ticks_msec()
	while not navigation.est_prete() and Time.get_ticks_msec() - debut < 120000:
		await process_frame
	await _images(5)
	return navigation


# D'où, dans l'ouverture ou juste devant, le chemin vers l'autre côté repart en arrière.
# [param passage] : le mur ou la porte. [param milieu] : m, de son milieu à celui de
# l'ouverture. [param large] : m, de là au centre de l'ennemi le plus de côté.
func _demi_tours(passage: Node3D, navigation: Node, milieu: float, large: float) -> Array[Vector2]:
	var rates: Array[Vector2] = []
	for sens: int in [1, -1]:
		var buts := _buts_droit_devant(passage, navigation, milieu, sens)
		if buts.is_empty():
			rates.append(Vector2(0.0, -9.0 * sens))
		for but: Vector3 in buts:
			for pas_z in range(-6, 7):
				for pas_x in range(-4, 5):
					var ici := Vector3(milieu + pas_x * large / 4.0, 0, pas_z * 0.4)
					var route: PackedVector3Array = navigation.chemin(passage.to_global(ici), but)
					if route.size() < 2 or (passage.to_local(_prochain(passage.to_global(ici), route)).z - ici.z) * sens > 0.05:
						rates.append(Vector2(ici.x - milieu, ici.z))
	return rates


# À 9 m de l'autre côté, en face ou de biais, là où l'on va tout droit en sortant. Derrière
# une forge ou un étal, faire le tour par une autre brèche est parfois le plus court. Rien
# d'accessible à 9 m : juste à la sortie. Une tour tout contre (Mur_Ouest) : de biais, à côté d'elle.
func _buts_droit_devant(passage: Node3D, navigation: Node, milieu: float, sens: int) -> Array[Vector3]:
	var buts: Array[Vector3] = []
	var sortie := passage.to_global(Vector3(milieu, 0, -4.5 * sens))
	var gardes := [0, 0, 0]  # à 9 m, juste à la sortie, de biais
	for place: Vector3 in [Vector3(-4, 9, 0), Vector3(0, 9, 0), Vector3(4, 9, 0), Vector3(0, 5.5, 1), Vector3(-5, 6, 2), Vector3(5, 6, 2)]:
		var rang := int(place.z)
		if range(rang).any(func(i: int) -> bool: return gardes[i] > 0):
			break
		var but := passage.to_global(Vector3(milieu + place.x, 0, -place.y * sens))
		var route: PackedVector3Array = navigation.chemin(sortie, but)
		if not route.is_empty() and Bulle.distance_a_plat(route[-1], but) < 1.5 \
				and _longueur(route) < Bulle.distance_a_plat(sortie, but) * 1.3 + 1.0:
			buts.append(but)
			gardes[rang] += 1
	print("   %s, à %.1f m, côté %s : %d but(s) gardé(s) sur 3%s" % [passage.name, milieu, "-Z" if sens > 0 else "+Z", gardes[0],
		"" if gardes[0] > 0 else ", un juste à la sortie" if gardes[1] > 0 else ", %d de biais" % gardes[2] if gardes[2] > 0
		else ", rien d'accessible"])
	return buts


# Le point que l'ennemi suit : il saute les plus proches (_vers_prochain_point, ennemi.gd).
func _prochain(ici: Vector3, route: PackedVector3Array) -> Vector3:
	for i in range(1, route.size()):
		if Bulle.distance_a_plat(ici, route[i]) > 0.3:
			return route[i]
	return route[-1]


func _tester_le_passage() -> void:
	print("-- Un squelette passe par la brèche --")
	_joueur.global_position = _sol(COTE, -9)
	var squelette := Apparition.creer("squelette_guerrier")
	squelette.position = _sol(COTE, 9)
	squelette.set_meta("poste_bulle", true)
	current_scene.add_child(squelette)
	squelette.rejoindre(8.0)  # le héros est plus loin que sa détection
	var temps := await _attendre(func() -> bool: return _mur.pan.to_local(squelette.global_position).z < -2.0, 8.0)
	_verifier(temps >= 0.0, "de l'autre côté en %.1f s" % temps)
	squelette.free()
	_personnage.restaurer_tout()


func _tester_reparer() -> void:
	print("-- Réparé --")
	_mur.reparer()
	await _images(3)
	_verifier(_plein(COTE, 0.5) and _plein(COTE, 5.0) and not _libre(COTE, 1.0) and not _mur.est_perce()
		and _mur.get_child_count() == 0, "entier de nouveau, sans gravats ni fissures")
	var murs := get_first_node_in_group("systeme_murs_cassables")
	_joueur.global_position = _sol(-COTE, 4)
	_verifier("fissuré" in murs.commande(PackedStringArray()) and _mur._coups == {-1: 1, 1: 0},
		"/mur frappe le côté le plus proche")
	_verifier("réparés" in murs.commande(PackedStringArray(["reparer"])) and _mur._coups == {-1: 0, 1: 0}, "/mur reparer")


func _tester_la_charge() -> void:
	print("-- L'éléphant contre le mur --")
	_joueur.global_position = _sol(COTE, -7)
	_joueur.reset_physics_interpolation()
	_personnage.restaurer_tout()
	_elephant = Apparition.creer(ID)
	_elephant.position = _sol(COTE, 14)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_fins.clear()
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void: _fins.append([resultat, contre]))
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	var pv := _personnage.obtenir_pv()
	var temps := await _attendre(func() -> bool: return _mur.est_perce(), 60.0)
	_verifier(temps >= 0.0 and _fins.all(func(f: Array) -> bool: return f == ["mur", _mur.pan]),
		"héros caché derrière : il frappe le mur sans s'en éloigner, percé en %.0f s et %d charges : %s" % [
			temps, _fins.size(), _fins.map(func(f: Array) -> String: return f[0])])
	_verifier(_personnage.obtenir_pv() == pv, "derrière le mur, le héros n'a rien")
	var passe := await _attendre(func() -> bool: return _mur.pan.to_local(_elephant.global_position).z < 0.0, 10.0)
	_verifier(passe >= 0.0, "puis il passe par la brèche, en %.1f s" % passe)
	_elephant.free()
	_mur.reparer()
	_personnage.restaurer_tout()


# Un éléphant en chasse devant le mur, à [param z] mètres, héros à la place voulue.
func _assiegeant(z: float, place_heros: Vector3) -> void:
	_mur.reparer()
	_personnage.restaurer_tout()
	_joueur.global_position = place_heros
	_joueur.reset_physics_interpolation()
	_elephant = Apparition.creer(ID)
	_elephant.position = _sol(COTE, z)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_elephant._changer_etat(_elephant.Etat.POURSUITE)
	await _images(5)


func _ecart_au_heros() -> float:
	return Vector2(_elephant.global_position.x - _joueur.global_position.x,
		_elephant.global_position.z - _joueur.global_position.z).length()


func _tester_contourner() -> void:
	print("-- Il ne reste pas planté devant --")
	await _assiegeant(14.0, _sol(COTE, -7))
	await _attendre(func() -> bool: return _mur._coups[1] == 1, 15.0)
	await _attendre(_phase(_elephant.Charge.AUCUNE), 6.0)
	await _images(100)
	var defenses: float = _mur.pan.to_local(_elephant.global_position + _elephant.avant() * _elephant._museau()).z
	_verifier(defenses > 1.0 and _mur._coups[1] == 1, "entre deux charges, il recule : défenses à %.1f m du mur" % defenses)
	_joueur.global_position = _sol(-COTE - 14.0, 8)
	var loin := _ecart_au_heros()
	var temps := await _attendre(func() -> bool: return _ecart_au_heros() < loin - 6.0, 15.0)
	_verifier(temps >= 0.0 and _mur._coups == {-1: 0, 1: 1},
		"héros passé d'un autre côté : il laisse le mur et le suit en %.1f s" % temps)
	_elephant.free()

	await _assiegeant(10.0, _sol(COTE, -26))
	_verifier(_joueur.global_position.y > PlaceDeCombat.NIVEAU_EAU, "héros au sec, à %.0f m" % _ecart_au_heros())
	temps = await _attendre(func() -> bool: return _mur.pan.to_local(_elephant.global_position).z < 0.0, 30.0)
	_verifier(temps >= 0.0 and _mur._coups == {-1: 0, 1: 0}, "héros loin derrière : il contourne le mur en %.1f s" % temps)
	_elephant.free()

	await _assiegeant(10.0, _sol(COTE, -26))
	_elephant._navigation = _impasse
	temps = await _attendre(func() -> bool: return _mur._coups[1] > 0, 15.0)
	_verifier(temps >= 0.0, "loin aussi, mais aucun chemin n'y mène : il frappe le mur, en %.1f s" % temps)
	_elephant.free()
	_mur.reparer()
	_personnage.restaurer_tout()


# Une vraie charge, droit dans le mur, à [param x] mètres de la tour. Rend son résultat.
func _charger_en(x: float) -> Array:
	_elephant._annuler_la_charge()
	_elephant.global_position = _sol(x, 8.5)
	_elephant.velocity = Vector3.ZERO
	_elephant.reset_physics_interpolation()
	await _images(2)
	_fins.clear()
	_elephant.charger((_pres(x, 0, 0) - _pres(x, 0, 8.5)).normalized(), 9.0)
	await _attendre(func() -> bool: return not _fins.is_empty(), 10.0)
	return _fins[0] if not _fins.is_empty() else ["rien", null]


# Combien de charges au même endroit avant que ce morceau tombe.
func _abattre_en(x: float, piece: int, au_plus := 8) -> int:
	for i in au_plus:
		var fin: Array = await _charger_en(x)
		if fin != ["mur", _mur.pan]:
			print("   en %.1f m, charge %d : %s" % [x, i + 1, fin])
			return -1
		await _images(2)
		if _mur._est_tombee(piece):
			return i + 1
	return -1


func _un_elephant_pour_charger() -> void:
	_mur.reparer()
	_personnage.restaurer_tout()
	_joueur.global_position = _sol(0, 40)
	_joueur.reset_physics_interpolation()
	_elephant = Apparition.creer(ID)
	_elephant.position = _sol(0, 8.5)
	_elephant.set_meta("poste_bulle", true)
	current_scene.add_child(_elephant)
	_elephant.charge_finie.connect(func(resultat: String, contre: Node) -> void: _fins.append([resultat, contre]))
	await _images(5)


# Jusqu'où les fentes de la tour montent, en mètres.
func _haut_des_fentes() -> float:
	var fentes := _mur.get_node_or_null("FentesDeLaTour") as MeshInstance3D
	return fentes.get_aabb().end.y if fentes != null else 0.0


# Les points encore dessinés plus haut que les créneaux.
func _en_l_air() -> Array:
	var trouves := []
	for maille: MeshInstance3D in _mur._morceaux:
		var vers: Transform3D = _mur.pan.global_transform.affine_inverse() * maille.global_transform
		for point in maille.mesh.get_faces():
			if (vers * point).y > _mur.taille_courtine().y + MurCassable.CRENEAUX:
				trouves.append((vers * point).snappedf(0.1))
	return trouves


func _tester_tout_abattre() -> void:
	print("-- L'éléphant abat la tour, puis chaque reste --")
	await _un_elephant_pour_charger()
	var tour: Dictionary = _mur.reglages["tour"]
	var hauteurs := []
	var fissure := func(_reste: int) -> void: hauteurs.append(_haut_des_fentes())
	_mur.fissure.connect(fissure)
	var charges := await _abattre_en(0.0, MurCassable.MILIEU)
	_mur.fissure.disconnect(fissure)
	_verifier(charges == int(tour["coups"]), "la tour tombe en %d charges (réglé à %d)" % [charges, tour["coups"]])
	_verifier(hauteurs.size() == charges - 1 and range(1, hauteurs.size()).all(func(i: int) -> bool: return hauteurs[i] > hauteurs[i - 1] + 0.3),
		"à chaque charge les fentes montent plus haut : %s m" % [hauteurs.map(func(h: float) -> float: return snappedf(h, 0.1))])
	_verifier(_libre(0.0, 1.0) and _libre(0.0, 7.0) and not _plein(0.0, 2.0) and not _plein(0.0, 9.0), "plus rien au milieu, du sol au toit")
	_verifier(_en_l_air().is_empty(), "rien ne reste en l'air au-dessus d'elle : %s" % [_en_l_air().slice(0, 3)])
	_verifier(_libre(1.5, 1.0) and _libre(-1.5, 1.0) and not _libre(COTE, 1.0) and not _libre(-COTE, 1.0), "les deux moitiés tiennent encore")
	var blocs: MultiMeshInstance3D = _mur._eboulis[MurCassable.MILIEU]
	_verifier(blocs.multimesh.instance_count > 40 and blocs.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"%d blocs par terre, aucun n'arrête personne" % blocs.multimesh.instance_count)
	await _attendre(func() -> bool: return not blocs.is_processing(), 5.0)
	var pire := 0.0
	for i in blocs.multimesh.instance_count:
		pire = maxf(pire, blocs.multimesh.get_instance_transform(i).origin.y)
	_verifier(pire < 1.5 and not blocs.is_processing(), "tous retombés (le plus haut à %.1f m), et plus aucun calcul" % pire)
	for cote: int in [1, -1]:
		var pour_lui := await _abattre_en(cote * COTE, cote)
		_verifier(pour_lui == int(_mur.reglages["coups"]), "la moitié de %s : %d charges" % ["droite" if cote > 0 else "gauche", pour_lui])
		_verifier(_mur._est_tombee(cote * MurCassable.DEDANS) and _mur._est_tombee(cote * MurCassable.DEHORS),
			"ses deux bouts, trop petits pour tenir seuls, tombent avec elle")
	var debout := range(-19, 20).filter(func(i: int) -> bool: return not _libre(i / 2.0, 1.0) or _plein(i / 2.0, 1.0) or _plein(i / 2.0, 4.0))
	_verifier(debout.is_empty(), "tout le mur d'essai est ouvert, d'un bout à l'autre (%s)" % [debout])
	var fin: Array = await _charger_en(3.0)
	_verifier(fin[0] == "vide", "une charge de plus traverse sans rien toucher")
	var coups: Array = _mur.etat()
	_mur.reparer()
	_mur.remettre(coups)
	await _images(3)
	_verifier(coups.size() == 7 and _mur.etat() == coups and _libre(0.0, 1.0) and _mur._eboulis.size() == 5
		and _mur._eboulis.values().all(func(b: Node) -> bool: return not b.is_processing()), "relu d'une partie : pareil, déjà par terre")
	_mur.reparer()
	await _images(3)
	_verifier(_mur.etat() == [0, 0] and _mur._eboulis.is_empty() and _plein(0.0, 9.0) and _plein(9.5, 1.0)
		and range(-19, 20).all(func(i: int) -> bool: return not _libre(i / 2.0, 1.0)), "réparé : entier partout, sans un bloc")
	_elephant.free()


# L'autre ordre : les deux brèches d'abord. La tour n'est plus épaulée, ses bouts non plus.
func _tester_la_tour_seule() -> void:
	print("-- La tour seule entre deux brèches --")
	await _un_elephant_pour_charger()
	for cote: int in [1, -1]:
		_mur.encaisser(99, _pres(cote * COTE, 2, 1), Vector3.FORWARD)
	await _images(3)
	_verifier(not _libre(2.6, 1.0) and not _libre(-2.6, 1.0) and _mur._est_tombee(3) and _mur._est_tombee(-3),
		"les bouts pris dans la tour tiennent, ceux du dehors sont tombés")
	_verifier(await _abattre_en(2.6, MurCassable.DEDANS) == 1 and _libre(2.6, 1.0) and not _libre(1.0, 1.0),
		"un reste : une seule charge, la brèche s'élargit jusqu'à la tour")
	var charges := await _abattre_en(0.0, MurCassable.MILIEU)
	_verifier(charges == int(_mur.reglages["tour"]["coups_isolee"]), "la tour seule : %d charges" % charges)
	_verifier(_mur._est_tombee(-MurCassable.DEDANS) and _libre(-2.6, 1.0), "le dernier bout tombe avec elle")
	_elephant.free()
	_mur.reparer()
	await _images(3)


# Partout où ses défenses seraient arrêtées, quelque chose s'abîme, quoi qu'il reste du mur.
func _tester_rien_ne_resiste() -> void:
	print("-- Ce qui arrête un éléphant s'abîme toujours --")
	var espace := _joueur.get_world_3d().direct_space_state
	for deja: Array in [[], [COTE], [-COTE], [COTE, -COTE], [0.0], [0.0, COTE], [COTE, 2.6], [-COTE, COTE, -2.6]]:
		_mur.reparer()
		for x: float in deja:
			_mur.encaisser(99, _pres(x, 2, 1), Vector3.FORWARD)
		await _images(3)
		var fautes := []
		for pas in range(-40, 41):
			var x := pas / 4.0
			for ecart: float in [-0.5, 0.0, 0.5]:  # ses deux défenses et sa tête (elephant.gd)
				for face: float in [4.0, -4.0]:
					var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(_pres(x + ecart, 2.4, face), _pres(x + ecart, 2.4, 0), Calques.DECOR))
					if touche.get("collider") == _mur.pan and not _mur.tient_en(_pres(x, 2.4, 0)):
						fautes.append(x)
		_verifier(fautes.is_empty(), "déjà tombé en %s : rien ne l'arrête sans s'abîmer (%s)" % [deja, fautes])
	_mur.reparer()
	await _images(3)


# Ce que fera une carte qui nomme des pans du château.
func _tester_un_pan_du_chateau() -> void:
	print("-- Un pan du château --")
	for nom: String in ["Mur_Nord_1", "Mur_Est_2", "Mur_Ouest"]:
		var pan: StaticBody3D = current_scene.get_node("Chateau/" + nom)
		var avant := pan.global_transform
		_mur = MurCassable.rendre_cassable(pan, Catalogue.reglages_murs())
		_mur.encaisser(99, _pres(-COTE, 2, 1), -pan.global_basis.z)
		await _images(3)
		_verifier(_libre(-COTE, 1.0) and not _plein(-COTE, 1.0) and pan.global_transform == avant,
			"%s : percé, sans changer de place" % nom)
	_verifier(MurCassable.rendre_cassable(current_scene.get_node("Chateau/Corner_NW"), Catalogue.reglages_murs()) == null,
		"un coin n'est pas un pan droit : refusé")
	# Le pan qui sert de modèle au mur à part peut se casser lui aussi.
	Catalogue.reglages_murs()["murs"] = ["Mur_Sud_1"]
	var murs: Node3D = load("res://scripts/murs_cassables.gd").new()
	current_scene.add_child(murs)
	_verifier([murs.get_child(0), current_scene.get_node("Chateau/Mur_Sud_1")].all(func(pan: Node) -> bool:
		return MurCassable.de(pan) != null and MurCassable.de(pan).pan == pan), "Mur_Sud_1 et sa copie à part : chacun son mur")


# Deux pans qui se suivent : leurs bouts se tiennent l'un l'autre.
func _tester_deux_pans_voisins() -> void:
	print("-- Deux pans qui se suivent --")
	var murs := []
	for nom: String in ["Mur_Est_1", "Mur_Est_2"]:
		var pan: StaticBody3D = current_scene.get_node("Chateau/" + nom)
		murs.append(MurCassable.de(pan) if MurCassable.de(pan) != null else MurCassable.rendre_cassable(pan, Catalogue.reglages_murs()))
	var cotes := []  # de chacun, le côté qui touche l'autre
	for mur: Node3D in murs:
		mur.reparer()
	for cote: int in [-1, 1]:
		var voisin: Array = murs[0]._voisin(cote)
		if not voisin.is_empty() and voisin[0] == murs[1]:
			cotes = [cote, voisin[1]]
	_verifier(cotes.size() == 2, "chacun sait qui le continue")
	if cotes.size() < 2:
		return
	for i in 2:
		murs[i].encaisser(99, murs[i].milieu(cotes[i]), Vector3.RIGHT)
	await _images(3)
	_verifier(range(2).all(func(i: int) -> bool: return not murs[i]._est_tombee(MurCassable.DEHORS * cotes[i])),
		"une brèche de chaque côté : le poteau entre les deux tient")
	var bout: Vector3 = murs[0].pan.to_global(Vector3(cotes[0] * 9.7, 2, 0))
	_verifier(murs[0].tient_en(bout) and murs[0].encaisser(1, bout, Vector3.RIGHT), "un choc dessus : il casse")
	_verifier(range(2).all(func(i: int) -> bool: return murs[i]._est_tombee(MurCassable.DEHORS * cotes[i])), "et l'autre bout, que rien ne tient plus, tombe aussi")
	for mur: Node3D in murs:
		mur.reparer()
	await _images(3)


# Le pan d'un autre château : une courtine plus haute, élargie au pied, colorée par point,
# et sa tour à part.
func _tester_un_pan_en_morceaux() -> void:
	print("-- Un pan en deux modèles, plus épais au pied --")
	var pan := StaticBody3D.new()
	pan.name = "PanDuNord"
	pan.set_meta("profil_m", PackedVector2Array([Vector2(0, 1.3), Vector2(1.5, 0.95), Vector2(6.2, 0.95)]))
	pan.set_meta("image_m", 3.0)
	var forme := CollisionShape3D.new()
	forme.name = "Collision"
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(20, 6.2, 1.9)
	forme.position.y = 3.1
	pan.add_child(forme)
	var courtine := _bloc_colore(Vector3(20, 6.2, 2.6), Color.RED)
	var tour := _bloc_colore(Vector3(4.3, 11.0, 4.3), Color.BLUE)
	pan.add_child(courtine)
	pan.add_child(tour)
	current_scene.add_child(pan)
	pan.global_position = Vector3(131, 80, 20)  # en l'air : rien d'autre n'y arrête un tir
	var entiers := [courtine.mesh, tour.mesh]
	_mur = MurCassable.rendre_cassable(pan, Catalogue.reglages_murs())
	_mur.encaisser(2, _pres(COTE, 2, 1), Vector3.FORWARD)
	await _images(3)
	var fissures: PackedVector3Array = _mur.get_node("Fissures").mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_verifier(Array(fissures).all(func(p: Vector3) -> bool: return absf(p.z) > 0.96 and absf(p.z) < 1.33),
		"les fissures suivent la face du mur, jusqu'au pied")
	_mur.encaisser(1, _pres(COTE, 2, 1), Vector3.FORWARD)
	await _images(3)
	_verifier(_mur.est_perce() and _libre(COTE, 1.0) and not _libre(-COTE, 1.0) and not _plein(COTE, 1.0) and _plein(-COTE, 1.0),
		"percé d'un côté, entier de l'autre")
	_verifier(tour.mesh == entiers[1] and courtine.mesh != entiers[0], "la tour garde son maillage, la courtine est taillée")
	var tranche: MeshInstance3D = _mur.get_node("Tranche")
	var points: PackedVector3Array = tranche.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var au_pied := Array(points).filter(func(p: Vector3) -> bool: return p.y < 0.1).map(func(p: Vector3) -> float: return absf(p.z))
	var en_haut := Array(points).filter(func(p: Vector3) -> bool: return p.y > 1.6).map(func(p: Vector3) -> float: return absf(p.z))
	_verifier(au_pied.min() > 1.25 and en_haut.max() < 0.951,
		"la cassure est large au pied (%.2f m), étroite en haut (%.2f m)" % [au_pied.max(), en_haut.max()])
	var couleurs: PackedColorArray = courtine.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	# Godot range une couleur de point sur 256 niveaux : à un près, c'est la même.
	var ecart := Array(couleurs).reduce(func(pire: float, c: Color) -> float:
		return maxf(pire, maxf(1.0 - c.r, maxf(c.g, c.b))), 0.0) as float
	_verifier(not couleurs.is_empty() and ecart < 1.5 / 255.0, "taillée, elle garde ses couleurs (écart : %.1f niveau sur 256)" % (ecart * 255.0))
	var pierre: BaseMaterial3D = tranche.material_override
	_verifier(pierre.albedo_color.r > 0.9 and maxf(pierre.albedo_color.g, pierre.albedo_color.b) < 0.05,
		"la cassure a la teinte du mur, qui est dans ses couleurs par point : %s" % pierre.albedo_color)
	_verifier(not pierre.vertex_color_use_as_albedo and pierre.uv1_triplanar and is_equal_approx(pierre.uv1_scale.x, 1.0 / 3.0),
		"la cassure a l'image du mur, à la même taille")
	_mur.reparer()
	await _images(3)
	_verifier(courtine.mesh == entiers[0] and not _libre(COTE, 1.0), "réparé : le même qu'avant")
	# Une porte de côté, quand le modèle a déjà son arche.
	_mur.ouvrir_une_arche(-COTE, Vector2(2.4, 3.4), true)
	await _images(3)
	_verifier(courtine.mesh == entiers[0] and _libre(-COTE, 1.0) and not _libre(-COTE, 3.8) and not _libre(-COTE - 1.4, 1.0),
		"arche déjà faite : seules les collisions s'ouvrent")
	_verifier(not _mur.encaisser(99, _pres(-COTE, 1, 1), Vector3.FORWARD) and _mur.encaisser(99, _pres(COTE, 1, 1), Vector3.FORWARD),
		"et seule l'autre moitié se casse")


func _bloc_colore(taille: Vector3, couleur: Color) -> MeshInstance3D:
	var modele := BoxMesh.new()
	modele.size = taille
	var tableaux := modele.surface_get_arrays(0)
	var couleurs := PackedColorArray()
	couleurs.resize((tableaux[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	couleurs.fill(couleur)
	tableaux[Mesh.ARRAY_COLOR] = couleurs
	var maillage := ArrayMesh.new()
	maillage.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var matiere := StandardMaterial3D.new()
	matiere.vertex_color_use_as_albedo = true
	maillage.surface_set_material(0, matiere)
	var vue := MeshInstance3D.new()
	vue.mesh = maillage
	vue.position.y = taille.y / 2.0
	return vue
