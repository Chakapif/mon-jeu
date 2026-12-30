extends "res://scripts/test_quatre_coups.gd"
## =============================================================================
## test_quatre_coups_chevalier.gd — Coup brutal et Lancer de hache
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_quatre_coups_chevalier.gd
## Ce que ces deux touches font de plus allumées. La règle commune est dans test_quatre_coups.gd.

const QuatreCoups := preload("res://scripts/quatre_coups.gd")
const TOUR := "combat/2H_Melee_Attack_Spin"

var _portes := []  # un coup : [identifiant de l'ennemi, dégâts], dans l'ordre


func _lancer() -> void:
	await _ouvrir()
	await _au_niveau(10)
	_donnees.coup_donne.connect(func(cible: Node3D, _sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
		_portes.append([cible.get_instance_id(), pris]))
	await _tout_autour()
	await _dix_rebonds()
	await _sans_personne_ou_aller()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


# --- Coup brutal ----------------------------------------------------------------------

func _tout_autour() -> void:
	print("\n-- Coup brutal : devant lui, puis tout autour --")
	for cas: Array in [["dague_rouillee", 3.6], ["dague", 3.6], ["epee", 6.0], ["hache", 9.6]]:
		var vus := []
		for allumee in [false, true]:
			await _se_preparer(cas[0])
			for i in 8:  # le premier devant lui, le cinquième dans son dos
				await _poser(Vector3(0.0, 0.0, 5.0).rotated(Vector3.UP, i * TAU / 8.0), 900000)
			await _poser(Vector3(0.0, 0.0, 7.2).rotated(Vector3.UP, TAU / 16.0), 900000)
			if allumee:
				_quatre.allumer()
			_combat.lancer("coup_brutal")
			var geste := String(_joueur.get_node("AnimationPlayer").current_animation)
			var attente := _reste("coup_brutal")
			await _temps(1.2)
			vus.append({"touches": range(9).filter(func(i: int) -> bool: return _perdu(_ennemis[i]) > 0), "perdu": _perdu(_ennemis[0]), "tour": geste == TOUR, "attente": snappedf(attente, 0.1)})
		_verifier(vus[0]["touches"] == [0, 1, 7] and not vus[0]["tour"] and is_equal_approx(vus[0]["attente"], cas[1]), "%s, éteint : ceux de devant, puis %.1f s %s" % [cas[0], cas[1], vus[0]])
		_verifier(vus[1]["touches"] == range(8) and vus[1]["tour"] and absi(vus[1]["perdu"] - 2 * vus[0]["perdu"]) <= 1, "%s, allumé : les huit autour à 5 m, pas celui à 7 m, deux fois plus fort, et il tourne sur lui-même %s" % [cas[0], vus[1]])
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite("coup_brutal"))
	_verifier("tout autour" in bulle and "5,5 m" in bulle, "au survol : « %s »" % bulle)


# --- Lancer de hache ------------------------------------------------------------------

# Des ennemis serrés, toujours aux mêmes places, à [param loin] mètres devant lui.
func _foule(nombre: int, rayon: float, loin: float, pv := 900000) -> void:
	for i in nombre:
		var place := Vector3(0.0, 0.0, rayon * sqrt((i + 0.5) / nombre)).rotated(Vector3.UP, i * 2.4)
		await _poser(place + Vector3(0.0, 0.0, loin), pv)
	await _temps(0.1)


# Lance la hache et la suit jusqu'à son retour. [param en_route] : appelée à chaque image.
func _jeter(allumee: bool, en_route := Callable()) -> Dictionary:
	_portes.clear()
	if allumee:
		_quatre.allumer()
	_combat.lancer("lancer_hache")
	var hache: Node3D = null
	for i in 60:
		hache = get_first_node_in_group("projectiles_joueur")
		if hache != null:
			break
		await physics_frame
	var jet := {"rebonds": 0, "duree": 0.0, "revenue": false}
	while is_instance_valid(hache) and jet["duree"] < 12.0:
		var faits = hache.get("_rebonds")
		jet["rebonds"] = faits if faits != null else 0
		if en_route.is_valid():
			en_route.call()
		await physics_frame
		jet["duree"] += 1.0 / 60.0
	jet["revenue"] = not is_instance_valid(hache)
	jet["ordre"] = _portes.map(func(coup: Array) -> int: return coup[0])
	jet["degats"] = _portes.reduce(func(somme: int, coup: Array) -> int: return somme + coup[1], 0)
	jet["coups"] = _ennemis.map(func(e: Node3D) -> int: return jet["ordre"].count(e.get_instance_id()) if is_instance_valid(e) else 0)
	return jet


