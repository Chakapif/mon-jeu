extends SceneTree
## =============================================================================
## test_capacites.gd — Vérifie les 4 capacités de la barre dans la vraie scène
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_capacites.gd
##
## Les touches 1 à 4 et les clics sont de vrais évènements injectés dans le
## moteur. Code de sortie 1 si un test échoue.

const IDS := ["coup_rapide", "coup_puissant", "dash", "lancer_poignards"]

## Point (x, z) devant le château : sol plat, sans arbre (zone interdite au
## décor, voir verifier_monde.gd) sur plus de 20 m vers -Z.
const TERRAIN_DEGAGE := Vector2(54.0, 30.0)

var _scene: Node
var _joueur: CharacterBody3D
var _combat: Node
var _ennemi: CharacterBody3D
var _lecteur: AnimationPlayer
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des capacités ===")
	_tester_donnees()
	await _charger()
	for clip in IDS.map(func(id): return Catalogue.obtenir_capacite(id)["animation"]):
		_verifier(_lecteur.has_animation("combat/" + clip), "clip chargé sur le chevalier : %s" % clip)
	_tester_cases()
	await _tester_frappe(0, "coup_rapide")
	await _tester_frappe(1, "coup_puissant")
	await _tester_dash()
	await _tester_poignards()
	await _tester_refus_mana()
	await _tester_recharges()
	await _tester_action_en_cours()
	await _tester_clic_gauche()
	await _tester_mort()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _tester_donnees() -> void:
	# Les cases suivantes (boule de feu, foudre) : test_sorts_joueur.gd.
	var barre: Array = _personnage().sorts.obtenir_barre().slice(0, IDS.size())
	_verifier(barre == IDS, "ordre des cases : %s" % [barre])
	var couts := IDS.map(func(id): return Catalogue.obtenir_capacite(id)["cout_mana"])
	_verifier(couts == [10, 25, 15, 20], "coûts par case : %s" % [couts])


## Chaque case montre l'icône de sa capacité, le nom passant en info-bulle.
func _tester_cases() -> void:
	for index in IDS.size():
		var capacite := Catalogue.obtenir_capacite(IDS[index])
		var case := _case(index)
		var texture: Texture2D = case.image_icone.texture
		_verifier(texture != null and texture.resource_path == capacite.get("icone", "?")
			and case.tooltip_text == capacite["nom"] and not case.etiquette_nom.visible
			and case.etiquette_numero.text == str(index + 1),
			"case %d : icône et info-bulle « %s »" % [index + 1, case.tooltip_text])


## Scène neuve : un seul ennemi, immobile, à [param distance] m devant le joueur.
## [param lieu] (x, z) déplace le joueur ailleurs qu'au départ.
func _charger(distance := 30.0, lieu := Vector2.INF) -> void:
	if _scene != null:
		_scene.free()
	_personnage().restaurer_tout()
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	_joueur = _scene.get_node("Player")
	_combat = _joueur.get_node("CombatJoueur")
	_lecteur = _joueur.get_node("AnimationPlayer")
	# set_physics_process et non PROCESS_MODE_DISABLED, qui retirerait aussi le
	# corps de la physique : dash et poignard le traverseraient.
	for e in _scene.get_node("Ennemis").get_children():
		e.set_physics_process(false)
	_ennemi = _scene.get_node("Ennemis/SqueletteDroite2")
	if lieu.is_finite():
		# Lâché d'un peu haut : la gravité le pose sur le sol.
		_joueur.global_position = Vector3(lieu.x, _joueur.global_position.y + 3.0, lieu.y)
	await _attendre(1.0)
	# Le chevalier regarde vers -Z au départ.
	_ennemi.global_position = _joueur.global_position + Vector3(0.0, 0.0, -distance)
	await _attendre(0.1)


func _personnage() -> Personnage:
	return root.get_node("Joueur").personnage


func _case(index: int) -> EmplacementSort:
	return _scene.get_node("Hud").emplacements_sorts[index]


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


## Temps de JEU (images physiques), indépendant de la vitesse de la machine.
func _attendre(duree: float) -> void:
	for i in roundi(duree * Engine.physics_ticks_per_second):
		await physics_frame
	await process_frame


func _touche(index: int) -> void:
	for appuye in [true, false]:
		var touche := InputEventKey.new()
		touche.physical_keycode = (KEY_1 + index) as Key
		touche.pressed = appuye
		Input.parse_input_event(touche)
		await process_frame


func _cliquer(position := Vector2(200, 360)) -> void:
	for appuye in [true, false]:
		var clic := InputEventMouseButton.new()
		clic.button_index = MOUSE_BUTTON_LEFT
		clic.pressed = appuye
		clic.position = root.get_final_transform() * position
		Input.parse_input_event(clic)
		await process_frame


