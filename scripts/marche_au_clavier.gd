extends RefCounted
## =============================================================================
## marche_au_clavier.gd — Un essai qui marche comme un joueur
## =============================================================================
## « avancer » tenu, le héros tourné vers où il va comme à la souris : le vrai contrôleur
## (player.gd), sa physique, ses collisions. Jamais posé ni poussé en cours de route : ce qui
## bute pour un joueur bute ici aussi, et l'essai le dit (où, vers quoi) au lieu de passer.
## Les touches : celles du clavier liées aux actions, entrées par la fenêtre.

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")


## Marche vers chaque point de [param points] (monde), l'un après l'autre, jusqu'à
## [param arrive_m] de lui à plat. Une porte fermée à portée l'arrête : F, comme un joueur.
## Faux s'il reste une seconde sans bouger (étourdi, il attend comme un joueur), ou s'il n'arrive pas
## en [param max_s] secondes de jeu à un point. [param fini] : vrai, la marche s'arrête là, réussie
## (un passage pris, une étape passée).
static func vers(heros: CharacterBody3D, points: Array, nom: String, arrive_m := 0.6, max_s := 60.0,
		fini := Callable()) -> bool:
	var arbre := heros.get_tree()
	Input.action_press("avancer")
	var ok := true
	var arrete := false
	for but: Vector3 in points:
		var immobile := 0
		var avant := heros.global_position
		var images := 0
		while not arrete and Vector2(heros.global_position.x - but.x, heros.global_position.z - but.z).length() > arrive_m:
			if fini.is_valid() and fini.call():
				arrete = true
				break
			var vers_lui := but - heros.global_position
			heros.tourner(angle_difference(heros.cap, atan2(vers_lui.x, vers_lui.z)))
			await arbre.physics_frame
			if not is_instance_valid(heros):
				Input.action_release("avancer")
				return false
			immobile = immobile + 1 if heros.global_position.distance_to(avant) < 0.01 \
				and not Etourdissement.est_etourdi(heros) else 0
			avant = heros.global_position
			images += 1
			if immobile > Engine.physics_ticks_per_second / 2:
				var porte := _porte_fermee_a_portee(arbre)
				if porte != null:  # comme un joueur : F, et il repart
					print("    %s : une porte fermée devant lui, F (%s)" % [nom, porte.name])
					await touche(arbre, "fouiller")
					immobile = 0
			if immobile > Engine.physics_ticks_per_second or images > max_s * Engine.physics_ticks_per_second:
				print("    %s : arrêté en %s, à %.1f m de %s, %s" % [nom, heros.global_position.snappedf(0.01),
					Vector2(vers_lui.x, vers_lui.z).length(), but.snappedf(0.01), "BUTE" if immobile > 60 else "trop long"])
				ok = false
				break
		if not ok or arrete:
			break
	Input.action_release("avancer")
	if ok:
		print("    %s : arrivé en %s" % [nom, heros.global_position.snappedf(0.01)])
	return ok


static func _porte_fermee_a_portee(arbre: SceneTree) -> Node:
	for chose: Node in arbre.get_nodes_in_group(&"clic_droit"):
		if chose.get("ouverte") == false and chose.has_method("a_portee") and chose.a_portee():
			return chose
	return null


## Le chemin que la carte connaît (navigation_ennemis.gd) jusqu'à [param but], marché point par
## point : un joueur qui connaît la route.
static func par_les_chemins(heros: CharacterBody3D, but: Vector3, nom: String, max_s := 60.0, fini := Callable()) -> bool:
	var carte: Node = Navigation.pour(heros)
	var arbre := heros.get_tree()
	for i in 30 * Engine.physics_ticks_per_second:
		if carte.est_prete():
			break
		await arbre.physics_frame
	if not carte.est_prete():
		print("    %s : la carte des chemins n'est pas prête" % nom)
		return false
	var route: PackedVector3Array = carte.chemin(heros.global_position, but)
	print("    %s : %d points, %.0f m à vol d'oiseau" % [nom, route.size(), heros.global_position.distance_to(but)])
	if route.size() < 2:
		return false
	return await vers(heros, Array(route).slice(1), nom, 0.6, max_s, fini)


## La touche du clavier liée à [param action], appuyée puis lâchée (une action fabriquée
## n'atteint pas _shortcut_input).
static func touche(arbre: SceneTree, action: String) -> void:
	for appuye in [true, false]:
		var evenement: InputEvent = InputMap.action_get_events(action)[0].duplicate()
		evenement.pressed = appuye
		arbre.root.push_input(evenement)
		for i in 3:
			await arbre.physics_frame
