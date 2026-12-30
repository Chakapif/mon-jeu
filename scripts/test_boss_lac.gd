extends SceneTree
## =============================================================================
## test_boss_lac.gd — Le boss contourne le lac et l'escalier des îles (#224)
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_lac.gd
##
## Sur la vraie carte d'essai, îles présentes. Le joueur (qui ne peut pas mourir)
## est posé à 8 endroits autour du lac, puis de part et d'autre de l'escalier, le
## boss en face : il doit arriver au contact, sans rester bloqué ni passer à
## travers un décor. Joueur perché : le boss garde ses distances, sans grimper ni
## pousser contre l'escalier.

const CENTRE := Vector2(100.0, -105.0)
const DELAI_MAX_S := 45.0
const BLOCAGE_MAX_S := 3.0
const CONTACT := 2.0      # m entre le bord de son corps et le joueur
const HAUTEUR_MAX := 1.5  # m au-dessus du terrain
const LIBRE_IMAGES := 30  # libre moins longtemps (0,5 s) : c'est encore la même retenue
const JAMAIS := -10000    # « _dernier_releve » d'un boss qui n'a pas été retenu
const Calques := preload("res://scripts/calques.gd")
const Barriere := preload("res://scripts/barriere_foudre.gd")
const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")

## [joueur, boss] : x et z. L'escalier va de x = 60 à la rive (x = 74), z = -104.
const AUTOUR_DE_L_ESCALIER := [
	[Vector2(66, -97), Vector2(66, -113)], [Vector2(66, -113), Vector2(66, -96)],
	[Vector2(71, -96), Vector2(68, -115)], [Vector2(69, -114), Vector2(70, -94)],
	[Vector2(62, -99), Vector2(71, -113)], [Vector2(61, -110), Vector2(70, -95)],
]

## Les fois où le boss est retenu au sol, comptées en images de jeu : une nouvelle ne
## commence que s'il a été libre entre-temps. boss.gd, lui, n'en note aucune pendant 2 s
## de temps réel après la précédente : s'y fier dépendait de la vitesse de la machine.
class Retenues:
	var fois := 0
	var _suites := PackedStringArray()  # quand, pour le message seulement
	var _debut := 0
	var _debut_ms := 0
	var _derniere := -LIBRE_IMAGES
	var _image := 0

	func noter(boss: Node3D) -> void:
		_image += 1
		# boss.gd y met l'heure quand il le retient. Effacé à chaque image, il dit
		# seulement si c'est arrivé dans celle-ci.
		if boss._dernier_releve == JAMAIS:
			return
		boss._dernier_releve = JAMAIS
		if _image - _derniere > LIBRE_IMAGES:
			fois += 1
			_debut = _image
			_debut_ms = Time.get_ticks_msec()
			_suites.append("")
		_derniere = _image
		_suites[-1] = "images %d à %d, en %d ms réelles" % [_debut, _image, Time.get_ticks_msec() - _debut_ms]

	func _to_string() -> String:
		return "retenu %d fois%s" % [fois, "" if fois == 0 else " (%s)" % " ; ".join(_suites)]


var _echecs := 0
var _scene: Node
var _iles: Node3D
var _joueur: CharacterBody3D
var _boss: Node3D
var _personnage: Personnage
var _fini_avant := 0  # ms : au-delà, le test est figé


