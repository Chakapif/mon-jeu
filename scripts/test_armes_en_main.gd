extends SceneTree
## Dans quel sens les armes sont tenues, d'après leurs sommets et la pose des os :
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_armes_en_main.gd

const Arbres := preload("res://scripts/arbres.gd")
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
	await _tester_bucheron()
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


func _tester_bucheron() -> void:
	print("\n-- La hache du bûcheron --")
	# Un gros tronc et un petit, abordés de tout près, à mi-distance et de loin.
	for cas in [["Tree_01", 0.45], ["Tree_01", 0.9], ["Tree_01", 1.5], ["Tree_02", 0.45], ["Tree_02", 1.5]]:
		await _tester_coup_de_hache(_scene.get_node("DecorsForest/" + cas[0]), cas[1])


# Un vrai coup, suivi image par image jusqu'à ce que partent les copeaux.
func _tester_coup_de_hache(arbre: StaticBody3D, ecart: float) -> void:
	var nom := "%s à %.2f m" % [arbre.name, ecart]
	var rayon := Arbres.rayon_tronc(arbre)
	_joueur.global_position = arbre.global_position + Vector3(rayon + ecart, 0.3, 0.0)
	_joueur.velocity = Vector3.ZERO
	await _images(40)
	var bucheron: Node = _scene.get_node("Bucheron")
	if not bucheron.couper(arbre):
		_verifier(false, nom + " : la coupe commence")
		return
	var hache: Node3D = _squelette(_joueur).get_node("HacheBucheron").get_child(0)
	var arme := 0.0  # ce que la lame entame quand le coup part, une fois en place
	var en_place := float(bucheron.reglages["duree_placement"])
	var touche := float(bucheron.reglages["delai_impact"])
	var avant := Vector3.ZERO
	var fer := Vector3.ZERO
	while bucheron._coups == 0 and bucheron.coupe_en_cours():
		if bucheron._temps > en_place and bucheron._temps < touche - 0.05:
			arme = maxf(arme, _entame(hache, arbre))
		avant = fer
		fer = _dans_le_monde(hache) * Vector3(0.0, 0.65, 0.0)
		await physics_frame
	_verifier(bucheron._coups == 1, nom + " : son pas ne l'interrompt pas")
	var tranchant := (_squelette(_joueur).global_basis * _tranchant(hache)).normalized()
	var vers := ((arbre.global_position - fer) * Vector3(1.0, 0.0, 1.0)).normalized()
	_verifier(tranchant.dot((fer - avant).normalized()) > 0.8 and tranchant.dot(vers) > 0.5,
		"%s : au coup, la lame mène (%.2f) et regarde le tronc (%.2f)" % [
			nom, tranchant.dot((fer - avant).normalized()), tranchant.dot(vers)])
	var hauteur := fer.y - _joueur.global_position.y
	_verifier(absf(tranchant.y) < 0.3 and hauteur > 0.7 and hauteur < 1.3,
		"%s : coup de côté, à %.2f m de haut" % [nom, hauteur])
	var fond := 0.0
	for i in 20:
		await physics_frame
		fond = maxf(fond, _entame(hache, arbre))
	_verifier(arme <= 0.0 and fond > 0.08 and fond < 0.35,
		"%s : la lame vient du dehors et entre de %.2f m dans le tronc" % [nom, fond])
	bucheron.interrompre()
	await _images(2)


func _dans_le_monde(piece: Node3D) -> Transform3D:
	return _squelette(_joueur).global_transform * _repere(piece)


# De combien la hache entre dans le tronc, un cylindre un peu plus fin que sa
# collision à cette hauteur.
func _entame(hache: Node3D, arbre: StaticBody3D) -> float:
	var monde := _dans_le_monde(hache)
	var axe := Vector2(arbre.global_position.x, arbre.global_position.z)
	var proche := INF
	for p in _sommets(hache):
		var q := monde * p
		proche = minf(proche, axe.distance_to(Vector2(q.x, q.z)))
	return maxf(Arbres.rayon_tronc(arbre) * 0.95 - proche, 0.0)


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
