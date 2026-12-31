extends SceneTree
## =============================================================================
## test_barre_de_solidite.gd — La vie d'une porte ou d'un mur, au survol et sous les coups
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_barre_de_solidite.gd
## Carte d'essai, château cassable : le pointeur sur la grande porte montre sa vie, sa
## solidité, son état et son texte ; sur un mur, la moitié visée. Frappée, la porte garde sa
## barre à l'écran tant que le héros est à moins de quarante mètres. Tout est lu dans la pièce.

const Cartes := preload("res://scripts/cartes.gd")
const BarreDeSolidite := preload("res://scripts/barre_de_solidite.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")

var _echecs := 0
var _lignes: Array[String] = []


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	root.get_node("Debug").ligne_notee.connect(func(ligne: String) -> void: _lignes.append(ligne))
	var chemin: String = Cartes.CARTES["essai"]["scene"]
	change_scene_to_file(chemin)
	for i in 900:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == chemin and current_scene.is_node_ready():
			break
	await _images(30)
	var barre: CanvasLayer = get_first_node_in_group(BarreDeSolidite.NOM)
	_verifier(barre != null and barre.layer < 1, "sous l'interface : une fenêtre ouverte passe devant elle")
	var chateau := get_first_node_in_group("chateau_cassable")
	_verifier(barre != null and chateau != null, "le château cassable pose sa barre")
	if barre == null or chateau == null:
		quit(1)
		return
	var porte: Node3D = chateau.portes["GrandePorte"]
	var heros: CharacterBody3D = get_first_node_in_group("joueur")
	root.get_node("Joueur").personnage.immortel = true

	print("\n-- Au survol --")
	var camera := Camera3D.new()
	current_scene.add_child(camera)
	var milieu: Vector3 = porte.milieu_de_la_vie() - Vector3.UP * porte.ouverture.y * 0.5
	var dehors: Vector3 = porte.global_basis.z.normalized()
	camera.look_at_from_position(milieu + dehors * 7.0 + Vector3.UP * 0.5, milieu)
	camera.make_current()
	if porte.ouverte:
		porte.basculer()
	await _images(90)
	var vue: Dictionary = barre.sous(camera.unproject_position(milieu))
	_verifier(vue.get("piece") == porte, "le pointeur sur la grande porte la trouve (%s)" % vue.get("nom", "rien"))
	var maximum := int(porte.reglages["coups"])
	_verifier(vue.get("vie") == maximum and vue.get("max") == maximum and vue.get("etat") == "intacte",
		"entière : %s/%s, %s" % [vue.get("vie"), vue.get("max"), vue.get("etat")])
	_verifier(str(vue.get("solidite", "")).contains("s"), "sa solidité : %s" % vue.get("solidite"))
	porte.encaisser(1, porte.global_position, -dehors)
	vue = barre.sous(camera.unproject_position(milieu))
	_verifier(vue.get("vie") == maximum - 1 and vue.get("etat") == "abîmée", "un coup : %s/%s, %s, lu dans la porte" % [vue.get("vie"), maximum, vue.get("etat")])

	var sans_porte: Array = chateau.murs.values().filter(func(m: Node3D) -> bool: return m._arche.is_empty())
	var mur: Node3D = sans_porte[0] if not sans_porte.is_empty() else chateau.murs.values()[0]
	var sur_le_mur: Vector3 = mur.milieu(1) + Vector3.UP * 2.0
	var face: Vector3 = mur.pan.global_basis.z.normalized()
	camera.look_at_from_position(sur_le_mur + face * 8.0, sur_le_mur)
	await _images(5)
	vue = barre.sous(camera.unproject_position(sur_le_mur))
	if vue.get("piece") != mur:
		camera.look_at_from_position(sur_le_mur - face * 8.0, sur_le_mur)
		await _images(5)
		vue = barre.sous(camera.unproject_position(sur_le_mur))
	_verifier(vue.get("piece") == mur and vue.get("nom") == "le mur" and vue.get("etat") == "intacte",
		"le pointeur sur un mur : %s, %s" % [vue.get("nom", "rien"), vue.get("etat", "")])

	var tour: Vector3 = mur.pan.to_global(Vector3(0.0, 3.0, 0.0))
	for sens: float in [1.0, -1.0]:
		camera.look_at_from_position(tour + face * 10.0 * sens + Vector3.UP, tour)
		await _images(5)
		vue = barre.sous(camera.unproject_position(tour))
		if vue.get("piece") == mur:
			break
	var solide := int(Catalogue.reglages_murs()["tour"]["coups"])
	_verifier(vue.get("nom") == "la tour" and vue.get("max") == solide, "le pointeur sur la tour : %s, %s/%s" % [vue.get("nom", "rien"), vue.get("vie"), vue.get("max")])
	while not mur._est_tombee(1):
		mur.encaisser(1, mur.milieu(1) + Vector3.UP, -face)
	var reste: Vector3 = mur.pan.to_global(Vector3(mur._milieu_de(MurCassable.DEDANS), 1.0, 0.0))
	var fiche: Dictionary = mur.solidite(reste)
	_verifier(fiche.get("nom") == "un reste de mur" and fiche.get("vie", 0) > 0, "la brèche faite, un reste de mur a sa vie : %s, %s/%s" % [fiche.get("nom", "rien"), fiche.get("vie"), fiche.get("max")])
	_verifier(mur.solidite(mur.milieu(1) + Vector3.UP).get("nom", "") != "le mur" or mur.solidite(mur.milieu(1) + Vector3.UP).get("vie") == 0,
		"dans la brèche, plus de mur à montrer")
	mur.reparer()

	print("\n-- Sous les coups --")
	camera.look_at_from_position(Vector3(0, 80, 0.1), Vector3.ZERO)  # le pointeur ne vise plus rien
	heros.global_position = porte.global_position + dehors * -15.0
	heros.velocity = Vector3.ZERO
	await _images(10)
	porte.encaisser(1, porte.global_position, -dehors)
	await _images(10)
	var cadre: Control = barre._cadre
	_verifier(cadre.visible and barre._titre.text.contains(String(porte.reglages["nom"])) and barre._titre.text.contains("abîmée"),
		"frappée, le héros à 15 m : la barre est là (%s)" % barre._titre.text)
	_verifier(_lignes.any(func(l: String) -> bool: return "frappée" in l and String(porte.reglages["nom"]) in l), "au journal")
	heros.global_position = porte.global_position + dehors * -60.0
	porte.encaisser(0, porte.global_position, -dehors)
	await _images(10)
	_verifier(not cadre.visible or not barre._titre.text.contains(String(porte.reglages["nom"])), "à 60 m, elle s'efface")
	heros.global_position = porte.global_position + dehors * -15.0
	while not porte.est_perce():
		porte.encaisser(1, porte.global_position, -dehors)
	await _images(5)
	var fin: Dictionary = porte.solidite(porte.global_position)
	_verifier(fin["vie"] == 0 and fin["etat"] == "éventrée", "enfoncée : %d, %s" % [fin["vie"], fin["etat"]])
	porte.reparer()
	await _images(5)
	_verifier(porte.solidite(porte.global_position)["etat"] == "intacte", "réparée : intacte")
	print("\n=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)


func _images(n: int) -> void:
	for i in n:
		await physics_frame


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	if not condition:
		_echecs += 1