func _tester_frappe(index: int, id: String) -> void:
	await _charger(1.5)
	var capacite := Catalogue.obtenir_capacite(id)
	var mana := _personnage().obtenir_mana()
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _touche(index)
	var animation := _lecteur.current_animation
	var pv_tot: int = _ennemi.personnage.obtenir_pv()
	await _attendre(capacite["delai_impact"] + 0.1)
	_verifier(animation == "combat/" + capacite["animation"] and pv_tot == pv
		and _personnage().obtenir_mana() == mana - capacite["cout_mana"]
		and _ennemi.personnage.obtenir_pv() == pv - capacite["degats"],
		"touche %d, %s : mana %d -> %d, PV ennemi %d -> %d après %.1f s (%s)" % [
		index + 1, id, mana, _personnage().obtenir_mana(), pv,
		_ennemi.personnage.obtenir_pv(), capacite["delai_impact"], animation])
	await _attendre(1.5)
	_verifier(_lecteur.current_animation == "kaykit/Idle_A",
		"ensuite, retour au repos : %s" % _lecteur.current_animation)


func _tester_dash() -> void:
	await _charger()
	var capacite := Catalogue.obtenir_capacite("dash")
	var mana := _personnage().obtenir_mana()
	var depart := _joueur.global_position
	await _touche(2)
	var animation := _lecteur.current_animation
	await _attendre(capacite["duree"] + 0.3)
	var ecart := _joueur.global_position - depart
	var distance := Vector2(ecart.x, ecart.z).length()
	_verifier(animation == "combat/" + capacite["animation"]
		and _personnage().obtenir_mana() == mana - 15
		and absf(distance - capacite["distance"]) < 0.05 and ecart.z < 0.0,
		"touche 3, dash : mana %d -> %d, %.3f m vers l'avant en %.1f s (%s)" % [
		mana, _personnage().obtenir_mana(), distance, capacite["duree"], animation])
	var arrivee := _joueur.global_position
	await _attendre(0.5)
	_verifier(_joueur.global_position.distance_to(arrivee) < 0.01
		and _lecteur.current_animation == "kaykit/Idle_A",
		"après le dash : immobile (%.4f m) et au repos (%s)" % [
		_joueur.global_position.distance_to(arrivee), _lecteur.current_animation])

	# Contre un ennemi : le dash s'arrête au contact, sans le traverser.
	await _charger(2.0)
	await _touche(2)
	await _attendre(0.7)
	var reste: float = _joueur.global_position.z - _ennemi.global_position.z
	_verifier(reste > 0.6, "ennemi à 2 m : le joueur reste devant lui (%.2f m)" % reste)


func _tester_poignards() -> void:
	await _charger(8.0)
	var capacite := Catalogue.obtenir_capacite("lancer_poignards")
	var mana := _personnage().obtenir_mana()
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _touche(3)
	var animation := _lecteur.current_animation
	await _attendre(capacite["delai_impact"] + 0.1)
	var en_vol := get_nodes_in_group("projectiles_joueur").size()
	var pv_en_vol: int = _ennemi.personnage.obtenir_pv()
	await _attendre(8.0 / capacite["vitesse_projectile"] + 0.2)
	_verifier(animation == "combat/Throw" and en_vol == 1 and pv_en_vol == pv
		and _personnage().obtenir_mana() == mana - 20
		and _ennemi.personnage.obtenir_pv() == pv - capacite["degats"]
		and get_nodes_in_group("projectiles_joueur").is_empty(),
		"touche 4, poignard à 8 m : mana %d -> %d, %d en vol, PV ennemi %d en vol puis %d" % [
		mana, _personnage().obtenir_mana(), en_vol, pv_en_vol, _ennemi.personnage.obtenir_pv()])

	# Hors de portée, sur un terrain dégagé : au départ, un arbre arrête le
	# poignard à 7,5 m et le contrôle passerait quelle que soit la portée.
	await _lancer_a_distance(20.0, TERRAIN_DEGAGE)
	pv = _ennemi.personnage.obtenir_pv_max()
	_verifier(_ennemi.personnage.obtenir_pv() == pv
		and get_nodes_in_group("projectiles_joueur").is_empty(),
		"ennemi à 20 m, portée %.0f m : PV %d -> %d, poignard disparu" % [
		capacite["portee"], pv, _ennemi.personnage.obtenir_pv()])

	# Témoin : avec une portée assez longue, le même lancer touche. Sinon,
	# quelque chose barre la route et le contrôle précédent ne prouve rien.
	capacite["portee"] = 30.0
	await _lancer_a_distance(20.0, TERRAIN_DEGAGE)
	_verifier(_ennemi.personnage.obtenir_pv() < pv,
		"témoin, portée forcée à 30 m : PV %d -> %d, rien ne barre les 20 m" % [
		pv, _ennemi.personnage.obtenir_pv()])
	Catalogue.recharger()


func _lancer_a_distance(distance: float, lieu: Vector2) -> void:
	await _charger(distance, lieu)
	var capacite := Catalogue.obtenir_capacite("lancer_poignards")
	await _touche(3)
	await _attendre(capacite["delai_impact"] + capacite["portee"] / capacite["vitesse_projectile"] + 0.3)


