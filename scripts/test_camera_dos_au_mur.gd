extends SceneTree
## =============================================================================
## test_camera_dos_au_mur.gd — Dos à un mur, la caméra passe au-dessus du héros
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_camera_dos_au_mur.gd
## Avec un vrai joueur : jamais dans sa tête, jamais sous un mur ou au-dessus d'un
## plafond, sans saut ni tremblement, sans tourner toute seule ; tirer et désigner
## un ennemi marchent pareil. Éteint, rien ne change. Code de sortie 1 en cas d'échec.

const Cartes := preload("res://scripts/cartes.gd")
const Maison := preload("res://scripts/maison.gd")
const Plan := preload("res://scripts/plan_maison.gd")
const SYSTEME := "camera_dos_au_mur"

var _nb := 0
var _echecs := 0
var _monde: Node3D
var _joueur: CharacterBody3D
var _rig: Node3D
var _bras: SpringArm3D
var _camera: Camera3D
var _crane := 0.0  # le haut de son casque, au-dessus de ses pieds


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + texte)


func _lancer() -> void:
	root.size = Vector2i(1280, 720)
	_verifier(not Catalogue.systeme_actif(SYSTEME), "carte de jeu : système éteint")
	await _batir()
	await _tester_eteint()
	Catalogue.choisir_reglages("essai")
	_verifier(Catalogue.systeme_actif(SYSTEME), "carte d'essai : système allumé")
	await _tester_les_murs()
	await _tester_en_marchant()
	await _tester_viser()
	await _tester_en_vol_et_fige()
	await _tester_la_maison()
	_monde.free()
	Catalogue.choisir_reglages("")
	await _tester_la_tour()
	print("\n=== %d vérifications, %d échec(s) ===" % [_nb, _echecs])
	quit(1 if _echecs > 0 else 0)


# --- Outils -------------------------------------------------------------------

func _batir() -> void:
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	_bloc(Vector3(200.0, 1.0, 200.0), Vector3(0.0, -0.5, 0.0))
	_prendre(load("res://scenes/player.tscn").instantiate())
	_monde.add_child(_joueur)
	await _images(30)
	_mesurer()


## Le haut de ce qu'il porte sur la tête.
func _mesurer() -> void:
	_crane = 0.0
	for piece: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree():
			_crane = maxf(_crane, (piece.global_transform * piece.get_aabb()).end.y - _joueur.global_position.y)
	print("        le haut du casque est à %.2f m" % _crane)


func _prendre(joueur: CharacterBody3D) -> void:
	_joueur = joueur
	_rig = _joueur.get_node("CameraPivot")
	_bras = _rig.get_node("PitchPivot/SpringArm3D")
	_camera = _bras.get_node("Camera3D")


func _images(nombre: int) -> void:
	for i in nombre:
		await physics_frame


func _bloc(taille: Vector3, lieu: Vector3) -> StaticBody3D:
	var bloc := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = taille
	bloc.add_child(forme)
	bloc.position = lieu  # avant l'ajout : sinon il pousse un instant ce qui est à l'origine
	_monde.add_child(bloc)
	return bloc


## Le héros ici, tourné vers [param cap], la caméra derrière lui.
func _poser(ou: Vector3, cap: float, inclinaison := -20.0) -> void:
	_joueur.global_position = ou
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = cap
	_rig.rotation.y = cap + PI
	_rig.pitch_pivot.rotation.x = deg_to_rad(inclinaison)
	_joueur.reset_physics_interpolation()


## Angle entre le milieu de l'écran et le devant de son casque (degrés).
func _ecart_au_heros() -> float:
	var visage: Vector3 = _joueur.global_position + Vector3.UP * _crane * 0.8 + _joueur.devant() * 0.35
	return rad_to_deg((-_camera.global_basis.z).angle_to(visage - _camera.global_position))


## Rien entre la caméra et le casque, dans les deux sens.
func _heros_cache() -> bool:
	var casque := _joueur.global_position + Vector3.UP * _crane
	var espace := _joueur.get_world_3d().direct_space_state
	for sens: Array in [[casque, _camera.global_position], [_camera.global_position, casque]]:
		var rayon := PhysicsRayQueryParameters3D.create(sens[0], sens[1], 1, [_joueur.get_rid()])
		if not espace.intersect_ray(rayon).is_empty():
			return true
	return false