func _dix_rebonds() -> void:
	print("\n-- Lancer de hache : dix rebonds, puis elle revient --")
	for foule: Array in [[20, 4.0, 6.0], [60, 5.5, 7.0]]:
		var jets := []
		for allumee in [false, true]:
			await _se_preparer()
			await _foule(foule[0], foule[1], foule[2])
			jets.append(await _jeter(allumee))
		var eteinte: Dictionary = jets[0]
		var allumee: Dictionary = jets[1]
		_verifier(eteinte["rebonds"] == 0 and eteinte["coups"].max() == 2 and eteinte["revenue"], "%d ennemis, éteinte : tout droit et retour, %d coups, %d dégâts en %.1f s" % [foule[0], eteinte["ordre"].size(), eteinte["degats"], eteinte["duree"]])
		_verifier(allumee["rebonds"] == 10 and allumee["revenue"], "allumée : %d rebonds, puis elle revient (%.1f s)" % [allumee["rebonds"], allumee["duree"]])
		_verifier(allumee["coups"].max() == 3, "trois fois au plus sur le même ennemi %s" % [allumee["coups"]])
		_verifier(allumee["degats"] > 2 * eteinte["degats"], "elle fait plus que doubler : %d coups, %d dégâts" % [allumee["ordre"].size(), allumee["degats"]])

	await _se_preparer()
	for ecart: float in [4.0, 6.0, 8.0]:
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
	var ids := _ennemis.map(func(e: Node3D) -> int: return e.get_instance_id())
	var jet := await _jeter(true)
	_verifier(jet["ordre"].slice(0, 3) == ids and jet["coups"] == [3, 3, 3], "elle traverse celui qui est entre deux rebonds %s" % [jet["coups"]])
	var bulle: String = QuatreCoups.explication(_donnees, Catalogue.obtenir_capacite("lancer_hache"))
	_verifier("rebondit 10 fois" in bulle and "3 fois au plus chacun" in bulle, "au survol : « %s »" % bulle)


func _sans_personne_ou_aller() -> void:
	print("\n-- Lancer de hache allumé : seul, loin, à l'abri, mort ou en fuite --")
	for ecart: float in [5.0, 8.5]:
		await _se_preparer()
		await _poser(Vector3(0.0, 0.0, ecart), 900000)
		var seul := await _jeter(true)
		_verifier(seul["coups"] == [2] and seul["revenue"], "un seul ennemi, à %.1f m : aller et retour %s" % [ecart, seul["coups"]])
	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 3.5), 900000)
	await _poser(Vector3(0.0, 0.0, 13.0), 900000)
	var loin := await _jeter(true)
	_verifier(loin["coups"].min() >= 1, "deux ennemis trop loin l'un de l'autre : elle continue tout droit et touche les deux %s" % [loin["coups"]])

	await _se_preparer()
	var mur := StaticBody3D.new()
	mur.collision_layer = Calques.DECOR
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(0.5, 8.0, 8.0)
	mur.add_child(forme)
	current_scene.add_child(mur)
	mur.global_position = _joueur.global_position + Vector3(2.2, 2.0, 5.0)
	await _poser(Vector3(0.0, 0.0, 5.0), 900000)
	await _poser(Vector3(5.0, 0.0, 5.0), 900000)
	var abri := await _jeter(true)
	_verifier(abri["coups"][0] >= 1 and abri["coups"][1] == 0 and abri["revenue"], "elle ne rebondit pas à travers un mur %s" % [abri["coups"]])
	mur.free()

	await _se_preparer()
	await _foule(20, 4.0, 6.0, 1)
	var morts := await _jeter(true)
	_verifier(morts["ordre"].size() >= 15 and morts["coups"].max() == 1 and morts["revenue"], "ils meurent en route : %d tués, et elle revient" % morts["ordre"].size())

	await _se_preparer()
	await _poser(Vector3(0.0, 0.0, 4.0), 900000)
	var fuyard := await _poser(Vector3(0.0, 0.0, 10.0), 900000)
	var fuite := await _jeter(true, func() -> void:
		if get_nodes_in_group("projectiles_joueur").any(func(hache: Node) -> bool: return hache.get("_rebonds") == 1):
			fuyard.global_position += Vector3(0.0, 0.0, 1.0))
	_verifier(fuite["revenue"] and fuite["duree"] < 6.0, "il fuit plus vite qu'elle : elle renonce et revient (%.1f s)" % fuite["duree"])
