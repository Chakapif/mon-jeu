extends SceneTree
## =============================================================================
## test_boss_sol.gd — Le boss reste au sol, îles présentes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_sol.gd
##
## Sur la vraie carte d'essai : deux « /vague 10 » de suite avec une mort entre
## les deux, puis le boss face à un joueur posé sur l'escalier des îles. Il ne
## doit jamais se trouver à plus de 2 m au-dessus du terrain.

const Sorcier := preload("res://scripts/sorcier.gd")
const Evenement := preload("res://scripts/evenement_manche.gd")
const FICHIER := "user://test_boss_sol.json"
const CENTRE := Vector2(100.0, -105.0)
const HAUTEUR_MAX := 2.0

var _echecs := 0
var _scene: Node
var _ev: Node
var _joueur: CharacterBody3D
var _boss: Node3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss au sol ===")
	DirAccess.remove_absolute(FICHIER)
	Sorcier.chemin_modele = "res://assets/quaternius/sorcier/sorcier.glb"
	Evenement.manche_imposee = 0
	_scene = load("res://scenes/essai.tscn").instantiate()
	_ev = _scene.find_child("EvenementManche", true, false)
	_ev.fichier_memoire = FICHIER
	_ev.allure = 0.05
	_ev.reprise_imposee = true
	root.add_child(_scene)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)  # la carte reste : on la regarde après la mort
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	current_scene = _scene
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	var personnage: Personnage = root.get_node("Joueur").personnage
	var commandes: GDScript = load("res://scripts/commandes_terminal.gd")

	for tour in [1, 2]:
		print("/vague 10 : ", commandes.executer("/vague 10"))
		await _attendre(func(): return _ev.est_la_manche(), 1200)
		_ev._mise.allure = 0.05
		_verifier(await _poser_au_lac(), "scène %d : une place autour du lac" % tour)
		var en_place: bool = await _attendre(
			func(): return int(_ev.memoire.etat.get("etape", 0)) == 2, 3000)
		_verifier(en_place, "scène %d jouée" % tour)
		_boss = _ev._corps_du_boss()
		var pire := await _suivre(60 * 8)
		_verifier(pire <= HAUTEUR_MAX, "scène %d : boss à %.1f m du sol au plus (en %s)" % [
			tour, pire, _boss.global_position])
		if tour == 1:
			personnage.invulnerable = false
			personnage.modifier_pv(-100000)
			await _images(30)
			var retour: Node = get_first_node_in_group("retour_au_spawn")
			while retour != null and retour.en_cours():
				await physics_frame
			await _images(60 * 8)
			# La mort a tout remplacé par des neufs (#182).
			_ev = current_scene.find_child("EvenementManche", true, false)
			_ev.allure = 0.05
			_joueur = get_first_node_in_group("joueur")
			personnage = root.get_node("Joueur").personnage
			personnage.definir_pv(personnage.obtenir_pv_max())

	# Le joueur de plus en plus haut sur l'escalier : le boss reste en bas.
	var iles: Node3D = _scene.get_node("Essais/IlesVolantes")
	var bas: Vector3 = iles.to_global(iles.trajets[0][0])
	var haut: Vector3 = iles.to_global(iles.trajets[0][2])
	var sol := clampf((0.0 - bas.y) / (haut.y - bas.y), 0.0, 1.0)
	var axe := Vector3(haut.x - bas.x, 0.0, haut.z - bas.z).normalized()
	_ev._oublier_la_barriere()
	_ev.set_process(false)
	var pire := 0.0
	for k in 10:
		var cible := bas.lerp(haut, sol + 0.06 * (k + 1))
		var depart := bas.lerp(haut, sol) - axe.rotated(Vector3.UP, deg_to_rad((k % 3 - 1) * 20.0)) * 12.0
		_boss.oublier_joueur()
		personnage.restaurer_tout()
		_joueur.global_position = cible + Vector3.UP * 0.3
		_joueur.velocity = Vector3.ZERO
		depart.y = maxf(_terrain(depart + Vector3.UP * 3.0), 0.0) + 0.3
		_boss.global_position = depart
		_boss.reset_physics_interpolation()
		_boss.poste = depart
		await _images(2)
		_boss.traquer()
		if k % 2 == 0:
			_boss.preparer_charge()
		pire = maxf(pire, await _suivre(60 * 8))
	_verifier(pire <= HAUTEUR_MAX, "joueur sur l'escalier, 10 fois : au plus %.1f m" % pire)

	await _cinquante_charges()

	await _douze_places()

	# Vu en jeu : posé sous l'escalier, le joueur loin. Il doit en sortir.
	_boss.oublier_joueur()
	root.get_node("Joueur").personnage.restaurer_tout()
	_joueur.global_position = Vector3(45.0, _terrain(Vector3(45.0, 8.0, -80.0)) + 0.2, -80.0)
	_boss.global_position = Vector3(73.0, -0.5, -105.5)
	_boss.reset_physics_interpolation()
	_boss.poste = _boss.global_position
	await _images(2)
	_boss.traquer()
	var coince := _boss.global_position
	await _suivre(60 * 25)
	var sorti := Vector2(_boss.global_position.x - coince.x, _boss.global_position.z - coince.z).length()
	_verifier(sorti > 8.0, "sorti de sous l'escalier : à %.0f m, en %s" % [sorti, _boss.global_position])

	# Posé en l'air (sortie de portail trop haute) : il redescend.
	_boss.traquer()
	_boss.global_position += Vector3.UP * 17.0
	await _images(30)
	var reste: float = _boss.global_position.y - _terrain(_boss.global_position)
	_verifier(reste <= HAUTEUR_MAX, "posé à 17 m en l'air : revenu à %.1f m du sol" % reste)

	DirAccess.remove_absolute(FICHIER)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# La charge de la partie du 27/12 : boss à l'ouest, joueur qui tourne autour de
