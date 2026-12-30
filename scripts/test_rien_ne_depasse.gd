extends SceneTree
## =============================================================================
## test_rien_ne_depasse.gd — Rien d'un ennemi ne passe à travers une porte fermée, à l'image
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_rien_ne_depasse.gd
## Le point le plus avancé de leur corps et de leurs armes (os du squelette, armes portées), image
## par image : la brute du bélier contre la grande porte, ceux qui la frappent du dedans, ceux qui
## frappent la herse baissée, ceux qui frappent la porte de la grande salle. Code 1 si échec.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const EPAISSEUR := 0.3   # la grande porte (porte.gd)

var _echecs := 0
var _nuit: Node3D
var _heros: CharacterBody3D


func _initialize() -> void:
	_tout.call_deferred()


func _verifier(vrai: bool, quoi: String) -> void:
	print("[%s] %s" % ["OK" if vrai else "ECHEC", quoi])
	if not vrai:
		_echecs += 1


## Le plus loin que va [param ennemi] le long de z, dans le sens [param sens] (1 : vers +z).
static func le_plus_avance(ennemi: Node3D, sens: float) -> float:
	var pire := -INF
	for os: Skeleton3D in ennemi.find_children("*", "Skeleton3D", true, false):
		for i in os.get_bone_count():
			pire = maxf(pire, (os.global_transform * os.get_bone_global_pose(i).origin).z * sens)
	for vue: MeshInstance3D in ennemi.find_children("*", "MeshInstance3D", true, false):
		if vue.skin != null or not vue.is_visible_in_tree():
			continue  # un corps qui suit les os : les os le disent
		var boite := vue.get_aabb()
		for k in 8:
			pire = maxf(pire, (vue.global_transform * boite.get_endpoint(k)).z * sens)
	return pire * sens


func _tout() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	banc.avec_image = false
	root.add_child(banc)
	_nuit = banc.nuit
	_heros = banc.heros
	_heros.set_physics_process(false)
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(_nuit).est_prete():
			break
	await _la_brute()
	await _du_dedans()
	await _la_herse()
	await _la_salle()
	print("RIEN NE DÉPASSE : %s" % ("tout est vert" if _echecs == 0 else "%d échec(s)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Pendant [param secondes], le plus avancé de ceux que [param qui] rend, vers [param sens].
func _mesurer(qui: Callable, sens: float, secondes: float) -> float:
	var pire := -INF * sens
	for i in roundi(secondes * 60.0):
		await physics_frame
		root.get_node("Joueur").personnage.restaurer_tout()
		for e: Node3D in qui.call():
			var z := le_plus_avance(e, sens)
			pire = maxf(pire * sens, z * sens) * sens
	return pire


func _la_brute() -> void:
	print("-- La brute du bélier --")
	var dehors: float = _nuit.porte.global_position.z - EPAISSEUR / 2.0
	for ou: Vector3 in [Vector3(12, 0.1, -2.2), Vector3(12, 9.1, 0.2)]:  # derrière la porte, puis sur le mur au-dessus
		_nuit.aller_au_moment(PackedStringArray(["belier"]))
		_heros.global_position = ou
		for i in 60 * 60:
			await physics_frame
			if is_instance_valid(_nuit.belier.brute):
				break
		var pire := await _mesurer(func() -> Array: return [_nuit.belier.brute] if is_instance_valid(_nuit.belier.brute) else [], 1.0, 30.0)
		_verifier(pire < dehors, "le héros en %s : la brute va jusqu'à z = %.2f, la porte commence à %.2f" % [ou, pire, dehors])


func _du_dedans() -> void:
	print("-- Du dedans, contre la grande porte --")
	_nuit.aller_au_moment(PackedStringArray(["belier"]))
	_heros.global_position = Vector3(30, 9.1, 0.8)
	var dedans: float = _nuit.porte.global_position.z + EPAISSEUR / 2.0
	var eux: Array = []
	for i in 4:
		var e: CharacterBody3D = _nuit.creer_un_soldat(Vector3(10.5 + i, 0.1, 4.0), "un essai")
		_nuit.envoyer(e, null)
		eux.append(e)
	var pire := await _mesurer(func() -> Array: return eux.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant()), -1.0, 25.0)
	_verifier(pire > dedans, "ceux qui la frappent du dedans vont jusqu'à z = %.2f, la porte finit à %.2f" % [pire, dedans])


func _la_herse() -> void:
	print("-- La herse baissée --")
	_nuit.aller_au_moment(PackedStringArray(["herse"]))
	_heros.global_position = Vector3(-9.0, 7.1, 52.5)
	var herse: Node3D = _nuit.suite.herse
	var plan: float = herse._seuil.z
	# Seulement herse baissée : soulevée, on passe dessous.
	var pire := await _mesurer(func() -> Array:
		if herse.etat != herse.Etat.BASSE:
			return []
		return _nuit.vivants().filter(func(e: Node3D) -> bool: return e != herse.brute and e.global_position.z < plan), 1.0, 20.0)
	_verifier(pire < plan, "ceux qui la frappent vont jusqu'à z = %.2f, la herse est à %.2f" % [pire, plan])


func _la_salle() -> void:
	print("-- La porte de la grande salle --")
	_nuit.aller_au_moment(PackedStringArray(["porte"]))
	_heros.global_position = Vector3(30, 9.1, 0.8)
	var plan := 97.0 - 34.0 / 2.0 + 0.5  # forteresse.json : la salle à z = 97 ; forteresse.py : 34 m de long, la porte 0,55 m sous l'arche
	var eux: Array = []
	for i in 4:
		var e: CharacterBody3D = _nuit.creer_un_soldat(Vector3(-1.5 + i, 7.1, 70.0), "un essai")
		_nuit.envoyer(e, null)
		eux.append(e)
	var pire := await _mesurer(func() -> Array: return eux.filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant()), 1.0, 25.0)
	_verifier(pire < plan, "ceux qui la frappent vont jusqu'à z = %.2f, sa porte est à %.2f" % [pire, plan])
