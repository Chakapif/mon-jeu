extends "res://scripts/test_pouvoirs.gd"
## =============================================================================
## test_ennemis_debout.gd — Debout sur place, un ennemi ne cherche plus ni murs ni pentes
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_ennemis_debout.gd
## Sur la carte d'essai, le même combat est joué deux fois : par un témoin qui refait tout à
## chaque pas, comme avant, puis par un ennemi ordinaire (ennemi.gd, « _faire_son_pas »). Au
## même pas, ils doivent être au même endroit et faire la même chose. Sur la carte de jeu et
## sur Jeanzantest, le système est éteint : aucun pas n'est épargné.

const DUREE := 420  # pas de physique

var _temoin: Node3D


func _lancer() -> void:
	OS.add_logger(_oreille)
	physics_frame.connect(_reveiller_le_temoin)
	for carte: String in ["jeu", "essai", "jeanzantest"]:
		print("\n=== %s ===" % Cartes.CARTES[carte]["nom"])
		await _ouvrir_la_carte(carte)
		for id: String in ["squelette_guerrier", "squelette_arbaletrier"]:
			var apres := await _jouer_le_combat(id, false)
			if carte == "essai":
				_comparer(id, await _jouer_le_combat(id, true), apres)
			else:
				_verifier(apres[1] == 0, "%s : le système est éteint, aucun pas épargné (%d)" % [id, apres[1]])
		await _le_sol_disparait()
	_verifier(_oreille.erreurs == 0, "aucune erreur de script (%d)" % _oreille.erreurs)
	_conclure()


func _reveiller_le_temoin() -> void:
	if is_instance_valid(_temoin):
		_temoin._debout_ici = Vector3.INF


func _ouvrir_la_carte(carte: String) -> void:
	_donnees = root.get_node("Joueur")
	var scene: String = Cartes.CARTES[carte]["scene"]
	change_scene_to_file(scene)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == scene:
			break
	await _temps(1.0)
	_joueur = current_scene.get_node("Player")
	_joueur.set_physics_process(false)
	_joueur.get_node("StatsVitales").invincible = true
	for noeud: String in ["BulleEnnemis", "Vagues"]:
		if current_scene.has_node(noeud):
			current_scene.get_node(noeud).process_mode = Node.PROCESS_MODE_DISABLED
	for ennemi in get_nodes_in_group("ennemis"):
		if ennemi.get("donnees") != null and ennemi.donnees.get("famille", "") == "squelette":
			ennemi.free()


func _un_ennemi(id: String, ou: Vector3) -> CharacterBody3D:
	var ennemi: CharacterBody3D = load("res://scenes/ennemi.tscn").instantiate()
	ennemi.id_pnj = id
	ennemi.set_meta("poste_bulle", true)
	ennemi.position = ou
	current_scene.add_child(ennemi)
	# Un squelette vif tire au sort ses bonds et ses pas de côté : deux témoins ne feraient déjà
	# pas la même chose. Ici, ni l'un ni l'autre ; il court alors, donc rien n'est épargné.
	if ennemi._vif != null:
		for attente: String in ["_attente_bond", "_attente_esquive", "_attente_pas"]:
			ennemi._vif.set(attente, INF)
	return ennemi


# Le héros attend, s'éloigne, revient dans lui ; l'ennemi est poussé, puis lâché de haut.
func _jouer_le_combat(id: String, temoin: bool) -> Array:
	var ici := PLAINE + Vector3.UP * 0.1
	_joueur.global_position = ici
	_joueur.velocity = Vector3.ZERO
	# Le combat d'avant a fini le héros là où l'ennemi arrive : que la physique le voie parti,
	# sinon l'ennemi naît dans lui et il est projeté en l'air.
	await _pas(2)
	seed(5)
	var ennemi := _un_ennemi(id, ici + Vector3(0.0, 0.0, 6.0))
	_temoin = ennemi if temoin else null
	var suite := []
	var epargnes := 0
	var dernier := -1
	for n in DUREE:
		seed(5 + n)  # les tirages du reste de la carte ne décalent pas ceux de l'ennemi
		if n >= 150 and n < 190:
			_joueur.global_position += Vector3(0.12, 0.0, 0.0)
		elif n == 270:
			_joueur.global_position = ennemi.global_position
		elif n == 330:
			ennemi.repousser(Vector3.RIGHT, 3.0)
		elif n == 380:
			ennemi.global_position += Vector3.UP * 0.7
		await physics_frame
		suite.append([ennemi.global_position, ennemi.etat, ennemi.is_on_floor()])
		epargnes += int(ennemi._dernier_pas == dernier)
		dernier = ennemi._dernier_pas
	ennemi.free()
	return [suite, epargnes]


func _comparer(id: String, avant: Array, apres: Array) -> void:
	var loin := 0.0
	var autres := 0
	for n in DUREE:
		loin = maxf(loin, avant[0][n][0].distance_to(apres[0][n][0]))
		autres += int(avant[0][n][1] != apres[0][n][1] or avant[0][n][2] != apres[0][n][2])
	_verifier(loin < 0.005 and autres == 0, "%s : même place et même geste à chaque pas (%.1f mm d'écart, %d pas différents)" % [id, loin * 1000.0, autres])
	_verifier(apres[1] - avant[1] > 60, "%s : %d pas épargnés sur %d, %d chez le témoin" % [id, apres[1], DUREE, avant[1]])


# Le plancher où il se bat est retiré : il tombe aussitôt.
func _le_sol_disparait() -> void:
	var ici := PLAINE + Vector3(0.0, 1.0, 1.6)
	_joueur.global_position = PLAINE + Vector3.UP * 1.0
	var plancher := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	forme.shape = BoxShape3D.new()
	forme.shape.size = Vector3(8.0, 0.4, 8.0)
	plancher.add_child(forme)
	plancher.collision_layer = 0xFFFF
	current_scene.add_child(plancher)
	plancher.global_position = ici + Vector3.DOWN * 0.3
	var ennemi := _un_ennemi("squelette_guerrier", ici)
	await _pas(90)
	var haut := ennemi.global_position.y
	_verifier(ennemi.is_on_floor(), "les pieds sur un plancher")
	plancher.free()
	await _pas(ennemi.PAS_SANS_BOUGER + 6)
	_verifier(ennemi.global_position.y < haut - 0.01, "le plancher retiré, il tombe en %d pas" % (ennemi.PAS_SANS_BOUGER + 6))
	ennemi.free()


func _pas(n: int) -> void:
	for i in n:
		await physics_frame