# (40 ; 0 ; -112). La hauteur est relevée à chaque image.
func _cinquante_charges() -> void:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 1
	var pire := 0.0
	var ou := Vector3.ZERO
	for k in 50:
		_boss.oublier_joueur()
		root.get_node("Joueur").personnage.restaurer_tout()
		var milieu := Vector3(40.0, 0.0, -112.0)
		var rayon := hasard.randf_range(1.0, 7.0)
		var angle := hasard.randf_range(0.0, TAU)
		_joueur.global_position = milieu + Vector3(cos(angle), 0.0, sin(angle)) * rayon + Vector3.UP * 0.5
		_boss.global_position = Vector3(31.8, 0.3, -97.8)
		_boss.reset_physics_interpolation()
		_boss.poste = _boss.global_position
		await _images(2)
		_boss.traquer()
		_boss.preparer_charge()
		for i in 60 * 6:
			root.get_node("Joueur").personnage.invulnerable = true
			# Le joueur court en rond, à sa vitesse.
			angle += _joueur.vitesse / rayon / 60.0 * (1.0 if k % 2 == 0 else -1.0)
			var but := milieu + Vector3(cos(angle), 0.0, sin(angle)) * rayon
			_joueur.global_position.x = but.x
			_joueur.global_position.z = but.z
			await physics_frame
			var haut: float = _boss.global_position.y - _terrain(_boss.global_position)
			if haut > pire:
				pire = haut
				ou = _boss.global_position
			if _boss.phase == _boss.Phase.ESSOUFFLE:
				break
	_verifier(pire <= HAUTEUR_MAX, "50 charges, joueur en mouvement : au plus %.1f m (en %s)" % [pire, ou])


