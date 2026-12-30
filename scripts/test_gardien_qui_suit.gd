extends SceneTree
## =============================================================================
## test_gardien_qui_suit.gd — Le joueur tombe de l'île, le gardien saute après lui
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_gardien_qui_suit.gd
## Carte d'essai : il se pose au sec près du joueur, s'y bat, ouvre le pont en mourant,
## remonte si le joueur est revenu ou parti trop loin. Sur les autres cartes, il attend.

const Cartes := preload("res://scripts/cartes.gd")
const Realistes := preload("res://scripts/gardiens_realistes.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const ILE := 3
const DANS_LE_LAC := Vector3(114.4, -2.6, -117.0)  # là où le joueur est tombé en jeu
const LOIN := Vector3(0.0, 1.0, 0.0)

var _echecs := 0
var _iles: Node3D
var _gardiens: Node3D
var _joueur: CharacterBody3D
var _perso: Personnage


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	_perso = root.get_node("Joueur").personnage
	print("\n-- Jeanzantest --")
	await _ouvrir("jeanzantest")
	await _installer_les_iles()
	_verifier(Realistes.poursuite().is_empty(), "règle éteinte")
	var bete := await _faire_venir(_gardiens.reglages["monstres"].keys()[0])
	var ici := bete.global_position
	await _tenir(_en_bas(), 5.0)
	_verifier(absf(bete.global_position.y - ici.y) < 0.1, "il attend sur son île")

	print("\n-- Carte d'essai --")
	await _ouvrir("essai")
	await _installer_les_iles()
	var sol := _en_bas()
	_verifier(sol != Vector3.INF, "une place au sec au pied de l'île : %s" % sol)
	for id: String in _gardiens.reglages["monstres"].keys():
		await _il_suit(id, sol)
	await _il_remonte(sol)
	await _dans_le_lac()

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _il_suit(id: String, sol: Vector3) -> void:
	print("\n-- %s --" % id)
	var bete := await _faire_venir(id)
	bete._attente = 99.0
	_verifier(await _tenir(sol, 10.0, func() -> bool: return bete.en_bas()), "il saute après le joueur")
	var y: float = bete._poursuite.sol(bete.global_position)
	_verifier(absf(bete.global_position.y - y) < 0.3 and bete.global_position.distance_to(sol) < 30.0,
		"posé au sol, à %.1f m du joueur" % bete.global_position.distance_to(sol))
	bete._attente = 0.0
	_verifier(await _tenir(sol, 12.0, func() -> bool: return not bete.zones.is_empty()), "il attaque en bas")
	if not bete.zones.is_empty():
		var centre: Vector3 = bete.zones[0]["centre"]
		_verifier(absf(centre.y - bete._poursuite.sol(centre)) < 0.05, "sa zone est au ras du sol")
		_perso.invulnerable = false
		var avant := _perso.obtenir_pv()
		while not bete.zones.is_empty():
			_joueur.global_position = Vector3(centre.x, centre.y + 0.1, centre.z)
			_joueur.velocity = Vector3.ZERO
			_perso.restaurer_tout()
			avant = _perso.obtenir_pv()
			await physics_frame
		_verifier(_perso.obtenir_pv() < avant, "elle touche")
		_perso.invulnerable = true
	bete.subir_degats(bete.pv_max * 2)
	await _images(60)
	_verifier(not _gardiens.barrieres[ILE][0].fermee and _gardiens.gagnees.has(ILE), "mort en bas : le pont s'ouvre")


func _il_remonte(sol: Vector3) -> void:
	print("\n-- Il remonte --")
	var haut: Vector3 = _iles.to_global(_iles.centre(ILE)) + Vector3(0, 0.1, 4.0)
	for cas: Array in [["le joueur est revenu sur l'île", haut], ["le joueur est parti loin", LOIN]]:
		var bete := await _faire_venir(_gardiens.reglages["monstres"].keys()[0])
		bete._attente = 99.0
		await _tenir(sol, 10.0, func() -> bool: return bete.en_bas())
		_verifier(await _tenir(cas[1], 9.0, func() -> bool: return bete._poursuite.etape == 0), cas[0])
		var ecart: Vector3 = bete.global_position - _iles.to_global(_iles.centre(ILE))
		_verifier(absf(ecart.y) < 0.1 and Vector2(ecart.x, ecart.z).length() < _iles.positions[ILE].w
			and bete.rayon_ile == _iles.positions[ILE].w, "il est de nouveau sur son île, et la garde")


func _dans_le_lac() -> void:
	print("\n-- Le joueur tombe dans le lac --")
	var bete := await _faire_venir(_gardiens.reglages["monstres"].keys()[0])
	bete._attente = 99.0
	_verifier(await _tenir(DANS_LE_LAC, 10.0, func() -> bool: return bete.en_bas()), "il saute sur la rive")
	bete._attente = 0.0
	var mouille := 0
	for i in 300:
		_joueur.global_position = DANS_LE_LAC
		_joueur.velocity = Vector3.ZERO
		await physics_frame
		mouille += int(not bete._poursuite.au_sec(bete.global_position))
	_verifier(bete.en_bas() and mouille == 0, "il attend au sec (%d images dans l'eau)" % mouille)


# Une place au sec au pied de l'île, assez loin d'elle pour qu'il puisse s'y poser.
func _en_bas() -> Vector3:
	var centre: Vector3 = _iles.to_global(_iles.centre(ILE))
	for plus: float in [6.0, 9.0, 13.0, 18.0, 24.0]:
		for i in 16:
			var place := centre + Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0) * (float(_iles.positions[ILE].w) + plus)
			place.y = 0.0
			if PlaceDeCombat.libre(_iles, place):
				return Vector3(place.x, PlaceDeCombat.terrain(_iles, place + Vector3.UP * 4.0) + 0.1, place.z)
	return Vector3.INF


