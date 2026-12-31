extends SceneTree
## =============================================================================
## test_portes_lieux.gd — Les portes des autres lieux : passées en biais, sans s'y coincer
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_portes_lieux.gd
## Comme test_porte_eglise.gd, plus court : la porte du phare (ouverte pour l'essai) et le
## couloir du tumulus (sa dalle levée), de -30 à 30 degrés, en entrant et en sortant, à pied et
## à 11,6 m/s. Coincé : il demande à bouger, ne bouge pas d'un millimètre pendant 2 s, et ne
## repart ni en arrière ni de côté. La liste dit, porte par porte, ce qui passe.
## D'abord, la tour fermée : le vrai dash et les autres sorts qui déplacent, face au mur et à la porte
## murée, tout autour. Personne ne doit se retrouver dedans.

const Cartes := preload("res://scripts/cartes.gd")
const Lieu := preload("res://scripts/lieux/lieu_vivant.gd")
const ANGLES := [-30, -20, -10, 0, 10, 20, 30]
const ALLURES := [5.0, 11.6]
const COINCE_S := 2.0
const DUREE_S := 6.0
const SORTS_CONTRE_LE_MUR := ["dash", "bond", "teleportation", "teleportation_mage"]

var _joueur: CharacterBody3D
var _echecs := 0
var _gravite := 9.8


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages(Cartes.CARTES["essai"]["reglages"])
	for nom in ["meteorites", "vagues", "horloge_du_monde"]:
		Catalogue.forcer_systeme(nom, false)
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 120:
		await physics_frame
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	_gravite = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	_joueur.set_physics_process(false)
	await _le_dash_contre_la_tour()  # la porte encore murée
	await _le_phare()
	await _le_tumulus()
	_joueur.set_physics_process(true)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _le_phare() -> void:
	var phare := get_first_node_in_group(&"histoire_phare") as Node3D
	if phare == null:
		print("        phare : pas sur la carte en ce moment, pas essayé")
		return
	if not phare.porte_ouverte:
		phare._ouvrir_la_porte()
	for i in 10:
		await physics_frame
	var r := float(phare.reglages["tour"]["rayon_m"])
	# La porte vers +x : dehors à r + 2,5 ; passé dedans sous r - 0,8, dehors au-delà de r + 1.
	await _porte("phare", phare, Vector3(r + 2.5, 0.3, 0.0), Vector3(-1.0, 0.0, 0.0),
		func(ici: Vector3) -> bool: return ici.x < r - 0.8,
		Vector3(r - 1.3, 0.3, 0.0), func(ici: Vector3) -> bool: return ici.x > r + 1.0)


func _le_dash_contre_la_tour() -> void:
	var phare := get_first_node_in_group(&"histoire_phare") as Node3D
	if phare == null or phare.porte_ouverte:
		_verifier(false, "le phare est là, sa porte murée")
		return
	var r := float(phare.reglages["tour"]["rayon_m"])
	var ep := float(phare.reglages["tour"]["epaisseur_m"])
	var combat := _joueur.get_node("CombatJoueur")
	var personnage: Personnage = root.get_node("Joueur").personnage
	for sort: String in SORTS_CONTRE_LE_MUR:
		if root.get_node("Joueur").capacite(sort).is_empty():
			print("        %s : pas connu ici, pas essayé" % sort)
			continue
		var partis := 0
		var dedans: Array[String] = []
		for n in 28:  # deux par pan : son milieu et son coin
			var a := TAU * n / 28.0
			var loin := r + ep / 2.0 + 0.9
			var sol: Variant = phare.sol(phare.to_global(Vector3(cos(a), 0.0, sin(a)) * loin)) if phare.has_method("sol") else null
			var y := maxf(0.3, float(sol) - phare.global_position.y + 0.3) if sol != null else 0.3
			_joueur.global_position = phare.to_global(Vector3(cos(a) * loin, y, sin(a) * loin))
			_joueur.velocity = Vector3.ZERO
			var vers: Vector3 = phare.global_transform.basis * Vector3(-cos(a), 0.0, -sin(a))
			_joueur.cap = atan2(vers.x, vers.z)
			_joueur.get_node("Knight").rotation.y = _joueur.cap
			_joueur.reset_physics_interpolation()
			personnage.restaurer_tout()
			combat.annuler_recharges() if combat.has_method("annuler_recharges") else combat._recharges.clear()
			_joueur.set_physics_process(true)
			Input.action_press("avancer")
			await physics_frame
			partis += int(combat.lancer(sort))
			for i in 50:
				await physics_frame
			Input.action_release("avancer")
			_joueur.set_physics_process(false)
			var ici: Vector3 = phare.to_local(_joueur.global_position)
			if Vector2(ici.x, ici.z).length() < r and ici.y < phare.hauteur - 0.5:
				dedans.append("%d°" % roundi(rad_to_deg(a)))
		_verifier((partis >= 20 or sort != "dash") and dedans.is_empty(), "%s contre la tour murée : parti %d fois sur 28, dedans : %s" % [
			sort, partis, ", ".join(dedans) if not dedans.is_empty() else "jamais"])


