extends SceneTree
## =============================================================================
## test_barre_vie_ennemi.gd — Vérifie les barres de vie dans la vraie scène
## =============================================================================
##   godot --headless --path . -s res://scripts/test_barre_vie_ennemi.gd
##
## Sans fenêtre, rien n'est dessiné : ce test contrôle les valeurs, la
## visibilité et la position, PAS l'aspect à l'écran. Code de sortie 1 si échec.

var _ennemis: Array[Node] = []
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des barres de vie ===")
	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	_ennemis.assign(scene.get_node("Ennemis").get_children())
	await process_frame
	_tester_depart()
	_tester_rendu()
	await _tester_hauteur()
	_tester_degats()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _barre(ennemi: Node) -> BarreVieEnnemi:
	return ennemi.get_node("BarreVie")


func _tester_depart() -> void:
	_verifier(_ennemis.size() == 4, "quatre ennemis : %d" % _ennemis.size())
	for e in _ennemis:
		_verifier(_barre(e).is_visible_in_tree() and _barre(e).obtenir_ratio() == 1.0,
			"%s : barre visible=%s, ratio %.3f" % [
			e.name, _barre(e).is_visible_in_tree(), _barre(e).obtenir_ratio()])


func _tester_rendu() -> void:
	var materiaux := {}
	for e in _ennemis:
		materiaux[_barre(e).material_override] = true
	_verifier(materiaux.size() == 4, "un matériau par ennemi : %d" % materiaux.size())

	var barre := _barre(_ennemis[0])
	_verifier(barre.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"aucune ombre portée")
	# La liste est vide si le shader contient une erreur de syntaxe.
	var noms := BarreVieEnnemi.SHADER.get_shader_uniform_list().map(func(u): return u["name"])
	_verifier("ratio" in noms and "couleur_fond" in noms and "couleur_vie" in noms,
		"shader valide, paramètres : %s" % [noms])


## Point le plus haut du modèle dans sa pose actuelle, au-dessus des pieds.
## Le casque est fixé à l'os de la tête : ses sommets suivent l'animation. Les
## autres pièces, plus basses, sont prises dans leur pose d'origine.
func _sommet_modele(ennemi: Node3D) -> float:
	var sommet := -INF
	for piece: MeshInstance3D in ennemi.modele_racine.find_children("*", "MeshInstance3D", true, false):
		for point in piece.mesh.get_faces():
			sommet = maxf(sommet, (piece.global_transform * point).y)
	return sommet - ennemi.global_position.y


func _tester_hauteur() -> void:
	var e: Node3D = _ennemis[0]
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var barre := _barre(e)
	var bas: float = barre.global_position.y - e.global_position.y - barre.epaisseur / 2.0
	var lecteur: AnimationPlayer = e.lecteur
	for nom in [e.anim_repos, e.anim_poursuite, e.anim_attaque, e.anim_touche]:
		lecteur.play("ennemi/" + nom)
		var sommet := -INF
		for i in 13:
			lecteur.seek(lecteur.current_animation_length * i / 12.5, true)
			await process_frame
			sommet = maxf(sommet, _sommet_modele(e))
		_verifier(sommet > 1.7 and bas > sommet,
			"%s : modèle jusqu'à %.2f m, bas de la barre à %.2f m" % [nom, sommet, bas])
	e.process_mode = Node.PROCESS_MODE_INHERIT


## Trois coups d'un tiers : 75, 50, 25 puis 0 PV, et la barre disparaît.
func _tester_degats() -> void:
	var cible := _ennemis[1]
	var perso: Personnage = cible.personnage
	var coup := ceili(perso.obtenir_pv_max() / 3.0)
	print("départ : %d PV, ratio affiché %.3f" % [perso.obtenir_pv(), _barre(cible).obtenir_ratio()])
	for i in 3:
		cible.subir_degats(coup)
		var attendu := float(perso.obtenir_pv()) / perso.obtenir_pv_max()
		var vivant: bool = cible.est_vivant()
		_verifier(is_equal_approx(_barre(cible).obtenir_ratio(), attendu)
			and _barre(cible).visible == vivant,
			"-%d PV : %d / %d, ratio affiché %.3f, barre visible=%s" % [coup, perso.obtenir_pv(),
			perso.obtenir_pv_max(), _barre(cible).obtenir_ratio(), _barre(cible).visible])
		_verifier_autres(cible)
	_verifier(not cible.est_vivant() and not _barre(cible).visible, "mort : barre absente")


func _verifier_autres(cible: Node) -> void:
	var autres := _ennemis.filter(func(e): return e != cible)
	_verifier(autres.all(func(e): return _barre(e).visible and _barre(e).obtenir_ratio() == 1.0),
		"les %d autres barres restent pleines et visibles" % autres.size())