# Tient le joueur là, "secondes" au plus. Vrai dès que "fini" l'est.
func _tenir(lieu: Vector3, secondes: float, fini := func() -> bool: return false) -> bool:
	for i in int(secondes * 60.0):
		_joueur.global_position = lieu
		_joueur.velocity = Vector3.ZERO
		await physics_frame
		if fini.call():
			return true
	return false


func _faire_venir(id: String) -> Node3D:
	_perso.invulnerable = true
	_gardiens.reinitialiser()
	await _images(5)
	var garde: Dictionary = _gardiens.reglages["monstres"]
	_gardiens.reglages["monstres"] = {id: garde[id]}
	_gardiens.dernier = ""
	_joueur.global_position = _iles.to_global(_iles.centre(ILE)) + Vector3(0.0, 0.2, float(_iles.positions[ILE].w) * 0.5)
	_joueur.velocity = Vector3.ZERO
	for i in 600:
		await physics_frame
		if _gardiens.gardien != null and _gardiens.gardien.actif:
			break
	_gardiens.reglages["monstres"] = garde
	return _gardiens.gardien


# Des îles à elles, sans le reste des combats.
func _installer_les_iles() -> void:
	for nom in ["EvenementManche", "Essais/EvenementManche", "Essais/IlesVolantes", "Essais/DragonVolant", "Essais/BossDragon", "Ennemis", "BulleEnnemis"]:
		var noeud := current_scene.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	_joueur = current_scene.get_node("Player")
	_iles = load("res://scenes/essais/iles_volantes.tscn").instantiate()
	_iles.au_chargement = true
	current_scene.add_child(_iles)
	while not _iles.presentes:
		await physics_frame
	await _images(10)
	_gardiens = _iles.get_node("Gardiens")


func _ouvrir(carte: String) -> void:
	var avant := current_scene
	Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
	change_scene_to_file(Cartes.CARTES[carte]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant \
				and current_scene.scene_file_path == Cartes.CARTES[carte]["scene"]:
			break
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