func _le_tumulus() -> void:
	var tumulus := Lieu.trouver(self, "tumulus")
	if tumulus == null:
		print("        tumulus : pas sur la carte d'essai, pas essayé")
		return
	for i in 600:
		if tumulus._pret:
			break
		await physics_frame
	tumulus._lever_la_dalle(0.0)
	await physics_frame
	var seuils: Array = tumulus.fiche["butte"]["seuil_m"]
	var dehors := float(seuils[0][0]) + 1.0
	var dedans := float(seuils[1][0])
	# Le couloir vers +z : on entre vers -z.
	await _porte("tumulus", tumulus, Vector3(0.0, float(seuils[0][1]) + 0.6, dehors), Vector3(0.0, 0.0, -1.0),
		func(ici: Vector3) -> bool: return ici.z < dedans - 1.5,
		Vector3(0.0, 0.3, dedans - 2.0), func(ici: Vector3) -> bool: return ici.z > dehors - 0.5)


func _porte(nom: String, lieu: Node3D, dehors: Vector3, vers_dedans: Vector3, entre: Callable, dedans: Vector3, sorti: Callable) -> void:
	for allure: float in ALLURES:
		var rates: Array[String] = []
		var passes := 0
		for sens: float in [1.0, -1.0]:
			for angle: int in ANGLES:
				var axe := (vers_dedans * sens).rotated(Vector3.UP, deg_to_rad(angle))
				var dit: String = await _passer(lieu, dehors if sens > 0.0 else dedans, axe, allure, entre if sens > 0.0 else sorti)
				if dit == "passé":
					passes += 1
				else:
					rates.append("%s %d° %s" % ["entrant" if sens > 0.0 else "sortant", angle, dit])
		_verifier(rates.is_empty(), "%s, à %.1f m/s : passé %d fois sur %d %s" % [nom, allure, passes, ANGLES.size() * 2, rates])


func _passer(lieu: Node3D, depart: Vector3, sens: Vector3, allure: float, passe: Callable) -> String:
	var vers: Vector3 = lieu.global_transform.basis * sens.normalized() * allure
	_joueur.velocity = Vector3.ZERO
	var sol: Variant = lieu.sol(lieu.to_global(depart)) if lieu.has_method("sol") else null
	var y := maxf(depart.y, float(sol) - lieu.global_position.y + 0.3) if sol != null else depart.y
	_joueur.global_position = lieu.to_global(Vector3(depart.x, y, depart.z))
	_joueur.reset_physics_interpolation()
	await physics_frame
	var immobile := 0.0
	var avant := _joueur.global_position
	var temps := 0.0
	var touches: Array[String] = []
	while temps < DUREE_S:
		var vy := _joueur.velocity.y - _gravite / 60.0
		if _joueur.is_on_floor():
			vy = -0.5
		_joueur.velocity = Vector3(vers.x, vy, vers.z)
		_joueur.move_and_slide()
		touches.clear()
		for i in _joueur.get_slide_collision_count():
			var choc := _joueur.get_slide_collision(i)
			touches.append("%s" % ((choc.get_collider() as Node).name if choc.get_collider() is Node else "?"))
		await physics_frame
		temps += 1.0 / 60.0
		var ici: Vector3 = lieu.to_local(_joueur.global_position)
		if passe.call(ici):
			return "passé"
		if _joueur.global_position.distance_to(avant) < 0.001:
			immobile += 1.0 / 60.0
			if immobile >= COINCE_S:
				var ou := "en %s du lieu, contre %s" % [str(ici.snapped(Vector3.ONE * 0.01)), ", ".join(touches)]
				return ("arrêté net de face, il repart, " + ou) if await _repart(vers) else ("COINCÉ " + ou)
		else:
			immobile = 0.0
			avant = _joueur.global_position
	return "pas arrivé, en %s" % str(lieu.to_local(_joueur.global_position).snapped(Vector3.ONE * 0.01))


func _repart(vers: Vector3) -> bool:
	for tour: float in [PI, PI / 2.0, -PI / 2.0]:
		var de := _joueur.global_position
		var sens := vers.rotated(Vector3.UP, tour).normalized() * 3.0
		for n in 24:
			_joueur.velocity = Vector3(sens.x, -0.5, sens.z)
			_joueur.move_and_slide()
			await physics_frame
		if Vector2(_joueur.global_position.x - de.x, _joueur.global_position.z - de.z).length() >= 0.1:
			return true
	return false
