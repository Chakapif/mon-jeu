extends SceneTree
## =============================================================================
## test_jonction.gd — De la carte d'essai aux terres du Nord, à pied, aller et retour
## =============================================================================
##   godot --headless --path . -s res://scripts/test_jonction.gd
## Dans la vraie carte d'essai, muraille debout : la frontière est fermée sauf à la porte, le héros
## la passe en marchant, le Nord arrive avant lui, ses ennemis ont leurs chemins, une partie
## enregistrée là-bas y reprend. Le pays seul : test_pays_voisin.gd.

const Cartes := preload("res://scripts/cartes.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")

var _echecs := 0
var _heros: CharacterBody3D
var _pays: Node3D


func _initialize() -> void:
	create_timer(580.0).timeout.connect(quit.bind(1))
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	for systeme in ["vagues", "gobelin_voleur", "terminal"]:
		Catalogue.forcer_systeme(systeme, false)
	Catalogue.forcer_systeme("pays_du_nord", true)
	await _ouvrir("essai")
	_pays = get_first_node_in_group("pays_voisins")
	_verifier(_pays != null and current_scene.has_node("Essais/Muraille"), "la carte d'essai a son pays voisin, et sa muraille")
	if _pays == null:
		quit(1)
		return
	var porte := Vector3(_pays.reglages["porte"][0], 0.0, _pays.reglages["porte"][1])

	_poser(porte + Vector3(0, 0, 60))
	await _attendre(func() -> bool: return _pays.etat == _pays.Etat.LA, 3000)
	_verifier(_pays.etat == _pays.Etat.LA, "à l'approche, le Nord se pose (plus long morceau : %.1f ms)" % _pays._pire_ms)
	await _images(5)
	_controler_la_frontiere(porte)

	await _controler_la_porte(porte)
	await _marcher(porte + Vector3(0, 0, 8), 0.0, porte.z - 25.0, true)
	_verifier(_heros.global_position.z < porte.z - 20.0, "le héros passe la porte à pied (z %.0f)" % _heros.global_position.z)
	_verifier(_heros.global_position.y > -2.0, "et marche sur du solide (y %.1f)" % _heros.global_position.y)
	_controler_les_chemins()
	await _marcher(porte + Vector3(0, 0, -10), 180.0, porte.z + 6.0, false)
	_verifier(_heros.global_position.z > porte.z + 4.0, "il revient à pied (z %.0f)" % _heros.global_position.z)

	# Une partie enregistrée là-bas : le pays doit être là avant le héros.
	var la_bas := porte + Vector3(5, 0, -260)
	current_scene.free()
	await _images(3)
	await _ouvrir("essai")
	_pays = get_first_node_in_group("pays_voisins")
	var sauvegarde: Node = root.get_node("Sauvegarde")
	call_group("pays_voisins", "etre_pret", la_bas)
	await _images(2)
	la_bas.y = _sol(la_bas) + 0.1
	_verifier(_pays.etat == _pays.Etat.LA and sauvegarde.position_valide(_heros, la_bas), "une partie enregistrée au Nord peut y reprendre (%s)" % la_bas)

	for carte: String in ["jeu", "jeanzantest"]:
		current_scene.free()
		await _images(3)
		Catalogue.choisir_reglages(Cartes.CARTES[carte]["reglages"])
		await _ouvrir(carte)
		_verifier(get_nodes_in_group("pays_voisins").is_empty(), "%s : pas de pays voisin, même forcé" % carte)
	print("RÉSULTAT : %s" % ("SUCCÈS" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


func _ouvrir(carte: String) -> void:
	var chemin: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	root.get_node("Sauvegarde").actif = false
	_heros = current_scene.get_node("Player")
	_heros.get_node("StatsVitales").invincible = true
	await _images(10)


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _attendre(fini: Callable, images: int) -> void:
	for i in images:
		if fini.call():
			return
		await process_frame


func _sol(ici: Vector3) -> float:
	var requete := PhysicsRayQueryParameters3D.create(Vector3(ici.x, 90, ici.z), Vector3(ici.x, -20, ici.z), 1, [_heros.get_rid()])
	return root.get_world_3d().direct_space_state.intersect_ray(requete).get("position", Vector3.DOWN * 50.0).y


func _poser(ici: Vector3) -> void:
	_heros.velocity = Vector3.ZERO
	_heros.global_position = Vector3(ici.x, maxf(_sol(ici), 0.0) + 0.3, ici.z)  # une butte de la campagne peut être là
	_heros.reset_physics_interpolation()


func _marcher(de: Vector3, cap_deg: float, jusque_z: float, vers_le_nord: bool) -> void:
	_poser(de)
	_heros.get_node("CameraPivot").rotation.y = deg_to_rad(cap_deg)
	_heros.cap = deg_to_rad(cap_deg + 180.0)
	await _images(5)
	Input.action_press("avancer")
	for i in 420:
		await physics_frame
		if (_heros.global_position.z < jusque_z) == vers_le_nord:
			break
	Input.action_release("avancer")
	await _images(5)


# D'un bord à l'autre du mur nord, à toutes les hauteurs où l'on plane.
func _controler_la_frontiere(porte: Vector3) -> void:
	var espace := root.get_world_3d().direct_space_state
	var ouverts := []
	for x in range(-195, 196, 3):
		for y in [2.0, 6.0, 12.0, 20.0, 35.0, 60.0]:
			if absf(x - porte.x) < 5.0 and y < 14.0:
				continue
			var de := Vector3(x, y, porte.z + 8.0)
			if espace.intersect_ray(PhysicsRayQueryParameters3D.create(de, de + Vector3.FORWARD * 40.0, 1, [_heros.get_rid()])).is_empty():
				ouverts.append(Vector2(x, y))
	_verifier(ouverts.is_empty(), "la frontière est fermée hors de la porte%s" % ("" if ouverts.is_empty() else " — sauf en " + str(ouverts.slice(0, 8))))


# Fermée tant que le héros est loin, ouverte avant qu'il arrive en courant (42 m à 10 m/s).
func _controler_la_porte(ici: Vector3) -> void:
	var porte: Node3D = get_first_node_in_group("portes_de_guerre")
	_verifier(porte != null and not porte.ouverte, "la porte de guerre est fermée, le héros est à 60 m")
	if porte == null:
		return
	_poser(ici + Vector3(0, 0, 42))
	await _images(int(4.2 * Engine.physics_ticks_per_second))  # le temps de courir jusqu'à elle
	_verifier(porte.ouverte and not porte.en_mouvement(), "le Nord est là, le héros approche : elle est grande ouverte avant lui")


func _controler_les_chemins() -> void:
	var navigation: Node = Navigation.pour(_heros)
	var de: Vector3 = _pays.position + Vector3(-243, 4.0, 398)
	var vers: Vector3 = _pays.position + Vector3(-206, 8.0, 318)
	var route: PackedVector3Array = navigation.chemin(de, vers)
	_verifier(route.size() > 2 and route[-1].distance_to(vers) < 6.0, "les ennemis du Nord ont leurs chemins (%d points)" % route.size())