## La caméra dans la tête : à moins de 35 cm de l'axe du corps, sous le casque.
func _dans_la_tete() -> bool:
	var ecart := _camera.global_position - _joueur.global_position
	return Vector2(ecart.x, ecart.z).length() < 0.35 and ecart.y < _crane + 0.1


# --- Les murs -----------------------------------------------------------------

func _tester_eteint() -> void:
	print("\n-- Éteint : la caméra d'avant --")
	var mur := _bloc(Vector3(8.0, 6.0, 1.0), Vector3(0.0, 3.0, -0.5))
	_poser(Vector3(0.0, 0.02, 0.4), 0.0)
	await _images(60)
	_verifier(_rig.pitch_pivot.position.y == 0.0 and _bras.rotation.x == 0.0
		and is_equal_approx(_camera.position.z, _bras.get_hit_length()),
		"dos au mur, rien ne monte ; caméra à %.2f m" % _camera.position.z)
	_verifier(_dans_la_tete(), "et elle est bien dans sa tête : c'est le défaut corrigé")
	mur.free()


func _tester_les_murs() -> void:
	print("\n-- Dos au mur --")
	for cas: Array in [["un grand mur", 6.0, INF], ["un mur de 3 m", 3.0, INF], ["un muret", 1.8, INF],
			["un mur, sous un plafond bas", 6.0, 3.2]]:
		var blocs := [_bloc(Vector3(8.0, cas[1], 1.0), Vector3(0.0, cas[1] / 2.0, -0.5))]
		if cas[2] < INF:
			blocs.append(_bloc(Vector3(8.0, 1.0, 8.0), Vector3(0.0, cas[2] + 0.5, 3.0)))
		for inclinaison: float in [-20.0, 10.0, -60.0]:
			for recul: float in [0.4, 1.0]:
				_poser(Vector3(0.0, 0.02, recul), 0.0, inclinaison)
				await _images(60)
				var lieu := _camera.global_position
				var bouge := 0.0
				for i in 60:
					await physics_frame
					bouge = maxf(bouge, _camera.global_position.distance_to(lieu))
				_verifier(not _dans_la_tete() and not _heros_cache() and lieu.y < cas[2]
					and _ecart_au_heros() < _camera.fov / 2.0 and bouge < 0.02,
					"dos à %s, à %.1f m, vue à %d° : caméra à %.2f m du sol, héros à %.0f° du centre, bouge de %.3f m" % [
					cas[0], recul, inclinaison, lieu.y, _ecart_au_heros(), bouge])
		for bloc: Node3D in blocs:
			bloc.free()
	_poser(Vector3(0.0, 0.02, 10.0), 0.0)
	await _images(90)
	_verifier(_bras.get_hit_length() > 4.9 and is_equal_approx(_camera.position.z, _bras.get_hit_length())
		and _rig.pitch_pivot.position.y == 0.0 and _bras.rotation.x == 0.0, "loin des murs : la caméra d'avant, à %.2f m" % _camera.position.z)


# --- En marchant --------------------------------------------------------------

## Le même trajet, éteint puis allumé : la caméra ne fait pas de plus grand bond, et
## ce qu'elle ajoute (monter, regarder plus bas) va doucement.
func _tester_en_marchant() -> void:
	print("\n-- Longer un mur, passer un coin, s'éloigner --")
	# Une ruine : un mur le long de X, un coin, un pilier à part.
	var blocs := [_bloc(Vector3(12.0, 5.0, 1.0), Vector3(0.0, 2.5, -0.5)), _bloc(Vector3(1.0, 5.0, 8.0), Vector3(-6.5, 2.5, 3.0)),
		_bloc(Vector3(1.0, 3.0, 1.0), Vector3(10.0, 1.5, 2.0))]
	var trajets := {
		"longer le mur": [[Vector3(-5.0, 0.0, 0.45), Vector3(9.0, 0.0, 0.45)], null],
		"le longer de face, vue vers le large": [[Vector3(-5.0, 0.0, 0.45), Vector3(9.0, 0.0, 0.45)], 0.0],
		"passer le coin": [[Vector3(-5.5, 0.0, 6.0), Vector3(-5.5, 0.0, 0.6), Vector3(4.0, 0.0, 0.6)], null],
		"partir du mur": [[Vector3(0.0, 0.0, 0.45), Vector3(0.0, 0.0, 9.0)], 0.0],
		"passer devant le pilier": [[Vector3(6.0, 0.0, 3.0), Vector3(14.0, 0.0, 3.0)], 0.0],
	}
	for nom: String in trajets:
		var lus: Array[Dictionary] = []
		for allume: bool in [false, true]:
			Catalogue.forcer_systeme(SYSTEME, allume)
			lus.append(await _parcourir(trajets[nom][0], trajets[nom][1]))
		var avant := lus[0]
		var lu := lus[1]
		_verifier(lu["bond"] <= avant["bond"] + 0.12 and lu["montee"] < 0.42 and lu["bascule"] < 4.0,
			"%s : plus grand bond en une image %.2f m (avant : %.2f), montée %.2f m, bascule %.1f°" % [
			nom, lu["bond"], avant["bond"], lu["montee"], lu["bascule"]])
		# Un pilier qui passe d'un coup dans son dos : le temps de monter, pas plus.
		_verifier(lu["tete"] <= mini(avant["tete"], 12) and lu["lacet"] < 0.001 and lu["retours"] <= 2,
			"  dans la tête %d image(s) sur %d (avant : %d), %.4f rad de côté, %d changement(s) de sens" % [
			lu["tete"], lu["images"], avant["tete"], lu["lacet"], lu["retours"]])
	Catalogue.forcer_systeme(SYSTEME, true)
	for bloc: Node3D in blocs:
		bloc.free()


