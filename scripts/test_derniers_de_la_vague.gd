extends "res://scripts/test_horloge_du_monde.gd"
## =============================================================================
## test_derniers_de_la_vague.gd — Les trois derniers d'une vague se trouvent toujours
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_derniers_de_la_vague.gd
## À la quête 10, un géant arrêté derrière la tour de guet retenait la vague. Trois ennemis ou moins
## depuis trente secondes : une flèche chacun au bord de l'écran, et un point sur la minimap, même
## loin. Quatre : rien. Le géant, là où il s'était arrêté, s'atteint et se bat. La carte de jeu et
## Jeanzantest ne changent pas. Fabriqué : les ennemis sont posés par la fonction des vagues, sans
## bouger, et tués par la leur. Code 1 si échec.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const COUR := Vector3(81.0, 0.3, 2.0)
const DERRIERE_LA_TOUR := Vector3(68.0, 0.05, 6.9)
const ICI_LE_PILOTE := Vector3(64.0, 0.3, 16.0)
const FAITES := 17


func _lancer() -> void:
	DirAccess.remove_absolute(CHEMIN)
	_dragons_a_leur_heure = false
	await _ailleurs()
	await _rouvrir()
	_placer(COUR)
	_vagues.lancer(1)
	await _jusqu_au(func() -> bool: return _vagues.numero > 0 and _vagues._suite_dans <= 0.0 and _vagues._a_creer.is_empty(), 30.0)
	_vagues.retenir_fin(&"essai")
	_tuer_tout()
	for i in 4:
		_poser("squelette_guerrier", Vector3(95.0 + i * 2.0, 0.1, 4.0))
	await _attendre_s(40.0)
	_verifier(_vagues.restants() == 4 and _reperes().is_empty(), "quatre ennemis, 40 s : aucune flèche (%d)" % _reperes().size())
	_tuer(_vagues.ennemis_vivants()[0])
	await _attendre_s(20.0)
	_verifier(_reperes().is_empty(), "trois depuis 20 s : pas encore")
	await _attendre_s(12.0)
	_verifier(_reperes().size() == 3, "trois depuis 32 s : trois flèches (%d)" % _reperes().size())
	_verifier(_sur_la_minimap() == 3, "et trois points sur la minimap (%d)" % _sur_la_minimap())
	_tuer(_vagues.ennemis_vivants()[0])
	_tuer(_vagues.ennemis_vivants()[0])
	await _attendre_s(1.0)
	_verifier(_reperes().size() == 1 and _sur_la_minimap() == 1, "un seul : une flèche, un point")
	_placer(Vector3(-40.0, 1.0, 20.0))
	await _attendre_s(1.0)
	_verifier(_reperes().size() == 1 and _sur_la_minimap() == 1, "le héros à 130 m : toujours une flèche et un point")
	_tuer_tout()
	await _attendre_s(1.0)
	_verifier(_reperes().is_empty(), "plus personne : plus rien")
	await _le_geant()
	_verifier(_nb >= FAITES - 1, "tout a été vérifié : %d sur %d" % [_nb + 1, FAITES])
	print("\n%s" % ("TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	DirAccess.remove_absolute(CHEMIN)
	quit(1 if _echecs > 0 else 0)


# Ni la carte de jeu ni Jeanzantest : les siennes, ou rien.
func _ailleurs() -> void:
	for cas: Array in [["jeu", 0], ["jeanzantest", 1]]:
		Catalogue.choisir_reglages(Cartes.CARTES[cas[0]]["reglages"])
		root.get_node("Sauvegarde").actif = false
		await _aller(Cartes.CARTES[cas[0]]["scene"])
		await _pas(20)
		var vagues := current_scene.get_node_or_null("Vagues")
		var fleches := vagues.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("FlechesDesDerniers")) if vagues != null else []
		_verifier(fleches.size() == cas[1] and (vagues == null or vagues.get("_fleches") == null), "carte « %s » : comme avant (%d)" % [cas[0], fleches.size()])
	root.get_node("Sauvegarde").actif = true


# Posé où il s'était arrêté, le héros où était le pilote, de l'autre côté de la tour.
func _le_geant() -> void:
	print("\n-- Le géant derrière la tour de guet --")
	_placer(ICI_LE_PILOTE)
	await _attendre_s(1.0)
	var geant := _poser("infernal", DERRIERE_LA_TOUR, false)
	if geant.has_method("sortir"):
		await _attendre_s(4.0)
	var depart := geant.global_position
	for i in 4:
		await _attendre_s(10.0)
		print("   %d s : en %s, état %s, %.1f m du héros" % [(i + 1) * 10, geant.global_position.snappedf(0.1), geant.etat, geant.global_position.distance_to(_corps.global_position)])
	print("   il a bougé de %.1f m" % geant.global_position.distance_to(depart))
	_verifier(geant.est_vivant() and _reperes().size() == 1, "il reste seul : sa flèche est là")
	var navigation := Navigation.pour(current_scene)
	await _jusqu_au(func() -> bool: return navigation.est_prete(), 60.0)
	var ou := geant.global_position
	geant.process_mode = Node.PROCESS_MODE_DISABLED
	var espace: PhysicsDirectSpaceState3D = _corps.get_world_3d().direct_space_state
	var bons := 0
	var contact := 0
	for i in 24:
		for loin: float in [3.5, 8.0, 14.0]:
			var point: Vector3 = navigation.point_praticable(ou + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0) * loin)
			if absf(point.distance_to(ou) - loin) > 1.5 or not navigation.mene_a(COUR, point):
				continue
			var vue := PhysicsRayQueryParameters3D.create(point + Vector3.UP, ou + Vector3.UP, 1, [_corps.get_rid(), geant.get_rid()])
			if espace.intersect_ray(vue).is_empty():
				bons += 1
				contact += int(loin < 4.0)
	_verifier(contact >= 3, "on l'atteint à pied depuis la cour, au contact (%d places)" % contact)
	_verifier(bons >= 10, "et on le voit de loin (%d places en tout)" % bons)
	geant.process_mode = Node.PROCESS_MODE_INHERIT
	_verifier(str(geant.pourquoi_intouchable()) == "" if geant.has_method("pourquoi_intouchable") else true, "rien ne le protège")
	var vie: int = geant.personnage.obtenir_pv()
	geant.subir_degats(500)
	_verifier(geant.personnage.obtenir_pv() < vie, "un coup lui prend de la vie (%d puis %d)" % [vie, geant.personnage.obtenir_pv()])
	_vagues.liberer_fin(&"essai")
	_tuer(geant)
	_verifier(await _jusqu_au(func() -> bool: return _vagues.restants() == 0, 5.0), "abattu, plus rien ne retient la vague")
	_vagues.arreter()