func _initialize() -> void:
	_fini_avant = Time.get_ticks_msec() + 580000
	process_frame.connect(_surveiller)
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss autour du lac et de l'escalier ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	_scene = load("res://scenes/essai.tscn").instantiate()
	# Ni évènement, ni squelettes, ni autre dragon : seul le boss, et les îles.
	for nom: String in ["EvenementManche", "DragonVolant", "BulleEnnemis", "Ennemis"]:
		var noeud := _scene.find_child(nom, true, false)
		if noeud != null:
			noeud.free()
	root.add_child(_scene)
	current_scene = _scene
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	_iles = _scene.get_node("Essais/IlesVolantes")
	_personnage = root.get_node("Joueur").personnage
	_verifier(_iles.presentes and _iles.is_visible_in_tree(), "les îles et leur escalier sont là")
	await _carte_des_chemins()
	_fermer_l_escalier()

	for i in 8:
		var angle := i * TAU / 8.0 + 0.2
		await _rejoindre("lac %d" % i, _libre(angle, 0.8), _libre(angle + PI, 3.0))
	for k in AUTOUR_DE_L_ESCALIER.size():
		var places: Array = AUTOUR_DE_L_ESCALIER[k]
		await _rejoindre("escalier %d" % k, _au_sol(places[0]), _au_sol(places[1]))
	# Sous une île, sur la berge : il est au sol, pas perché.
	await _rejoindre("sous une île", _au_sol(Vector2(134, -83)), _au_sol(Vector2(177, -63)))
	# Là où il est resté perché dans la partie du 27/12.
	await _rejoindre("perché sur la rampe", _au_sol(Vector2(66, -92)), Vector3(60.0, 1.5, -105.0), true)
	await _rejoindre("sous l'escalier", _au_sol(Vector2(45, -80)), Vector3(73.0, -0.5, -105.5), true)

	await _au_contact_dans_la_rampe()
	await _joueur_perche()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le calcul se fait en tâche de fond ; seule la lecture retient le chargement.
func _carte_des_chemins() -> void:
	var limite := Time.get_ticks_msec() + 60000
	while not _boss._navigation.est_prete() and Time.get_ticks_msec() < limite:
		await physics_frame
	var carte: Node = _boss._navigation
	_verifier(carte.est_prete(), "sa carte des chemins : lue en %d ms, calculée en %d ms à côté du jeu, %d polygones" % [
		carte.duree_lecture_ms, carte.duree_calcul_ms, carte.nombre_polygones])
	_verifier(carte != _scene.get_node("NavigationEnnemis"), "elle est à lui : pas celle des squelettes")
	_verifier(carte.duree_lecture_ms <= 200, "le chargement n'attend pas plus de 200 ms")


# Comme pendant l'évènement (evenement_manche.gd) : elle dépasse des marches.
func _fermer_l_escalier() -> void:
	var bas: Vector3 = _iles.to_global(_iles.trajets[0][0])
	var haut: Vector3 = _iles.to_global(_iles.trajets[0][2])
	var vers := ((haut - bas) * Vector3(1, 0, 1)).normalized()
	# La même que dans l'évènement (evenement_manche.gd) : elle ne retient que le joueur.
	var barriere := Barriere.new()
	barriere.largeur_passage = _iles.LARGEUR
	barriere.profondeur = 4.0
	barriere.calque = Calques.FEU
	_scene.add_child(barriere)
	barriere.global_position = bas.lerp(haut, -bas.y / (haut.y - bas.y)) - vers
	barriere.rotation.y = atan2(-vers.x, -vers.z)
	barriere.fermer()


# "mal_parti" : posé dans un décor, il a le droit de passer outre pour en sortir.
func _rejoindre(nom: String, cible: Vector3, depart: Vector3, mal_parti := false) -> void:
	await _placer(cible, depart)
	var images := 0
	var immobile := 0.0
	var pire := 0.0
	var haut := 0.0
	var retenues := Retenues.new()
	var repere: Vector3 = _boss.global_position
	var arrive := false
	var outre := 0
	var passe := false
	var perche := 0    # images d'attaque sur la rampe ou une île
	var enfonce := 0.0
	var murs := {}     # ce qu'il traverse en passant outre, îles exceptées
	while images < DELAI_MAX_S * 60:
		_personnage.invulnerable = true
		await physics_frame
		images += 1
		retenues.noter(_boss)
		if (_boss._sans_choc > 0.0) != passe:
			passe = not passe
			outre += int(passe)
		var du_sol: float = _boss.global_position.y - _terrain(_boss.global_position)
		perche += int(_boss.phase != _boss.Phase.PAUSE and du_sol > 0.3 and _sur_une_ile())
		enfonce = minf(enfonce, du_sol)
		if passe:
			murs.merge(_traverse())
		if images > 60:  # le temps de redescendre, s'il est parti d'en haut
			haut = maxf(haut, du_sol)
		if _boss.distance_bord(_joueur.global_position) <= CONTACT:
			arrive = true
			break
		if _boss.phase != _boss.Phase.PAUSE or _boss.global_position.distance_to(repere) > 1.0:
			immobile = 0.0
			repere = _boss.global_position
		else:
			immobile += 1.0 / 60.0
			pire = maxf(pire, immobile)
	_verifier(arrive and pire <= BLOCAGE_MAX_S and haut <= HAUTEUR_MAX and retenues.fois <= 1
		and (outre == 0 or mal_parti),
		"%s, (%.0f, %.0f) depuis (%.0f, %.0f) : %s en %.1f s, pire blocage %.1f s, reste %.1f m, au plus %.1f m du sol, %s, passé outre %d fois" % [
		nom, cible.x, cible.z, depart.x, depart.z, "au contact" if arrive else "PAS arrivé", images / 60.0, pire,
		_boss.distance_bord(_joueur.global_position), haut, retenues, outre])
	_verifier(perche == 0 and enfonce > -0.3 and murs.is_empty(),
		"%s : %d images d'attaque perché, au plus %.2f m sous le sol, murs traversés %s" % [nom, perche, -enfonce, murs.keys()])


