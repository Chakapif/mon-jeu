extends SceneTree
## =============================================================================
## test_pnj.gd — Un PNJ est défini par ses seules données
## =============================================================================
##   godot --headless --path . -s res://scripts/test_pnj.gd
##
## Un monstre et un marchand sont écrits dans un fichier JSON temporaire, au
## format de pnjs.json, puis posés dans le monde avec les scènes existantes.

const FICHIER := "user://pnj_de_test.json"

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests des PNJ ===")
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	fichier.store_string(JSON.stringify([
		{"id": "test_sbire", "nom": "Sbire", "attitude": "hostile", "niveau": 3,
			"modele": "res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Minion.glb",
			"points_de_vie": 30, "degats": 2, "cadence_attaque": 1.0, "delai_impact": 0.4,
			"portee_attaque": 1.4, "distance_detection": 8.0, "vitesse": 4.5, "experience_donnee": 20},
		{"id": "test_marchand", "nom": "Marchand", "attitude": "amical",
			"modele": "res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Mage.glb"},
	]))
	fichier.close()
	Catalogue.ajouter_pnjs(FICHIER)

	var scene: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	var p: Personnage = root.get_node("Joueur").personnage

	var sbire: Node = load("res://scenes/ennemi.tscn").instantiate()
	sbire.id_pnj = "test_sbire"
	scene.get_node("Ennemis").add_child(sbire)
	var modele: Personnage = sbire.personnage
	_verifier(modele.obtenir_nom() == "Sbire" and modele.obtenir_niveau() == 3
		and modele.obtenir_pv_max() == 30 and sbire.degats == 2 and sbire.vitesse == 4.5
		and sbire.cadence_attaque == 1.0 and sbire.portee_attaque == 1.4
		and sbire.distance_detection == 8.0,
		"second monstre : valeurs lues dans les données")
	_verifier(sbire.is_in_group("ennemis") and sbire.is_in_group("pnj")
		and sbire.lecteur.current_animation == "ennemi/" + sbire.anim_repos
		and sbire.lecteur.has_animation("ennemi/1H_Melee_Attack_Chop"),
		"second monstre : ennemi, avec ses animations")
	var avant := p.obtenir_experience()
	sbire.subir_degats(30)
	_verifier(not sbire.est_vivant() and p.obtenir_experience() == avant + 20
		and p.obtenir_niveau() == 1,
		"expérience du PNJ tué : %d -> %d" % [avant, p.obtenir_experience()])

	var marchand: Node = load("res://scenes/pnj.tscn").instantiate()
	marchand.id_pnj = "test_marchand"
	scene.add_child(marchand)
	_verifier(marchand.is_in_group("pnj") and not marchand.is_in_group("ennemis")
		and marchand.personnage.obtenir_nom() == "Marchand"
		and marchand.lecteur.current_animation == "pnj/Idle"
		and marchand.donnees["degats"] == 0 and marchand.donnees["experience_donnee"] == 0,
		"marchand : PNJ sans combat, hors du groupe des ennemis")

	scene.free()
	DirAccess.remove_absolute(FICHIER)
	Catalogue.recharger()
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _verifier(ok: bool, texte: String) -> void:
	print("[OK] " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1
