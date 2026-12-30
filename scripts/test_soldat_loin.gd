extends SceneTree
## =============================================================================
## test_soldat_loin.gd — Le Soldat du futur voit loin, et tirer de loin se paye
## =============================================================================
## Fusil en main : les ennemis existent et s'éveillent jusqu'à 130 m (aucun n'apparaît à moins
## de 100 m), un ennemi touché le poursuit jusqu'à 150 m de son poste. Le héros normal garde
## ses 80 m, ses 50 m d'éveil et ses 50 m de poursuite.
##   godot --headless --path . -s res://scripts/test_soldat_loin.gd

const Bulle := preload("res://scripts/bulle_monde.gd")
const Cartes := preload("res://scripts/cartes.gd")
const CARNET := "user://test_soldat_loin.cfg"

var _echecs := 0
var _nb := 0
var _carte: Node
var _joueur: CharacterBody3D
var _facons: Node
var _soldat: Node
var _bulle: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	_echecs += int(not condition)
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _physique(n: int) -> void:
	for i in n:
		await physics_frame


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Sauvegarde").chemin_carnet = CARNET
	var avant := current_scene
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene != avant and current_scene.is_node_ready():
			break
	_carte = current_scene
	_joueur = _carte.get_node("Player")
	_facons = _carte.get_node("FaconsDeJouer")
	_soldat = _facons.get_node("SoldatDuFutur")
	_bulle = _carte.get_node("BulleEnnemis")
	await _physique(10)
	await _tester_la_bulle()
	await _tester_la_poursuite()
	print("=== %d / %d ===" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _eveilles() -> int:
	return _soldat.ennemis_eveilles()


# Un poste vivant, loin des autres : la bulle se juge sur lui.
func _un_poste_isole() -> Dictionary:
	var postes: Array = _bulle.obtenir_postes().filter(func(p: Dictionary) -> bool: return p["vivant"])
	var mieux := {}
	var plus_seul := 0.0
	for p: Dictionary in postes:
		var voisin := INF
		for q: Dictionary in postes:
			if q != p:
				voisin = minf(voisin, Bulle.distance_a_plat(p["position"], q["position"]))
		if voisin > plus_seul:
			plus_seul = voisin
			mieux = p
	return mieux


func _charge(position: Vector3) -> bool:
	return _bulle.obtenir_postes().any(func(p: Dictionary) -> bool:
		return p["charge"] and Bulle.distance_a_plat(p["position"], position) < 1.0)


# Le sol sous [param lieu] : un corps posé dans la colline en serait chassé.
func _sol(lieu: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(lieu + Vector3.UP * 60.0, lieu + Vector3.DOWN * 60.0, 1, [_joueur.get_rid()])
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	return lieu if touche.is_empty() else touche["position"] + Vector3.UP * 0.1


func _aller_a(ici: Vector3) -> void:
	_joueur.global_position = ici + Vector3.UP * 3.0
	_joueur.velocity = Vector3.ZERO
	_joueur.reset_physics_interpolation()


func _tester_la_bulle() -> void:
	print("-- La bulle des ennemis --")
	_verifier(is_equal_approx(Bulle.entree_ennemis(), 80.0) and is_equal_approx(Bulle.rayon_actif(), 50.0), "le héros normal : chargés à 80 m, éveillés à 50 m")
	var poste := _un_poste_isole()
	_verifier(not poste.is_empty(), "un poste d'ennemi sur la carte d'essai")
	if poste.is_empty():
		return
	var lieu: Vector3 = poste["position"] + Vector3(90.0, 0.0, 0.0)
	_aller_a(lieu)
	await _physique(240)
	var avant := _eveilles()
	_verifier(not _charge(poste["position"]), "le héros normal à 90 m : pas encore là")
	_facons.prendre("soldat")
	await _physique(5)
	_verifier(_soldat.en_main and Bulle.entree_ennemis() >= 120.0 and Bulle.rayon_actif() >= 110.0,
		"fusil en main : chargés à %.0f m, éveillés à %.0f m" % [Bulle.entree_ennemis(), Bulle.rayon_actif()])
	_aller_a(lieu)
	await _physique(240)
	_verifier(_charge(poste["position"]), "le soldat à 90 m : il est là")
	var manquants: Array = _bulle.obtenir_postes().filter(func(p: Dictionary) -> bool:
		return p["vivant"] and not p["charge"] and Bulle.distance_a_plat(p["position"], _joueur.global_position) < 100.0)
	_verifier(manquants.is_empty(), "aucun ennemi vivant à moins de 100 m n'attend d'apparaître : %s" % [manquants])
	var apres := _eveilles()
	print("        éveillés : %d avec le héros, %d avec le soldat" % [avant, apres])
	_verifier(apres >= avant, "la mesure : %d éveillés avant, %d après" % [avant, apres])
	_facons.rendre()
	await _physique(5)
	_verifier(is_equal_approx(Bulle.entree_ennemis(), 80.0) and is_equal_approx(Bulle.rayon_actif(), 50.0), "rendu : 80 m et 50 m de nouveau")


func _poser(ici: Vector3) -> Node3D:
	var ennemi: Node3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = "squelette_guerrier"
	ennemi.position = ici
	_carte.add_child(ennemi)
	await _physique(3)
	return ennemi


# Touché par le soldat : il poursuit jusqu'à 150 m de son poste, puis lâche. Sans lui, 50 m.
func _tester_la_poursuite() -> void:
	print("-- Poursuite --")
	var ici := _joueur.global_position
	_facons.prendre("soldat")
	await _physique(5)
	var ennemi := await _poser(ici + Vector3(0, 0, 8))
	_verifier(is_equal_approx(ennemi.distance_abandon, 50.0), "un squelette : 50 m d'habitude")
	_soldat._blesser(ennemi, ennemi.global_position + Vector3.UP, false, false)
	_verifier(is_equal_approx(ennemi.abandon_au_moins, 150.0), "touché par le soldat : il poursuit jusqu'à 150 m")
	var poste: Vector3 = ennemi.poste
	for cas: Array in [[140.0, false], [155.0, true]]:
		ennemi._acharne = 0.0
		ennemi.personnage.restaurer_tout()
		ennemi.global_position = _sol(poste + Vector3(float(cas[0]), 0.0, 0.0))
		_joueur.global_position = _sol(ennemi.global_position + Vector3(6.0, 0.0, 0.0))
		await _physique(30)
		var rentre: bool = ennemi.etat == ennemi.Etat.RETOUR
		_verifier(rentre == cas[1], "à %.0f m de son poste : %s" % [cas[0], "il lâche" if rentre else "il poursuit"])
	_verifier(ennemi.abandon_au_moins == 0.0, "rentré, il oublie")
	ennemi.queue_free()
	_facons.rendre()
	await _physique(5)
	_joueur.global_position = ici
	var autre := await _poser(ici + Vector3(0, 0, 8))
	autre.provoquer(0.0)
	autre._changer_etat(autre.Etat.POURSUITE)
	autre._acharne = 0.0
	autre.global_position = _sol(autre.poste + Vector3(55.0, 0.0, 0.0))
	_joueur.global_position = _sol(autre.global_position + Vector3(6.0, 0.0, 0.0))
	await _physique(30)
	_verifier(autre.etat == autre.Etat.RETOUR and autre.abandon_au_moins == 0.0, "le héros normal : à 55 m de son poste, il lâche")
	autre.queue_free()