# La scène rejouée pour 12 endroits du joueur autour du lac : la place du boss à
# la sortie du portail, puis 30 s de combat.
func _douze_places() -> void:
	var iles: Node3D = _scene.get_node("Essais/IlesVolantes")
	var personnage: Personnage = root.get_node("Joueur").personnage
	var trouvees := 0
	for k in 12:
		_boss.oublier_joueur()
		personnage.restaurer_tout()
		var place: Variant = null
		for rayon: float in [65.0, 58.0, 72.0, 50.0]:
			for ecart: float in [0.0, 8.0, -8.0]:
				var angle := k * TAU / 12.0 + deg_to_rad(ecart)
				var p := CENTRE + Vector2(cos(angle), sin(angle)) * rayon
				var y: Variant = _terrain(Vector3(p.x, 8.0, p.y))
				if y < -0.4:
					continue
				_joueur.global_position = Vector3(p.x, y + 0.2, p.y)
				_joueur.velocity = Vector3.ZERO
				await _images(3)
				place = _ev._mise.place(_joueur.global_position, CENTRE, 25.0)
				if place != null:
					break
			if place != null:
				break
		if place == null:
			print("position %d : aucune place pour la scène" % k)
			continue
		trouvees += 1
		var spot: Vector3 = place["boss"]
		var a: Vector3 = iles.to_global(iles.trajets[0][0])
		var b: Vector3 = iles.to_global(iles.trajets[0][3])
		var escalier := Geometry2D.get_closest_point_to_segment(Vector2(spot.x, spot.z),
			Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(Vector2(spot.x, spot.z))
		_verifier(spot.y >= -0.45 and escalier >= 12.0,
			"position %d : place %s, au sec, à %.0f m de l'escalier" % [k, spot.snapped(Vector3.ONE * 0.1), escalier])
		await _ev._mise.boss_sort(_boss, place, _joueur.global_position, {})
		_boss.poste = _boss.global_position
		_boss.traquer()
		var parcouru := 0.0
		var pire := 0.0
		var avant := _boss.global_position
		var depart := _joueur.global_position
		for i in 60 * 30:
			personnage.invulnerable = true
			# Le joueur change de place toutes les 7 s, de 18 m de côté.
			if i % 420 == 419:
				var cote := Vector3(-(depart.z - CENTRE.y), 0.0, depart.x - CENTRE.x).normalized()
				var ailleurs := depart + cote * (18.0 if (i / 420) % 2 == 0 else -18.0)
				ailleurs.y = _terrain(ailleurs + Vector3.UP * 8.0) + 0.2
				if ailleurs.y > -0.2:
					_joueur.global_position = ailleurs
			await physics_frame
			parcouru += Vector2(_boss.global_position.x - avant.x, _boss.global_position.z - avant.z).length()
			avant = _boss.global_position
			pire = maxf(pire, avant.y - _terrain(avant))
		_verifier(parcouru >= 15.0 and pire <= HAUTEUR_MAX,
			"position %d : %.0f m parcourus en 30 s, au plus %.1f m du sol" % [k, parcouru, pire])
	_verifier(trouvees >= 10, "%d positions sur 12 avec une place" % trouvees)


# La plus grande hauteur du boss au-dessus du terrain pendant "images".
func _suivre(images: int) -> float:
	var pire := 0.0
	for i in images:
		root.get_node("Joueur").personnage.invulnerable = true
		await physics_frame
		pire = maxf(pire, _boss.global_position.y - _terrain(_boss.global_position))
	return pire


# La hauteur du terrain sous un point, sans compter les îles ni leur escalier.
func _terrain(point: Vector3) -> float:
	var iles := _scene.get_node("Essais/IlesVolantes")
	var exclus: Array[RID] = []
	var espace := (_scene as Node3D).get_world_3d().direct_space_state
	for essai in 30:
		var touche := espace.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP * 0.5, point + Vector3.DOWN * 80.0, 1, exclus))
		if touche.is_empty():
			break
		if not iles.is_ancestor_of(touche.collider) and not touche.collider is CharacterBody3D:
			return touche.position.y
		exclus.append(touche.rid)
	return 0.0


func _poser_au_lac() -> bool:
	for degres in [0, 20, -20, 40, -40, 60, -60, 80, -80, 110, -110, 140, -140, 180]:
		var p := CENTRE + (Vector2.ZERO - CENTRE).normalized().rotated(deg_to_rad(degres)) * 65.0
		var sol := _joueur.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, 8.0, p.y), Vector3(p.x, -12.0, p.y)))
		if sol.is_empty():
			continue
		_joueur.global_position = sol.position + Vector3.UP * 0.2
		var vers := Vector3(CENTRE.x - p.x, 0.0, CENTRE.y - p.y).normalized()
		var rig: Node3D = _joueur.camera_rig
		rig.tourner(angle_difference(rig.rotation.y, atan2(-vers.x, -vers.z)), 0.0, true)
		await _images(12)
		if _ev._mise.place(_joueur.global_position, CENTRE, 25.0) != null:
			return true
	return false


func _attendre(condition: Callable, images: int) -> bool:
	for i in images:
		root.get_node("Joueur").personnage.invulnerable = true
		if condition.call():
			return true
		await physics_frame
	return false


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
