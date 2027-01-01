extends SceneTree
## =============================================================================
## test_marche_foule.gd — La foule marche vers la porte du château (Jeanzantest)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_marche_foule.gd
## Le héros est posé loin, sauf quand il doit attirer quelqu'un. Sans la herse : elle arrête
## la foule trente secondes à la porte, et test_herse.gd mesure cela. Ici, c'est la marche.

const Cartes := preload("res://scripts/cartes.gd")
const Assaut := preload("res://scripts/assaut.gd")
const LOIN := Vector3(0.0, 1.0, 200.0)

var _echecs := 0
var _joueur: Node
var _corps: CharacterBody3D
var _vagues: Node
var _increvable := true


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _secondes(s: float) -> void:
	for i in ceili(s * 60.0):
		if _increvable:  # les squelettes de la carte viennent aussi le voir
			_joueur.personnage.definir_pv(_joueur.personnage.obtenir_pv_max())
		await physics_frame


func _poser(ou: Vector3) -> void:
	_corps.global_position = ou
	_corps.velocity = Vector3.ZERO
	_corps.reset_physics_interpolation()


func _lancer() -> void:
	_joueur = root.get_node("Joueur")
	Catalogue.choisir_reglages(Cartes.CARTES["jeanzantest"]["reglages"])  # avant : ouvrir la carte rallumerait la herse
	Catalogue.forcer_systeme("herse", false)
	change_scene_to_file(Cartes.CARTES["jeanzantest"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.has_node("Vagues"):
			break
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	_corps = current_scene.get_node("Player")
	_vagues = current_scene.get_node("Vagues")
	for i in 1200:
		await physics_frame
		if _vagues._navigation.est_prete():
			break
		OS.delay_msec(10)  # calculée en tâche de fond, en temps réel
	_poser(LOIN)
	_verifier(not _vagues.has_node("Herse"), "la porte n'a pas sa herse")
	await _secondes(1.0)
	_les_routes()
	await _trois_chemins()
	for route in ["ouest", "nord", "sud"]:
		await _une_route(route)
	await _la_brute()
	await _ils_voient_le_heros()
	await _le_mur()
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _les_routes() -> void:
	print("\n-- Les trois routes --")
	for route in ["ouest", "nord", "sud"]:
		var points: PackedVector3Array = _vagues._points_de(route)
		var mene := true
		for i in range(1, points.size()):
			mene = mene and _vagues._navigation.mene_a(points[i - 1], points[i])
		_verifier(mene, "%s : chaque point mène au suivant, jusqu'à Luthien" % route)


func _voisins_les_plus_proches() -> float:
	var foule: Array = _vagues.ennemis_vivants()
	var plus_pres := INF
	for i in foule.size():
		for k in i:
			plus_pres = minf(plus_pres, foule[i].global_position.distance_to(foule[k].global_position))
	return plus_pres


# La vraie vague 3, et un héros qui attend devant la porte sans frapper.
func _trois_chemins() -> void:
	print("\n-- Le héros attend devant la porte, vague 3 --")
	var poste := Vector3(46.0, 0.6, -10.0)
	_vagues.lancer(3)
	await _secondes(4.0)
	var depart: Array = _vagues.ennemis_vivants().map(func(e: Node3D) -> Vector3: return e.global_position)
	_verifier(depart.size() == 17 and depart.any(func(p: Vector3) -> bool: return p.x < -10.0)
		and depart.any(func(p: Vector3) -> bool: return p.z < -60.0) and depart.any(func(p: Vector3) -> bool: return p.z > 50.0),
		"trois petits groupes partent ensemble : ouest, nord et sud (%d partis)" % depart.size())
	var ecart_min := INF
	for i in 5:
		ecart_min = minf(ecart_min, _voisins_les_plus_proches())
		await _secondes(2.0)
	_verifier(ecart_min >= 1.5, "en route, jamais à moins de %.1f m l'un de l'autre" % ecart_min)
	var arrives := {}
	var heures := []
	var cotes := {}
	var foule_max := 0
	var secondes := 0.0
	while secondes < 75.0 and arrives.size() < 45:
		_joueur.assaut.vie = 1.0
		_poser(poste)
		await _secondes(0.1)
		secondes += 0.1
		foule_max = maxi(foule_max, _vagues.ennemis_vivants().filter(func(e: Node3D) -> bool: return e.global_position.distance_to(poste) < 8.0).size())
		for ennemi: Node3D in _vagues.ennemis_vivants():
			var de := ennemi.global_position - poste
			if Vector2(de.x, de.z).length() < 14.0 and not arrives.has(ennemi):
				arrives[ennemi] = true
				heures.append(secondes)
				cotes["nord" if de.z < -absf(de.x) else "sud" if de.z > absf(de.x) else "ouest" if de.x < 0.0 else "est"] = true
	var trou := 0.0
	for i in range(1, heures.size()):
		trou = maxf(trou, heures[i] - heures[i - 1])
	_verifier(cotes.has("nord") and cotes.has("sud") and cotes.has("ouest"), "ils lui arrivent dessus de trois côtés %s" % [cotes.keys()])
	_verifier(foule_max >= 15, "%d à moins de 8 m de lui au plus fort" % foule_max)
	_verifier(trou < 6.0, "jamais plus de %.1f s sans nouvel arrivant" % trou)
	await _arreter()


# [param ennemis] marchent par cette route, sans passer par une vraie vague.
func _envoyer(route: String, ennemis: Dictionary) -> Array:
	_vagues._retirer_les_ennemis()
	_joueur.assaut.nouvelle_partie()
	Assaut.reglages()["vagues"]["9"] = [{"route": route, "apres_s": 0, "ennemis": ennemis}]
	_vagues.lancer(9)
	for i in 400:
		await physics_frame
		if _vagues.numero == 9 and _vagues._total > 0 and _vagues._vivants.size() == _vagues._total:
			break
	return _vagues.ennemis_vivants()


func _arreter() -> void:
	_vagues._retirer_les_ennemis()
	_vagues.numero = 0
	_vagues._au_calme()
	await _secondes(0.2)


func _une_route(route: String) -> void:
	print("\n-- 24 par la route : %s --" % route)
	_poser(LOIN)
	var foule := await _envoyer(route, {"squelette_guerrier": 18, "squelette_hache_bouclier": 6})
	_verifier(foule.size() == 24, "24 partis ensemble")
	var debut := foule.map(func(e: Node3D) -> Vector3: return e.global_position)
	var etendue := 0.0
	for a: Vector3 in debut:
		for b: Vector3 in debut:
			etendue = maxf(etendue, a.distance_to(b))
	_verifier(etendue < 18.0, "serrés au départ (%.0f m de bout en bout)" % etendue)
	var secondes := 0.0
	var premier := 0.0
	var immobile := 0.0
	var a_la_porte := 0.0
	while secondes < 90.0 and _vagues.dedans() < 24:
		await _secondes(0.25)
		secondes += 0.25
		_joueur.assaut.vie = 1.0  # il tomberait avant que les derniers entrent
		if not foule.all(is_instance_valid):
			_verifier(false, "la vague s'est arrêtée à %.0f s : héros à %d PV, château %.2f, %s" % [secondes,
				_joueur.personnage.obtenir_pv(), _joueur.assaut.vie, _corps.get_node("CombatJoueur").derniere_attaque])
			break
		for ennemi in foule:
			immobile = maxf(immobile, ennemi.marche.coince)
		if premier == 0.0 and _vagues.dedans() > 0:
			premier = secondes
			var autour := foule.map(func(e: Node3D) -> float: return Vector2(e.global_position.x - 54.0, e.global_position.z + 10.0).length())
			a_la_porte = autour.max()
	_verifier(_vagues.dedans() == 24 and secondes < 60.0, "les 24 dans la cour en %.0f s (%d dedans)" % [secondes, _vagues.dedans()])
	_verifier(premier > 20.0 and premier < 36.0, "le premier passe la porte au bout de %.0f s" % premier)
	_verifier(a_la_porte < 25.0, "à ce moment-là, tous à moins de %.0f m de la porte" % a_la_porte)
	_verifier(immobile < 8.0, "jamais immobile plus de %.1f s" % immobile)
	await _arreter()


func _la_brute() -> void:
	print("\n-- La Brute --")
	for route in ["ouest", "nord", "sud"]:
		_poser(LOIN)
		var foule := await _envoyer(route, {"brute": 1, "squelette_guerrier": 5})
		var brute: Node = foule.filter(func(e: Node) -> bool: return e.inebranlable)[0]
		var voisin: Node = foule.filter(func(e: Node) -> bool: return not e.inebranlable)[0]
		_verifier(brute.personnage.obtenir_nom() == "Brute" and brute.collision.shape.height > 3.0 and voisin.collision.shape.height < 2.0,
			"%s : énorme, et ses voisins gardent leur taille" % route)
		var secondes := 0.0
		while secondes < 80.0 and not brute.marche.dedans():
			_joueur.assaut.vie = 1.0
			await _secondes(0.25)
			secondes += 0.25
		await _secondes(3.0)
		_verifier(brute.marche.dedans() and brute.global_position.x > 62.0, "elle passe la porte au bout de %.0f s %s" % [secondes, brute.global_position.round()])
		await _arreter()


func _ils_voient_le_heros() -> void:
	print("\n-- Le héros sur la route --")
	var foule := await _envoyer("ouest", {"squelette_guerrier": 1, "squelette_hache_bouclier": 1})
	var guerrier: Node = foule.filter(func(e: Node) -> bool: return e.id_pnj == "squelette_guerrier")[0]
	var briseur: Node = foule.filter(func(e: Node) -> bool: return e.id_pnj != "squelette_guerrier")[0]
	await _secondes(2.0)
	_joueur.personnage.definir_pv_max(100000)
	_joueur.personnage.definir_pv(100000)
	_poser(guerrier.global_position + Vector3(0.0, 1.0, 10.0))
	await _secondes(0.5)
	_verifier(guerrier.marche.en_poursuite() and not briseur.marche.en_poursuite(), "à 10 m : le guerrier le poursuit, le briseur continue")
	briseur.subir_degats(1)
	await _secondes(1.0)
	_verifier(briseur.marche.en_poursuite(), "frappé, le briseur se retourne")
	_poser(LOIN)
	await _secondes(1.0)
	_verifier(briseur.marche.en_poursuite(), "il n'oublie pas tout de suite")
	await _secondes(6.0)
	_verifier(not briseur.marche.en_poursuite() and briseur.etat == briseur.Etat.MARCHE, "puis il repart vers la porte")
	_verifier(guerrier.etat == guerrier.Etat.MARCHE, "le guerrier, semé, aussi")
	# Attiré en arrière puis perdu : il ne reprend pas tout depuis le début.
	var avant: float = guerrier.marche.restant()
	_poser(guerrier.global_position + Vector3(-8.0, 1.0, 0.0))
	await _secondes(1.0)
	_poser(LOIN)
	await _secondes(2.0)
	_verifier(guerrier.marche.restant() <= avant + 25.0, "il reprend sa route au plus près (%.0f m, %.0f avant)" % [guerrier.marche.restant(), avant])
	_poser(guerrier.global_position + Vector3(6.0, 1.0, 0.0))
	await _secondes(1.0)
	_increvable = false
	_joueur.personnage.definir_pv(0)
	await _secondes(0.5)
	_increvable = true
	_verifier(guerrier.danse(), "héros mort à 6 m : le guerrier danse")
	var au_loin: bool = briseur.global_position.distance_to(_corps.global_position) > 15.0
	_verifier(briseur.danse() if not au_loin else briseur.etat == briseur.Etat.MARCHE, "le briseur, %s" % ("trop loin, continue sa route" if au_loin else "tout près, aussi"))
	for i in 900:
		await physics_frame
		if _vagues._ecran != null and _vagues._ecran.est_ouvert():
			_vagues._ecran._fermer()
		if _joueur.personnage.est_vivant():
			break
	await _arreter()


func _le_mur() -> void:
	print("\n-- Le héros derrière le mur --")
	_joueur.personnage.definir_pv_max(100000)
	_joueur.personnage.definir_pv(100000)
	var foule := await _envoyer("ouest", {"squelette_guerrier": 8})
	_poser(Vector3(66.0, 1.0, 14.0))
	for i in foule.size():
		foule[i].global_position = Vector3(56.0 - i % 3, 0.5, 11.0 + i)
		foule[i].marche.frappe()
	await _secondes(14.0)
	_verifier(_vagues.dedans() == 8, "les 8 font le tour par la porte (%d entrés)" % _vagues.dedans())
	await _arreter()
