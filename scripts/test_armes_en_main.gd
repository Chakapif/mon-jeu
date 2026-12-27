extends SceneTree
## Dans quel sens les armes sont tenues, d'après leurs sommets et la pose des os :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_en_main.gd

const COUP := "1H_Melee_Attack_Chop"

var _nb := 0
var _echecs := 0
var _scene: Node
var _joueur: CharacterBody3D
var _donnees: Node


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	_donnees = root.get_node("Joueur")
	await _ouvrir("res://scenes/essai.tscn")
	await _tester_hache()
	_scene.free()
	await _ouvrir("res://scenes/main.tscn")
	await _tester_carte_de_jeu()
	_scene.free()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _ouvrir(carte: String) -> void:
	_scene = load(carte).instantiate()
	root.add_child(_scene)
	current_scene = _scene
	await _images(10)
	_joueur = _scene.get_node("Player")
	for ennemi in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED


func _squelette(personnage: Node) -> Skeleton3D:
	return personnage.find_children("*", "Skeleton3D", true, false)[0]


# Place le personnage à l'instant t d'un clip, tout de suite.
func _poser(lecteur: AnimationPlayer, clip: String, t: float) -> void:
	lecteur.stop()
	lecteur.play(clip, 0.0)
	lecteur.seek(t, true)


# Du modèle tenu vers le squelette (z : l'avant du personnage, y : le haut),
# d'après la pose des os et non l'attache, qui suit une image plus tard.
func _repere(piece: Node3D) -> Transform3D:
	var attache := piece.get_parent() as BoneAttachment3D
	var squelette := attache.get_parent() as Skeleton3D
	return squelette.get_bone_global_pose(squelette.find_bone(attache.bone_name)) * piece.transform


func _sommets(piece: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for dessin: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		var place := dessin.transform
		var parent := dessin.get_parent()
		while parent != piece:
			place = (parent as Node3D).transform * place
			parent = parent.get_parent()
		points.append_array(place * dessin.mesh.get_faces())
	return points


# Le tranchant est le côté qui s'écarte le plus du manche (axe y du modèle).
func _tranchant(piece: Node3D) -> Vector3:
	var loin := Vector3.ZERO
	for p in _sommets(piece):
		if Vector2(p.x, p.z).length() > Vector2(loin.x, loin.z).length():
			loin = p
	return (_repere(piece).basis * Vector3(loin.x, 0.0, loin.z)).normalized()


# Le point le plus bas du modèle : 0 est la semelle du personnage.
func _plus_bas(piece: Node3D) -> float:
	var repere := _repere(piece)
	var bas := INF
	for p in _sommets(piece):
		bas = minf(bas, (repere * p).y)
	return bas


func _tester_hache() -> void:
	print("\n-- La hache de combat --")
	_donnees.inventaire.ajouter("hache:rare")
	_donnees.equiper("arme", "hache:rare")
	await _images(3)
	(_joueur.get_node("ArbreAnimation") as AnimationTree).active = false
	var lecteur: AnimationPlayer = _joueur.get_node("AnimationPlayer")
	var hache: Node3D = _squelette(_joueur).get_node("Equipement_arme").get_child(0)
	_poser(lecteur, "vie/Idle_A", 0.5)
	_verifier(_tranchant(hache).y < -0.8, "au repos, le tranchant est en bas %s" % _tranchant(hache))
	_verifier(_plus_bas(hache) > -0.02, "au repos, elle ne s'enfonce pas (%.2f m)" % _plus_bas(hache))
	_poser(lecteur, "vie/" + COUP, 0.6)
	_verifier(_tranchant(hache).y < -0.8, "au coup, aussi %s" % _tranchant(hache))
	# Le coup en diagonale : la lame part devant, dans le sens du mouvement.
	_poser(lecteur, "vie/1H_Melee_Attack_Slice_Diagonal", 0.40)
	var avant := _repere(hache) * Vector3(0.0, 0.6, 0.0)
	var lame := _tranchant(hache)
	_poser(lecteur, "vie/1H_Melee_Attack_Slice_Diagonal", 0.41)
	var sens := (_repere(hache) * Vector3(0.0, 0.6, 0.0) - avant).normalized()
	_verifier(lame.dot(sens) > 0.7, "coup en diagonale : la lame mène (%.2f)" % lame.dot(sens))
	_donnees.desequiper("arme")
	(_joueur.get_node("ArbreAnimation") as AnimationTree).active = true


# La carte du game designer : rien n'y est tourné.
func _tester_carte_de_jeu() -> void:
	print("\n-- Carte de jeu : comme avant --")
	_donnees.inventaire.ajouter("hache")
	_donnees.equiper("arme", "hache")
	await _images(3)
	var hache: Node3D = _squelette(_joueur).get_node("Equipement_arme").get_child(0)
	_verifier(hache.rotation == Vector3.ZERO, "hache : %s" % hache.rotation_degrees)
	_donnees.desequiper("arme")