# --- Outils ---------------------------------------------------------------------

func _pas(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre_s(s: float) -> void:
	await _secondes(s)


func _jusqu_au(quand: Callable, max_s: float) -> bool:
	for i in ceili(max_s * 4.0):
		if quand.call():
			return true
		await _secondes(0.25)
	return quand.call()


func _poser(id: String, ou: Vector3, arrete := true) -> Node3D:
	var ennemi: Node3D = _vagues._placer(id, ou, false)
	if arrete:
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	return ennemi


func _tuer(ennemi: Node3D) -> void:
	ennemi.process_mode = Node.PROCESS_MODE_INHERIT
	ennemi.subir_degats(100000000)


func _tuer_tout() -> void:
	for ennemi: Node3D in _vagues.ennemis_vivants():
		_tuer(ennemi)


func _reperes() -> Array:
	var fleches: Variant = _vagues.get("_fleches")
	return fleches.reperes() if fleches != null and fleches.visible else []


func _sur_la_minimap() -> int:
	var places: Array = _vagues.ennemis_vivants()
	for vue: Node in root.find_children("*", "Control", true, false):
		if vue.has_method("reperes") and vue.has_method("direction_joueur") and not vue.get("montrer_postes"):
			var zone: Rect2 = vue._zone_visible()
			var bord: Rect2 = zone.grow(-vue.RAYON_ICONE * zone.size.x / maxf(vue.size.x, 1.0))
			var vus: Array = vue.reperes().filter(func(r: Dictionary) -> bool: return r["genre"] == "ennemi")
			return places.filter(func(e: Node3D) -> bool:
				var ou := Vector2(e.global_position.x, e.global_position.z)
				return vus.any(func(r: Dictionary) -> bool: return r["monde"].distance_to(ou.clamp(bord.position, bord.end)) < 1.0)).size()
	return -1
