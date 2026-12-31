extends SceneTree
## =============================================================================
## test_bouclier_camera.gd — Dos à un mur, le bouclier du héros ne bouche pas l'écran
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_bouclier_camera.gd
## Sur la vraie carte d'essai, un héros avec l'écu, posé contre le mur de la porte de gauche (seule chose
## fabriquée). La vraie caméra tourne d'un tour : jamais le bouclier dessiné tout contre elle, entre elle et lui. Puis au
## large, la caméra à sa distance : le bouclier se voit. Code 1 si échec.

const Cartes := preload("res://scripts/cartes.gd")
const PRES_M := 0.9

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(ok: bool, texte: String) -> void:
	print("[OK]    " if ok else "[ECHEC] ", texte)
	if not ok:
		_echecs += 1


func _images(n: int) -> void:
	for i in n:
		await physics_frame


# [combien de vues bouchées, combien où il est caché, combien de vues]
func _un_tour(heros: CharacterBody3D) -> Array:
	var bouchees := 0
	var caches := 0
	var vues := 0
	for hauteur: float in [0.05, -0.25]:
		for k in 24:
			heros.camera_rig.global_rotation.y = TAU * k / 24.0
			heros.camera_rig.pitch_pivot.rotation.x = hauteur
			await _images(20)
			await process_frame
			vues += 1
			var attache := heros.get_node("Knight").find_child("Equipement_bouclier", true, false) as Node3D
			if attache == null:
				continue
			if not attache.visible:
				caches += 1
				continue
			var oeil := root.get_camera_3d().global_position
			var poitrine := heros.global_position + Vector3.UP * 1.2
			for maille: MeshInstance3D in attache.find_children("*", "MeshInstance3D", true, false):
				var boite := maille.global_transform * maille.get_aabb()
				if (oeil.clamp(boite.position, boite.end) - oeil).length() < PRES_M and boite.intersects_segment(oeil, poitrine) != null:
					bouchees += 1
					break
	return [bouchees, caches, vues]


func _lancer() -> void:
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	await _images(120)
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	var joueur := root.get_node("Joueur")
	joueur.personnage.immortel = true
	heros.get_node("CombatJoueur").intouchable = true
	for ennemi: Node in get_nodes_in_group("ennemis"):
		ennemi.process_mode = Node.PROCESS_MODE_DISABLED
	joueur.inventaire.ajouter("ecu:epique")
	joueur.equiper("bouclier", "ecu:epique")
	await _images(10)
	_verifier(heros.get_node("Knight").find_child("Equipement_bouclier", true, false) != null, "le héros porte l'écu")
	var porte: Node3D = get_first_node_in_group("chateau_cassable").portes.values().filter(func(p: Node3D) -> bool: return p.name == "PorteGauche")[0]
	var total := [0, 0, 0]
	for face in 4:  # contre le mur, du côté de la cour : tourné des quatre côtés, le bouclier passe devant elle
		heros.global_position = porte.global_position - porte.global_basis.z.normalized() * 1.8 + porte.global_basis.x.normalized() * 4.5 + Vector3.UP * 0.3
		heros.velocity = Vector3.ZERO
		heros.tourner(angle_difference(heros.cap, TAU * face / 4.0))
		await _images(30)
		var un := await _un_tour(heros)
		for i in 3:
			total[i] += un[i]
	_verifier(total[0] == 0, "contre le mur : %d vue(s) bouchée(s) par le bouclier sur %d, caché dans %d" % [total[0], total[2], total[1]])
	_verifier(total[1] > 0, "l'essai voit bien le cas : il a dû être caché")
	heros.global_position = Vector3(0.0, 0.5, 60.0)
	await _images(40)
	var large := await _un_tour(heros)
	_verifier(large[1] == 0 and large[0] == 0, "au large, il se voit toujours : caché dans %d vue(s) sur %d" % [large[1], large[2]])
	print("=== %d échec(s) ===" % _echecs)
	quit(1 if _echecs > 0 else 0)