# À 10 m/s. [param cap] : il regarde toujours par là (pas de côté) ; null : devant lui.
func _parcourir(points: Array, cap: Variant) -> Dictionary:
	var lu := {"bond": 0.0, "montee": 0.0, "bascule": 0.0, "tete": 0, "images": 0, "retours": 0, "lacet": 0.0}
	var vers: Vector3 = points[1] - points[0]
	_joueur.set_process(false)
	_poser(points[0] + Vector3.UP * 0.02, atan2(vers.x, vers.z) if cap == null else cap)
	await _images(60)
	var sens := 0.0
	for i in range(1, points.size()):
		while true:
			var reste: Vector3 = (points[i] - _joueur.global_position) * Vector3(1, 0, 1)
			if reste.length() < 0.2:
				break
			var avant := [_camera.global_position - _joueur.global_position, _rig.pitch_pivot.position.y, _bras.rotation.x]
			_joueur.global_position += reste.limit_length(10.0 / Engine.physics_ticks_per_second)
			if cap == null:
				var tourne := clampf(angle_difference(_joueur.cap, atan2(reste.x, reste.z)), -0.1, 0.1)
				_joueur.cap += tourne
				_rig.rotation.y += tourne
			await physics_frame
			var monte: float = _rig.pitch_pivot.position.y - avant[1]
			lu["images"] += 1
			lu["bond"] = maxf(lu["bond"], (_camera.global_position - _joueur.global_position).distance_to(avant[0]))
			lu["montee"] = maxf(lu["montee"], absf(monte))
			lu["bascule"] = maxf(lu["bascule"], rad_to_deg(absf(_bras.rotation.x - avant[2])))
			lu["tete"] += int(_dans_la_tete())
			lu["lacet"] = maxf(lu["lacet"], absf(angle_difference(_rig.rotation.y, _joueur.cap + PI)))
			if absf(monte) > 0.005:
				lu["retours"] += int(sens != 0.0 and signf(monte) != sens)
				sens = signf(monte)
	_joueur.set_process(true)
	return lu


# --- Tirer, désigner ----------------------------------------------------------

## La même flèche et le même clic droit, au large puis dos au mur.
func _tester_viser() -> void:
	print("\n-- Tirer et désigner --")
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	_monde.add_child(ennemi)
	ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	var ciblage: Node = _joueur.get_node("Ciblage")
	var combat: Node = _joueur.get_node("CombatJoueur")
	var directions: Array[Vector3] = []
	for dos_au_mur: bool in [false, true]:
		var ou := Vector3(0.0, 0.02, 0.4) if dos_au_mur else Vector3(0.0, 0.02, 40.0)
		var mur := _bloc(Vector3(8.0, 6.0, 1.0), Vector3(0.0, 3.0, -0.5))
		_poser(ou, 0.0)
		ennemi.global_position = ou + Vector3(1.0, 0.0, 8.0)
		await _images(60)
		var point := _camera.unproject_position(ennemi.global_position + Vector3.UP * 0.9)
		_verifier((_rig.pitch_pivot.position.y > 1.5) == dos_au_mur and root.get_visible_rect().has_point(point)
			and ciblage.ennemi_sous(point) == ennemi and ciblage.ennemi_sous(point + Vector2(400, 0)) == null,
			"%s : un ennemi à 8 m est à l'écran (%s) et se désigne là où on le voit" % [
			"dos au mur" if dos_au_mur else "au large", point.round()])
		# Sans cible, un tir part devant le héros, pas vers le milieu de l'écran.
		combat._en_cours = {"portee": 20.0, "vitesse_projectile": 20.0, "degats": 1, "id": "essai"}
		combat._cible = null
		combat._cible_designee = false
		combat._tirer()
		var tirs := get_nodes_in_group("projectiles_joueur")
		directions.append(tirs[-1].direction)
		for tir in tirs:
			tir.free()
		combat._en_cours = {}
		mur.free()
	_verifier(directions[0].is_equal_approx(directions[1]) and directions[0].is_equal_approx(Vector3.BACK),
		"une flèche sans cible part pareil, droit devant : %s et %s" % directions)
	ennemi.free()


