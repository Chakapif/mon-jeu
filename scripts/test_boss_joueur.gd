extends SceneTree
## =============================================================================
## test_boss_joueur.gd — Le corps du boss ne coince jamais le joueur
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_boss_joueur.gd
##
## Joueur collé au boss sous 16 angles, sur le plat et sur une pente de 10°, avec
## et sans saut : il doit pouvoir s'éloigner de 3 m en 1 s dans au moins une
## direction, et le corps ne doit jamais être au-dessus de lui.

const HAUT := Vector3(0.0, 100.0, 0.0)

var _echecs := 0
var _boss: CharacterBody3D
var _joueur: CharacterBody3D
var _sol: StaticBody3D
var _ecrase := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Boss et joueur collés ===")
	Catalogue.choisir_reglages("essai")
	root.get_node("Joueur").relire_donnees()  # la carte ne le refera pas : ses réglages sont déjà là
	Catalogue.forcer_systeme("duel_dragons", false)  # la mécanique d'origine ; à deux : test_duel_dragons.gd
	var scene: Node = load("res://scenes/essai.tscn").instantiate()
	scene.find_child("EvenementManche", true, false).free()
	root.add_child(scene)
	current_scene = scene
	await _images(30)
	_joueur = get_first_node_in_group("joueur")
	_boss = get_first_node_in_group("boss")
	_joueur.set_physics_process(false)  # le test le déplace lui-même

	# Le dragon volant, même posé, ne heurte pas le joueur.
	var combat := get_first_node_in_group("dragon_combat")
	if combat != null:
		_verifier(_joueur in combat.cible.get_collision_exceptions(), "le corps du dragon volant ne heurte pas le joueur")

	_sol = StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(80.0, 2.0, 80.0)
	forme.position.y = -1.0
	_sol.add_child(forme)
	scene.add_child(_sol)

	for pente: float in [0.0, 10.0]:
		_sol.global_transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(pente)), HAUT)
		for saut: bool in [false, true]:
			var rates: Array[int] = []
			_ecrase = 0
			for k in 16:
				var libre := false
				for d in 8:
					await _coller(k * TAU / 16.0, saut)
					if await _partir(d * TAU / 8.0):
						libre = true
						break
				if not libre:
					rates.append(k * 360 / 16)
			_verifier(rates.is_empty() and _ecrase == 0,
				"pente %d°, %s : bloqué aux angles %s, %d images avec le corps au-dessus" % [
				int(pente), "en sautant" if saut else "au sol", rates, _ecrase])

	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


# Le joueur marche 0,5 s vers le milieu du boss depuis l'angle donné.
func _coller(angle: float, saut: bool) -> void:
	_boss.oublier_joueur()
	_boss.circuit = PackedVector3Array()
	_boss.set("etat", _boss.Etat.REPOS)
	_boss.global_position = _au_sol(Vector3.ZERO) + Vector3.UP * 0.1
	_boss.velocity = Vector3.ZERO
	_boss.reset_physics_interpolation()
	_joueur.global_position = _au_sol(Vector3(30.0, 0.0, 30.0)) + Vector3.UP * 0.05
	await _images(20)
	var milieu: Vector3 = _boss.global_position + _boss.avant() * 1.0
	var dehors := Vector3(cos(angle), 0.0, sin(angle))
	var loin := 3.5
	while _boss.distance_bord(milieu + dehors * loin) < 0.6:
		loin += 0.25
	_joueur.global_position = _au_sol(milieu + dehors * loin - HAUT) + Vector3.UP * 0.05
	_joueur.velocity = Vector3(0.0, 8.0 if saut else 0.0, 0.0)
	await _marcher(-dehors, 0.8 if saut else 0.5)


# Vrai s'il s'éloigne de 3 m en 1 s.
func _partir(angle: float) -> bool:
	var depart := _joueur.global_position
	await _marcher(Vector3(cos(angle), 0.0, sin(angle)), 1.0)
	return Vector2(_joueur.global_position.x - depart.x, _joueur.global_position.z - depart.z).length() >= 3.0


func _marcher(direction: Vector3, secondes: float) -> void:
	for i in int(secondes * 60):
		root.get_node("Joueur").personnage.invulnerable = true
		_joueur.velocity.x = direction.x * 5.0
		_joueur.velocity.z = direction.z * 5.0
		if not _joueur.is_on_floor():
			_joueur.velocity.y -= 18.0 / 60.0
		_joueur.move_and_slide()
		for c in _joueur.get_slide_collision_count():
			var choc := _joueur.get_slide_collision(c)
			if choc.get_collider() == _boss and choc.get_normal().y < -0.2:
				_ecrase += 1
		await physics_frame


# Le point du sol d'essai au-dessus de "a_plat" (compté depuis son centre).
func _au_sol(a_plat: Vector3) -> Vector3:
	var normale := _sol.global_basis.y
	var p := HAUT + Vector3(a_plat.x, 0.0, a_plat.z)
	p.y = HAUT.y - (normale.x * a_plat.x + normale.z * a_plat.z) / normale.y
	return p


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