# Une pente le tient aussi au-dessus du terrain, mesuré sous son centre : ce qui le porte
# dit s'il est perché. Le dessous de la rampe, que sa tête frôle, le pousse vers le bas.
func _sur_une_ile() -> bool:
	for i in _boss.get_slide_collision_count():
		var choc: KinematicCollision3D = _boss.get_slide_collision(i)
		for j in choc.get_collision_count():
			if PlaceDeCombat._est_une_ile(choc.get_collider(j)) and choc.get_normal(j).y > 0.0:
				return true
	return false


# Le décor dans lequel est son corps, ni le terrain ni les îles : {nom: true}.
func _traverse() -> Dictionary:
	var corps := PhysicsShapeQueryParameters3D.new()
	corps.shape = _boss.collision.shape
	corps.transform = _boss.collision.global_transform
	corps.collision_mask = _boss.collision_mask
	corps.exclude = [_boss.get_rid(), _joueur.get_rid()]
	var noms := {}
	for touche in _boss.get_world_3d().direct_space_state.intersect_shape(corps):
		var noeud: Node = touche["collider"]
		if not PlaceDeCombat._est_une_ile(noeud) and noeud != _scene.get_node("Terrain/Sol"):
			noms[str(_scene.get_path_to(noeud))] = true
	return noms


# Le héros l'attend tout contre la rampe : le boss n'a plus à marcher, il attaque.
func _au_contact_dans_la_rampe() -> void:
	var depart := Vector3(60.0, 1.5, -105.0)
	await _placer(_au_sol(Vector2(depart.x, depart.z - _boss.rayon_corps - 1.0)), depart)
	var loin := 0.0
	for image in 480:
		_personnage.invulnerable = true
		await physics_frame
		loin = maxf(loin, _boss.distance_bord(_joueur.global_position))
		if _boss.phase != _boss.Phase.PAUSE:
			_verifier(true, "au contact, dans la rampe : il attaque au bout de %.1f s" % (image / 60.0))
			return
	_verifier(false, "au contact, dans la rampe : aucune attaque en 8 s (joueur à %.1f m au plus)" % loin)


