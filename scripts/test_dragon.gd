extends SceneTree
## =============================================================================
## test_dragon.gd — Le dragon décoratif tourne au-dessus du joueur
## =============================================================================
##   godot --headless --path . -s res://scripts/test_dragon.gd
##
## Les images sont simulées à pas fixe en appelant `_process` à la main.

const PAS := 1.0 / 30.0
const VITESSE_JOUEUR := 10.0

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests du dragon ===")
	var monde: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(monde)
	var dragon: Path3D = load("res://scenes/essais/dragon_volant.tscn").instantiate()
	monde.add_child(dragon)
	var joueur: Node3D = monde.get_node("Player")
	for i in 3:
		await process_frame
	dragon.set_process(false)
	joueur.set_physics_process(false)

	var lecteur: AnimationPlayer = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	var boucles := true
	for n in ["vol", "plane"]:
		boucles = boucles and lecteur.has_animation(n) \
				and lecteur.get_animation(n).loop_mode == Animation.LOOP_LINEAR
	_verifier(boucles, "animations « vol » et « plane » en boucle")
	var clips := {}
	for i in int(30.0 / PAS):
		lecteur.advance(PAS)
		dragon._process(PAS)
		clips[lecteur.current_animation] = true
	_verifier(clips.size() == 1 and clips.has("vol"), "bat des ailes sans jamais planer %s" % [clips.keys()])
	_verifier(dragon.find_children("*", "CollisionObject3D", true, false).is_empty()
			and dragon.find_children("*", "CollisionShape3D", true, false).is_empty(),
			"aucune collision")
	var groupes: Array = []
	for noeud in [dragon] + dragon.find_children("*", "", true, false):
		for g in noeud.get_groups():
			if not String(g).begins_with("_"):
				groupes.append(g)
	_verifier(groupes.is_empty(), "dans aucun groupe %s" % [groupes])

	var suiveur: PathFollow3D = dragon.get_child(0)
	var penche: Node3D = suiveur.get_child(0)
	var plus_haut := 0.0
	for x in range(-240, 241, 10):
		for z in range(-240, 241, 10):
			plus_haut = maxf(plus_haut, dragon.sommet_sous(Vector3(x, 0, z), 0.0))
	print("     plus haut obstacle de la carte : %.1f m" % plus_haut)

	# Joueur immobile : un tour complet.
	_avancer(dragon, 20.0)
	var ecart_min := INF
	var ecart_max := 0.0
	var avant := suiveur.global_position
	var sens_ok := true
	var penche_ok := true
	for i in int(dragon.duree_tour / PAS):
		dragon._process(PAS)
		var p := suiveur.global_position
		var rayon := Vector2(p.x - joueur.global_position.x, p.z - joueur.global_position.z)
		ecart_min = minf(ecart_min, rayon.length())
		ecart_max = maxf(ecart_max, rayon.length())
		var vol := (p - avant) * Vector3(1, 0, 1)
		sens_ok = sens_ok and suiveur.global_basis.z.dot(vol.normalized()) > 0.9
		var vers_centre := Vector3(-rayon.x, 0, -rayon.y).normalized()
		penche_ok = penche_ok and penche.global_basis.y.normalized().dot(vers_centre) > 0.1
		avant = p
	_verifier(ecart_min > dragon.rayon - 1.0 and ecart_max < dragon.rayon + 1.0,
			"cercle centré sur le joueur : rayon de %.1f à %.1f m" % [ecart_min, ecart_max])
	_verifier(sens_ok, "la tête regarde dans le sens du vol")
	_verifier(penche_ok, "penche vers le centre")
	var elevation := rad_to_deg(atan2(suiveur.global_position.y - joueur.global_position.y,
			dragon.rayon))
	print("     au départ : %.1f m au-dessus du joueur (%.0f° d'élévation)"
			% [suiveur.global_position.y - joueur.global_position.y, elevation])

	# Traversée de la carte en zigzag à 10 m/s.
	var garde_min := INF
	var pas_max := 0.0
	var centre_max := 0.0
	var altitude_max := 0.0
	var trajet := [Vector2(230, 0), Vector2(230, 230), Vector2(-230, 230), Vector2(-230, 0),
			Vector2(230, -90), Vector2(0, -230), Vector2(-230, -230), Vector2(0, 0)]
	var centre_avant := dragon.global_position
	var vitesse_avant := Vector3.ZERO
	for but in trajet:
		while Vector2(joueur.global_position.x, joueur.global_position.z).distance_to(but) > 1.0:
			var p := Vector2(joueur.global_position.x, joueur.global_position.z)
			p = p.move_toward(but, VITESSE_JOUEUR * PAS)
			joueur.global_position = Vector3(p.x, 0.0, p.y)
			dragon._process(PAS)
			var d := suiveur.global_position
			garde_min = minf(garde_min, d.y - dragon.sommet_sous(d, dragon.envergure / 2.0))
			altitude_max = maxf(altitude_max, d.y)
			var vitesse := (dragon.global_position - centre_avant) / PAS
			pas_max = maxf(pas_max, (vitesse - vitesse_avant).length() / PAS)
			vitesse_avant = vitesse
			centre_avant = dragon.global_position
			centre_max = maxf(centre_max, Vector2(dragon.global_position.x - p.x,
					dragon.global_position.z - p.y).length())
	_verifier(garde_min >= dragon.garde * 0.5 - 0.01,
			"hauteur libre sur le trajet : au moins %.1f m (altitude max %.1f)" % [garde_min, altitude_max])
	_verifier(centre_max < 12.0, "suit le joueur à 10 m/s : centre à %.1f m au plus" % centre_max)
	_verifier(pas_max < 80.0, "sans à-coups : accélération du centre %.0f m/s² au plus" % pas_max)

	# Un obstacle déclaré dans le groupe fait monter le dragon.
	joueur.global_position = Vector3.ZERO
	_avancer(dragon, 20.0)
	var ile := Node3D.new()
	ile.set_meta("rayon", 60.0)
	ile.set_meta("sommet", 80.0)
	ile.add_to_group(dragon.GROUPE_OBSTACLES)
	monde.add_child(ile)
	_avancer(dragon, 20.0)
	_verifier(suiveur.global_position.y >= 80.0 + dragon.garde - 1.0,
			"passe au-dessus d'un obstacle volant : %.1f m" % suiveur.global_position.y)
	ile.free()

	var debut := Time.get_ticks_usec()
	for i in 3000:
		dragon._process(PAS)
	var cout := (Time.get_ticks_usec() - debut) / 3000.0
	_verifier(cout < 500.0, "coût par image : %.0f µs" % cout)
	debut = Time.get_ticks_usec()
	dragon.relever_obstacles()
	print("     relevé des obstacles (une fois au démarrage) : %d ms"
			% ((Time.get_ticks_usec() - debut) / 1000))

	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _avancer(dragon: Path3D, secondes: float) -> void:
	for i in int(secondes / PAS):
		dragon._process(PAS)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)