func _tester_refus_mana() -> void:
	for index in IDS.size():
		await _charger(1.5)
		var cout: int = Catalogue.obtenir_capacite(IDS[index])["cout_mana"]
		var depart := _joueur.global_position
		var pv: int = _ennemi.personnage.obtenir_pv()
		_personnage().definir_mana(cout - 1)
		await _touche(index)
		var animation := _lecteur.current_animation
		await _attendre(1.2)
		_verifier(_personnage().obtenir_mana() == cout - 1
			and _ennemi.personnage.obtenir_pv() == pv
			and _joueur.global_position.distance_to(depart) < 0.01
			and not animation.begins_with("combat/")
			and _combat.recharge_restante(IDS[index]) == 0.0
			and get_nodes_in_group("projectiles_joueur").is_empty(),
			"%s refusé à %d de mana : mana %d, PV ennemi %d -> %d, aucune recharge" % [
			IDS[index], cout - 1, _personnage().obtenir_mana(), pv,
			_ennemi.personnage.obtenir_pv()])


func _tester_recharges() -> void:
	for index in IDS.size():
		await _charger()
		var delai: float = Catalogue.obtenir_capacite(IDS[index])["delai_recharge"]
		await _touche(index)
		var texte: String = _case(index).etiquette_recharge.text
		var autres := IDS.filter(func(id): return _combat.recharge_restante(id) > 0.0)
		await _attendre(delai - 0.15)
		var avant := _personnage().obtenir_mana()
		var trop_tot: bool = _combat.lancer(IDS[index])
		var apres_refus := _personnage().obtenir_mana()
		await _attendre(0.25)
		var cout: int = Catalogue.obtenir_capacite(IDS[index])["cout_mana"]
		var texte_pret: String = _case(index).etiquette_info.text
		var voile_parti: bool = not _case(index).voile.visible
		var mana := _personnage().obtenir_mana()
		var a_temps: bool = _combat.lancer(IDS[index])
		_verifier(texte == "%ds" % ceili(delai) and autres == [IDS[index]]
			and not trop_tot and apres_refus == avant and texte_pret == "%d mana" % cout
			and voile_parti and a_temps and _personnage().obtenir_mana() == mana - cout,
			"%s, recharge %.1f s : case « %s » puis « %s », refusé à %.2f s, accepté ensuite (mana %d -> %d)" % [
			IDS[index], delai, texte, texte_pret, delai - 0.15, mana, _personnage().obtenir_mana()])


## Pendant le geste d'une capacité, les autres attendent.
func _tester_action_en_cours() -> void:
	await _charger(1.5)
	var mana := _personnage().obtenir_mana()
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _touche(1)
	await _touche(0)
	await _attendre(1.0)
	_verifier(_personnage().obtenir_mana() == mana - 25 and _ennemi.personnage.obtenir_pv() == pv - 50,
		"coup rapide pendant le coup puissant : refusé (mana %d -> %d, PV ennemi %d -> %d)" % [
		mana, _personnage().obtenir_mana(), pv, _ennemi.personnage.obtenir_pv()])
	await _touche(0)
	await _attendre(0.7)
	_verifier(_ennemi.personnage.obtenir_pv() == pv - 75,
		"après le geste, le coup rapide part : PV ennemi %d" % _ennemi.personnage.obtenir_pv())


func _tester_clic_gauche() -> void:
	await _charger(1.5)
	var mana := _personnage().obtenir_mana()
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _cliquer()
	await _attendre(0.7)
	_verifier(_personnage().obtenir_mana() == mana and _ennemi.personnage.obtenir_pv() == pv
		and _combat.recharge_restante("coup_rapide") == 0.0,
		"clic gauche dans le monde : aucune attaque (mana %d -> %d, PV %d -> %d)" % [
		mana, _personnage().obtenir_mana(), pv, _ennemi.personnage.obtenir_pv()])
	await _cliquer(_case(0).get_global_rect().get_center())
	var texte: String = _case(0).etiquette_recharge.text
	await _touche(0)
	await _attendre(0.7)
	_verifier(_personnage().obtenir_mana() == mana - 10 and _ennemi.personnage.obtenir_pv() == pv - 25
		and texte == "1s",
		"clic sur la case 1 = coup rapide, recharge partagée avec la touche 1 (« %s ») : mana %d -> %d, PV %d -> %d" % [
		texte, mana, _personnage().obtenir_mana(), pv, _ennemi.personnage.obtenir_pv()])
	await _attendre(0.5)
	mana = _personnage().obtenir_mana()
	await _cliquer(_case(2).get_global_rect().get_center())
	await _attendre(0.6)
	_verifier(_personnage().obtenir_mana() == mana - 15,
		"clic sur la case 3 : dash seul, sans coup rapide (mana %d -> %d)" % [
		mana, _personnage().obtenir_mana()])


func _tester_mort() -> void:
	await _charger(8.0)
	var pv: int = _ennemi.personnage.obtenir_pv()
	await _touche(3)
	await _attendre(0.2)
	_combat.recevoir_degats(1000)
	await _attendre(1.5)
	_verifier(_ennemi.personnage.obtenir_pv() == pv and get_nodes_in_group("projectiles_joueur").is_empty(),
		"mort pendant le geste de lancer : pas de poignard, PV ennemi %d" % _ennemi.personnage.obtenir_pv())