func _tester_en_vol_et_fige() -> void:
	print("\n-- En vol, ou quand un autre script tient la caméra --")
	var mur := _bloc(Vector3(8.0, 60.0, 1.0), Vector3(0.0, 30.0, -0.5))
	_poser(Vector3(0.0, 0.02, 0.4), 0.0)
	await _images(60)
	_verifier(_rig.pitch_pivot.position.y > 2.0, "au sol, dos au mur : montée de %.2f m" % _rig.pitch_pivot.position.y)
	_joueur.set_physics_process(false)
	await _images(60)
	_verifier(_rig.pitch_pivot.position.y == 0.0 and _bras.rotation.x == 0.0, "héros figé (canon, trajet) : la caméra normale")
	_joueur.set_physics_process(true)
	await _images(60)
	var vol: Node3D = _joueur.get_node("VolPlane")
	vol.decoller({"chute_par_seconde": 0.2})
	await _images(60)
	_verifier(vol.actif() and _rig.pitch_pivot.position.y == 0.0 and _bras.rotation.x == 0.0,
		"en vol, les tirs suivent la vue : la caméra normale")
	vol.arreter()
	mur.free()


# --- Les endroits étroits -----------------------------------------------------

## La maison du joueur, 2 cases sur 2 : murs de 4,16 m, toit en pente.
func _tester_la_maison() -> void:
	print("\n-- Dans la maison du joueur --")
	var maison: Node3D = Maison.new()
	var o := Vector2i(10, 10)
	for case: Vector2i in [o, o + Vector2i.RIGHT, o + Vector2i.DOWN, o + Vector2i.ONE]:
		maison.plan.pieces[Plan.sol(case)] = {"piece": "sol", "tour": 0, "y": 0.4, "bas": 0.0}
		maison.plan.pieces[Plan.toit(case)] = {"piece": "toit", "tour": 0}
	for case: Vector2i in [o, o + Vector2i.RIGHT, o + Vector2i.DOWN, o + Vector2i.ONE]:
		for cote: Vector2i in Plan.VOISINES:
			if not maison.plan.a_un_sol(case + cote):
				var bord := Plan.bord(case, cote)
				maison.plan.pieces[bord] = {"piece": "mur", "tour": maison.plan.dehors(bord)}
	_monde.add_child(maison)
	maison.set_process(false)  # pas de chemins d'ennemis ici
	await _images(5)
	var milieu := (Plan.centre(Plan.sol(o)) + Plan.centre(Plan.sol(o + Vector2i.ONE))) / 2.0 + Vector3.UP * 0.42
	var dedans := func(vue: Vector3) -> bool:
		var ecart := vue - milieu
		return maxf(absf(ecart.x), absf(ecart.z)) < Plan.CASE and _sous_le_toit(vue)
	var ou: Array[Vector3] = [milieu]
	for x: float in [-1.9, 0.0, 1.9]:
		for z: float in [-1.9, 1.9]:
			ou.append(milieu + Vector3(x, 0.0, z))
	await _tester_un_lieu("la maison", ou, dedans)
	maison.free()


# Du sol au plafond, là où est le héros (m).
func _plafond() -> float:
	var ici := _joueur.global_position
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(ici + Vector3.UP, ici + Vector3.UP * 30.0, 1, [_joueur.get_rid()]))
	return touche["position"].y - ici.y if not touche.is_empty() else INF


