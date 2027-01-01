extends SceneTree
## =============================================================================
## photographier_pieges.gd — Les trois états d'un piège du labyrinthe, vus de loin
## =============================================================================
##   godot --path . -s res://outils/mondes/photographier_pieges.gd -- <dossier> [sorte:boule] [recul_m:21]
## Le labyrinthe seul, sans la carte ni le combat : un piège posé dans une vraie impasse, et la
## même vue du couloir pour « à armer », « armé » puis « usé » (a_armer.png, arme.png, use.png).
## Il faut un écran (filmer sur le PC, ou l'écran virtuel du serveur).

const TAILLE := Vector2i(1280, 720)
const Piege := preload("res://scripts/mondes/labyrinthe/piege.gd")
const DONNEES := "res://scripts/bdd/data/mondes/labyrinthe/pieges.json"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var recus := OS.get_cmdline_user_args()
	var sorte := recus[1] if recus.size() > 1 else "boule"
	var recul := float(recus[2]) if recus.size() > 2 else 21.0
	var fiche: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/mondes.json"))["labyrinthe"]
	var tout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	root.size = TAILLE
	var monde: Node3D = load(fiche["scene"]).instantiate()
	root.add_child(monde)
	if monde.get("navigation") != null:
		monde.navigation.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 3:
		await process_frame
	var murs: Node3D = monde.murs
	var place := _une_impasse(murs)
	if place.is_empty():
		print("ECHEC aucune impasse suivie de deux cases en ligne")
		quit(1)
		return
	var piege: Piege = (load(tout["sortes"][sorte]["scene"]) as PackedScene).instantiate()
	var cases: Array[int] = [place[0], place[1]]
	piege.poser(monde, null, sorte, tout, _au_sol(monde, murs, place[0]), _au_sol(monde, murs, place[1]), cases)
	piege.set_physics_process(false)  # pas de combat ici : rien ne doit partir
	print("piège « %s » posé : mécanisme case %d, dalle case %d, vu depuis la case %d" % [piege.nom(), place[0], place[1], place[2]])
	var camera := Camera3D.new()
	camera.environment = load(fiche["ambiance"]).duplicate()
	camera.far = 900.0
	camera.fov = 60.0
	monde.add_child(camera)
	camera.make_current()
	# Dans le couloir, à hauteur de la caméra du jeu, du côté opposé au mât.
	camera.look_at_from_position(piege.to_global(Vector3(-1.2, 3.0, recul)), piege.to_global(Vector3(0.8, 5.2, 2.0)))
	DirAccess.make_dir_recursive_absolute(recus[0])
	await _image(recus[0], "a_armer", 6)
	piege._sur_geste_fait()
	await _image(recus[0], "arme", 14)
	piege.finir()
	if piege.get("boule") != null and is_instance_valid(piege.boule):
		piege.boule.queue_free()  # usé, le mécanisme est vide
	await _image(recus[0], "use", 50)
	quit()


func _image(dossier: String, nom: String, attente: int) -> void:
	for i in attente:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := dossier.path_join(nom + ".png")
	root.get_texture().get_image().save_png(chemin)
	print("%s : %.1f s" % [chemin, Time.get_ticks_msec() / 1000.0])


# Une impasse de couloir dont le couloir continue tout droit sur deux cases : on voit le
# piège de loin. Rend [fond, suivante, d'où l'on regarde].
func _une_impasse(murs: Node3D) -> Array[int]:
	for fond in murs.large * murs.long:
		var voisines: Array = murs.voisines(fond, true)
		if voisines.size() != 1 or murs.salle(fond) != "" or fond == murs._pleine:
			continue
		var suivante: int = voisines[0]
		var pas: Vector2 = murs.milieu(suivante) - murs.milieu(fond)
		var ligne: Array[int] = [fond, suivante]
		for k in 2:
			for case: int in murs.voisines(ligne[-1], true):
				if murs.salle(case) == "" and (murs.milieu(case) - murs.milieu(ligne[-1])).is_equal_approx(pas):
					ligne.append(case)
					break
		if ligne.size() == 4 and murs.salle(suivante) == "":
			return [fond, suivante, ligne[3]]
	return []


func _au_sol(monde: Node3D, murs: Node3D, case: int) -> Vector3:
	var milieu: Vector2 = murs.milieu(case)
	return Vector3(milieu.x, monde.hauteur(milieu.x, milieu.y), milieu.y)
