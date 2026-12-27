extends SceneTree
## =============================================================================
## test_dragon_vol.gd — Sur la VRAIE carte d'essai, le dragon vole
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_dragon_vol.gd
##
## Rien n'est avancé à la main : la carte tourne comme en jeu.

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Le dragon vole sur la carte d'essai ===")
	var monde: Node3D = load("res://scenes/essai.tscn").instantiate()
	root.add_child(monde)
	var joueur: Node3D = monde.get_node("Player")
	var dragon: Path3D = monde.find_child("DragonVolant", true, false)
	_verifier(dragon != null, "le dragon est sur la carte d'essai")
	await _secondes(1.0)
	# Hors évènement, la carte d'essai le garde en coulisses : on le fait entrer.
	dragon.process_mode = Node.PROCESS_MODE_INHERIT
	dragon.remove_from_group("en_coulisses")
	var suiveur: PathFollow3D = dragon.find_children("*", "PathFollow3D", false, false)[0]
	var lecteur: AnimationPlayer = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	var avancee := suiveur.progress_ratio
	var aile := lecteur.current_animation_position
	await _secondes(1.0)
	_verifier(suiveur.progress_ratio != avancee, "il avance sur son cercle")
	_verifier(lecteur.is_playing() and lecteur.current_animation_position != aile,
			"les ailes battent")
	await _secondes(8.0)
	var haut := suiveur.global_position.y - joueur.global_position.y
	_verifier(haut >= 25.0, "à %.1f m au-dessus du joueur après 10 s" % haut)

	await _ailes(dragon, lecteur)

	# Le joueur va devant le château : le cercle le suit et passe par-dessus.
	joueur.global_position = Vector3(60.0, 1.0, -10.0)
	var au_dessus := 0.0
	var trop_bas := 0
	for i in 160:
		await _secondes(0.25)
		var p := suiveur.global_position
		if p.x > 51.0 and p.x < 129.0 and absf(p.z) < 39.0:
			au_dessus = maxf(au_dessus, p.y)
			if p.y < dragon.sommet_sous(p, 0.0):
				trop_bas += 1
	var ecart := Vector2(dragon.global_position.x - joueur.global_position.x,
			dragon.global_position.z - joueur.global_position.z).length()
	_verifier(ecart < 3.0, "le cercle a suivi le joueur (à %.1f m)" % ecart)
	var chateau := 0.0
	for x in range(55, 126, 10):
		for z in range(-35, 36, 10):
			chateau = maxf(chateau, dragon.sommet_sous(Vector3(x, 0, z), 0.0))
	_verifier(chateau > 8.0, "il connaît la hauteur du château (%.1f m)" % chateau)
	_verifier(au_dessus > 0.0 and trop_bas == 0,
			"il passe au-dessus du château sans le toucher (à %.1f m)" % au_dessus)
	print("=== %d vérifications, %d échec(s) ===" % [_nb_tests, _nb_echecs])
	quit(1 if _nb_echecs > 0 else 0)


# Sur 60 s : l'os le plus loin sur le côté (le bout d'une aile) par rapport au corps.
func _ailes(dragon: Path3D, lecteur: AnimationPlayer) -> void:
	var os: Skeleton3D = dragon.find_children("*", "Skeleton3D", true, false)[0]
	var bout := 0
	for i in os.get_bone_count():
		if absf(os.get_bone_global_rest(i).origin.x) > absf(os.get_bone_global_rest(bout).origin.x):
			bout = i
	var suiveur: Node3D = dragon.find_children("*", "PathFollow3D", false, false)[0]
	var vitesses := PackedFloat32Array()
	var clips := {}
	var avant := Vector3.INF
	for i in 60 * 60:
		await physics_frame
		await process_frame
		var ici := suiveur.to_local(os.to_global(os.get_bone_global_pose(bout).origin))
		if avant.is_finite():
			vitesses.append(ici.distance_to(avant) * 60.0)
		avant = ici
		clips[lecteur.current_animation] = true
	var rapide := 0.0
	for v in vitesses:
		rapide = maxf(rapide, v)
	var lent := 0
	var plus_long := 0
	for v in vitesses:
		lent = lent + 1 if v < rapide * 0.25 else 0
		plus_long = maxi(plus_long, lent)
	print("     bout d'aile : %.1f m/s au plus ; presque immobile %.2f s d'affilée au plus"
			% [rapide, plus_long / 60.0])
	_verifier(clips.size() == 1 and clips.has("vol"), "60 s sans quitter le battement %s" % [clips.keys()])
	_verifier(plus_long / 60.0 < 0.5, "les ailes ne s'arrêtent jamais")


func _secondes(duree: float) -> void:
	for i in int(round(duree * 60.0)):
		await physics_frame


func _verifier(condition: bool, libelle: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("%s %s" % ["OK   " if condition else "ÉCHEC", libelle])
