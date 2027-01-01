extends SceneTree
## Le ciel et le soleil de la carte reviennent toujours après une plateforme qui a
## son propre monde : combat relancé, mort pendant un essai, combat arrêté.
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_final_ciel.gd
## Code de sortie 1 si un test échoue.

const Courant := preload("res://scripts/boss_final/foudre/monde/courant.gd")
const Annonce := preload("res://scripts/boss_final/foudre/annonce.gd")
const CombatFinal := preload("res://scripts/boss_final/ossature/combat_final.gd")
const Etape := CombatFinal.Etape

var _monde: Node3D
var _joueur: CharacterBody3D
var _personnage: Personnage
var _boss: CombatFinal
var _camera: Camera3D
var _soleil: DirectionalLight3D
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _secondes(duree: float) -> void:
	for i in maxi(roundi(duree * 60.0), 1):
		await physics_frame
	await process_frame


func _lancer() -> void:
	await _petit_monde()
	var vus := 0
	for element: String in ReglagesBossFinal.ELEMENTS:
		_boss.essai.commencer()
		_boss.aller_a_la_plateforme(element)
		await _secondes(0.5)
		if _boss.plateforme.get_node_or_null("Monde") == null:
			print("\n-- %s : pas de monde à elle, rien à vérifier --" % element)
		else:
			vus += 1
			await _un_monde(element)
		_boss.arreter()
		await _secondes(0.2)
	Catalogue.forcer_systeme("orage_electrique", false)
	_boss.essai.commencer()
	_boss.aller_a_la_plateforme("foudre")
	await _secondes(4.0)
	var monde := _boss.plateforme.get_node("Monde")
	_verifier(not monde.has_node("Arcs") and not monde._eclairs.visible and not monde._lueur.visible, "« orage_electrique » éteint : ni arcs, ni éclairs")
	_boss.arreter()
	await _secondes(0.2)
	_verifier(vus > 0, "%d plateforme(s) avec leur monde" % vus)
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _petit_monde() -> void:
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("boss_final", true)
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	Catalogue.forcer_systeme("quete_refaite_a_la_mort", false)
	root.get_node("Joueur").reinitialiser()
	_personnage = root.get_node("Joueur").personnage
	_monde = Node3D.new()
	root.add_child(_monde)
	current_scene = _monde
	var sol := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(100, 1, 100)
	sol.add_child(forme)
	sol.position.y = -0.5
	_monde.add_child(sol)
	_soleil = DirectionalLight3D.new()
	_monde.add_child(_soleil)
	_joueur = load("res://scenes/player.tscn").instantiate()
	_monde.add_child(_joueur)
	_joueur.global_position = Vector3(3, 0.1, 4)
	_camera = _joueur.camera_rig.spring_arm.get_node("Camera3D")
	_boss = CombatFinal.new()
	_monde.add_child(_boss)
	await _secondes(0.3)


func _un_monde(element: String) -> void:
	print("\n-- %s --" % element)
	_boss.arreter()
	await _secondes(0.2)
	var vue := _camera.far
	_boss.essai.commencer()
	_boss.aller_a_la_plateforme(element)
	await _secondes(0.5)
	var ici := _camera.environment
	_verifier(ici != null and ici != _boss.dalle.ciel.environnement, "sur la plateforme : son ciel à elle")
	# Sous l'eau, le monde n'a pas de soleil à lui : celui de la carte l'éclaire.
	var attendus := 1 if _boss.plateforme.find_children("*", "DirectionalLight3D", true, false).is_empty() else 0
	_verifier(_soleils_d_ailleurs() == attendus, "le soleil de la carte est %s" % ("éteint" if attendus == 0 else "resté, elle n'en a pas"))

	if element == "foudre":
		await _le_courant_se_tait()

	var ancienne := _boss.plateforme
	_boss.aller_a_la_plateforme(element)
	await _secondes(0.5)
	_verifier(not is_instance_valid(ancienne) and _camera.environment != null and _camera.environment != ici
		and _camera.environment != _boss.dalle.ciel.environnement and _soleils_d_ailleurs() == attendus,
		"relancée en plein combat : le ciel de la nouvelle, le même soleil")
	if element == "foudre":
		_verifier(Courant._image.get_pixel(0, 0).a == 0.0, "un nouveau combat : le courant est revenu avec l'orage")

	_personnage.definir_pv(1)
	await _secondes(0.3)
	_verifier(_boss.etape == Etape.DUEL and _boss.plateforme == null, "mort pendant un essai : la phase recommence dans le Néant")
	_verifier(_camera.environment == _boss.dalle.ciel.environnement and _soleil.visible, "le ciel du Néant et le soleil de la carte")

	_boss.aller_a_la_plateforme(element)
	await _secondes(0.5)
	_boss.arreter()
	await _secondes(0.2)
	_verifier(_camera.environment == null and is_equal_approx(_camera.far, vue), "combat arrêté : le ciel de la carte, et sa distance de vue")
	_verifier(_soleils_d_ailleurs() == 1, "le soleil de la carte brille, et lui seul")


# Toute annonce au sol, d'où qu'elle vienne, éteint le courant du décor autour d'elle.
func _le_courant_se_tait() -> void:
	var p := _boss.plateforme
	var ou := _joueur.global_position + Vector3(3, 0, 0)
	var annonce := Annonce.new(2.5)
	p.add_child(annonce)
	annonce.global_position = ou
	await _secondes(0.1)
	var lues := range(Courant.PLACES).map(func(i: int) -> Color: return Courant._image.get_pixel(i, 0))
	_verifier(lues.any(func(z: Color) -> bool: return Vector3(z.r, z.g, z.b).distance_to(ou) < 0.1 and is_equal_approx(z.a, 2.5)),
		"une attaque s'annonce : le courant du décor se tait autour")
	annonce.queue_free()
	await _secondes(0.1)
	_verifier(range(Courant.PLACES).all(func(i: int) -> bool:
		var z := Courant._image.get_pixel(i, 0)
		return Vector3(z.r, z.g, z.b).distance_to(ou) > 0.1 or z.a == 0.0), "elle est passée : il revient")
	p.monde.degager(0.1)
	await _secondes(0.2)
	_verifier(Courant._image.get_pixel(0, 0).a > 100.0, "le tonnerre a chassé l'orage : plus de courant nulle part")


# Les soleils qui éclairent sans appartenir à la plateforme.
func _soleils_d_ailleurs() -> int:
	return root.find_children("*", "DirectionalLight3D", true, false).filter(func(soleil: DirectionalLight3D) -> bool:
		return soleil.is_visible_in_tree() and (_boss.plateforme == null or not _boss.plateforme.is_ancestor_of(soleil))).size()