# Sur les marches, puis sur la première île, le boss arrivant de chaque côté.
func _joueur_perche() -> void:
	var bas: Vector3 = _iles.to_global(_iles.trajets[0][0])
	var sommet: Vector3 = _iles.to_global(_iles.trajets[0][2])
	var cas := []
	for hauteur: float in [1.6, 3.5, 6.0]:
		var marche := bas.lerp(sommet, (hauteur - bas.y) / (sommet.y - bas.y))
		for depart: Vector2 in [Vector2(45, -104), Vector2(66, -90), Vector2(66, -118)]:
			cas.append(["marche à %.1f m" % hauteur, marche, _au_sol(depart), true])
	cas.append(["première île", _iles.to_global(_iles.centre(0)), _au_sol(Vector2(45, -104)), false])
	for c in cas:
		await _placer(c[1], c[2])
		var retenues := Retenues.new()
		var haut := 0.0
		var charges := 0
		var souffles := 0
		var avant: int = _boss.phase
		var trajet_fin := 0.0  # ce qu'il parcourt encore dans les 8 dernières secondes
		var ici: Vector3 = _boss.global_position
		for i in 60 * 25:
			_personnage.invulnerable = true
			_joueur.global_position = c[1] + Vector3.UP * 0.1
			_joueur.velocity = Vector3.ZERO
			await physics_frame
			retenues.noter(_boss)
			if _boss.phase != avant:
				avant = _boss.phase
				charges += int(avant == _boss.Phase.BALANCE)
				souffles += int(avant == _boss.Phase.SOUFFLE)
			haut = maxf(haut, _boss.global_position.y - _terrain(_boss.global_position))
			if i >= 60 * 17:
				trajet_fin += ici.distance_to(_boss.global_position)
			ici = _boss.global_position
		var loin := Vector2(ici.x - _joueur.global_position.x, ici.z - _joueur.global_position.z).length()
		var a_portee: bool = loin <= float(_boss.reglages["souffle"]["portee"]) and souffles > 0
		_verifier(retenues.fois <= 1 and haut <= HAUTEUR_MAX and charges == 0 and trajet_fin <= 3.0
			and _iles.distance_escalier(ici) >= 8.0 and (a_portee or not c[3]),
			"joueur perché, %s, boss venu de (%.0f, %.0f) : à %.0f m de lui, %.0f m de l'escalier, %d souffle(s), %d charge(s), %s, au plus %.1f m du sol, %.1f m de va-et-vient" % [
			c[0], c[2].x, c[2].z, loin, _iles.distance_escalier(ici), souffles, charges, retenues, haut, trajet_fin])


func _placer(cible: Vector3, depart: Vector3) -> void:
	_boss.oublier_joueur()
	_personnage.restaurer_tout()
	_joueur.global_position = cible + Vector3.UP * 0.3
	_joueur.velocity = Vector3.ZERO
	_boss.global_position = depart + Vector3.UP * 0.3
	_boss.reset_physics_interpolation()
	_boss.poste = _boss.global_position
	await _images(2)
	_boss._dernier_releve = JAMAIS
	_boss.traquer()


# Une erreur de script arrête le déroulé sans quitter : on ne l'attend pas.
func _surveiller() -> void:
	if Time.get_ticks_msec() > _fini_avant:
		_fini_avant += 1000000
		_verifier(false, "test figé")
		quit(1)


# Une place au sec et dégagée sur ce rayon autour du lac.
func _libre(angle: float, rayon_libre: float) -> Vector3:
	var espace := (_scene as Node3D).get_world_3d().direct_space_state
	var forme := SphereShape3D.new()
	forme.radius = rayon_libre
	for biais: float in [0.0, 0.15, -0.15, 0.3, -0.3]:
		for loin in range(29, 50, 2):
			var a: float = angle + biais
			var p := Vector3(CENTRE.x + cos(a) * loin, 30.0, CENTRE.y + sin(a) * loin)
			var rayon := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 60.0, 1)
			var sol := espace.intersect_ray(rayon)
			if sol.is_empty() or sol.position.y < -0.3 or sol.position.y > 3.0:
				continue
			var requete := PhysicsShapeQueryParameters3D.new()
			requete.shape = forme
			requete.transform = Transform3D(Basis.IDENTITY, sol.position + Vector3.UP * (rayon_libre + 0.6))
			requete.collision_mask = 1
			if espace.intersect_shape(requete, 1).is_empty():
				return sol.position
	push_error("pas de place à l'angle %.1f" % angle)
	return Vector3(CENTRE.x + cos(angle) * 35.0, 1.0, CENTRE.y + sin(angle) * 35.0)


func _au_sol(place: Vector2) -> Vector3:
	var point := Vector3(place.x, 8.0, place.y)
	point.y = _terrain(point)
	return point


# Le terrain seul : ni les îles, ni l'escalier, ni les créatures.
func _terrain(point: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(_boss, point)
	return y if y != null else 0.0


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