func _sous_le_toit(vue: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(vue, vue + Vector3.UP * 20.0, 1, [_joueur.get_rid()])
	rayon.hit_back_faces = true
	return not _joueur.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


## La tour de guet de la carte d'essai : salle ronde, colimaçon, sommet.
func _tester_la_tour() -> void:
	print("\n-- Dans la tour de guet --")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == Cartes.CARTES["essai"]["scene"] and i > 10:
			break
	for noeud: String in ["BulleEnnemis", "Vagues", "Essais/EvenementManche", "Essais/DragonVolant"]:
		current_scene.get_node(noeud).process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("Joueur").personnage.invulnerable = true
	_prendre(current_scene.get_node("Player"))
	await _images(20)
	_mesurer()
	var tour: Node3D = current_scene.get_node("Chateau/Tour_Guet")
	var escalier: Node3D = tour.get_node("TourOuverte/Salle/Escalier")
	_verifier(Catalogue.systeme_actif(SYSTEME), "la carte d'essai l'allume")
	var axe := Vector2(0, -4.03)  # test_tour_ouverte.gd
	var dedans := func(vue: Vector3) -> bool:
		var ici := tour.global_transform.affine_inverse() * vue
		return Vector2(ici.x, ici.z).distance_to(axe) < 4.0 or (absf(ici.x) < 1.5 and ici.z > -0.5) or ici.y > 18.5
	var salle: Array[Vector3] = []
	for angle in [30.0, 210.0, 240.0, 330.0]:
		salle.append(tour.global_transform * Vector3(sin(deg_to_rad(angle)) * 2.4 + axe.x, 0.95, cos(deg_to_rad(angle)) * 2.4 + axe.y))
	await _tester_un_lieu("la salle ronde", salle, dedans)
	var marches: Array[Vector3] = []
	for angle in range(60, int(escalier.angle_total) - 40, 110):
		marches.append(escalier.global_transform * escalier.point(angle, 2.4) + Vector3.UP * 0.1)
	await _tester_un_lieu("l'escalier", marches, dedans)


## Partout, tourné de huit côtés : dans la pièce, sous le plafond, hors de sa tête,
## et rien entre la caméra et lui. Sous un plafond plus bas que son casque (sous les
## marches de la tour), il n'y a pas de place au-dessus de lui : elle reste dessous.
func _tester_un_lieu(nom: String, lieux: Array[Vector3], dedans: Callable) -> void:
	var lu := {}
	_verifier(lieux.all(func(ou: Vector3) -> bool: return root.get_node("Sauvegarde").position_valide(_joueur, ou + Vector3.UP * 0.05)),
		"%s : le héros tient debout aux %d endroits" % [nom, lieux.size()])
	for allume: bool in [false, true]:
		Catalogue.forcer_systeme(SYSTEME, allume)
		lu[allume] = {"vues": 0, "tete": 0, "dehors": 0, "cache": 0, "tremble": 0, "trop_bas": 0, "traverse": 0}
		for ou in lieux:
			for d in 8:
				_poser(ou, d * TAU / 8.0)
				await _images(45)
				var lieu := _camera.global_position
				await _images(10)
				lu[allume]["vues"] += 1
				lu[allume]["dehors"] += int(not dedans.call(_camera.global_position))
				lu[allume]["tremble"] += int(_camera.global_position.distance_to(lieu) > 0.03)
				if _plafond() < _crane + 0.2:
					lu[allume]["trop_bas"] += 1
					lu[allume]["traverse"] += int(_rig.pitch_pivot.global_position.y > _joueur.global_position.y + _plafond())
					continue
				lu[allume]["tete"] += int(_dans_la_tete())
				lu[allume]["cache"] += int(_heros_cache())
				if allume and (_dans_la_tete() or _heros_cache()):
					print("        en %s, tourné de %d° : caméra à %s, plafond à %.2f m" % [
						ou.snappedf(0.01), d * 45, (_camera.global_position - _joueur.global_position).snappedf(0.01), _plafond()])
	print("        avant : %s" % lu[false])
	_verifier(lu[true]["dehors"] == 0 and lu[true]["cache"] == 0 and lu[true]["tremble"] == 0
		and lu[true]["traverse"] == 0 and lu[true]["vues"] > 2 * lu[true]["trop_bas"],
		"%s : %s" % [nom, lu[true]])
	_verifier(lu[true]["tete"] == 0, "  jamais dans sa tête (avant : %d fois sur %d)" % [lu[false]["tete"], lu[false]["vues"]])
