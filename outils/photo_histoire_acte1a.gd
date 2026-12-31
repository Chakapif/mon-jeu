extends SceneTree
## =============================================================================
## photo_histoire_acte1a.gd — Les quêtes 1 à 3 en images, sur la carte d'essai
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_histoire_acte1a.gd -- dossier
## Trois vues, la scène la plus forte de chaque quête :
##   1-maelle    la route, Maëlle au bord du chemin ;
##   2-mur       le mur des noms dans la cour, un héros tombé et le tien gravés ;
##   3-enfant    le village vide : les tables mises, la trappe ouverte, l'enfant dessous.
## Plus 4-porte (une porte griffée, de près) et 5-forge (l'enfant ramené, près d'Isaure) ;
## l'enfant debout : 8 de près, 9 à distance de jeu, 10 à côté du héros ; 11 l'enfant qui marche.
## N'écrit que ces images, et une ligne par image.

const Acte := preload("res://scripts/histoire/acte1a/acte1a.gd")
const Compte := preload("res://scripts/histoire/histoire_du_compte.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1920, 1017)
const DESSINEES := 4

var _dossier := "photos"
var _scene: Node
var _joueur: CharacterBody3D
var _acte: Node
var _camera: Camera3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_scene = current_scene
	_joueur = _scene.get_node("Player")
	await _attendre(3.0)
	for e in get_nodes_in_group("ennemis"):
		e.queue_free()
	var p: Personnage = root.get_node("Joueur").personnage
	p.immortel = true
	_joueur.get_node("CombatJoueur").intouchable = true
	_acte = Acte.ici(_scene)
	if _acte == null:
		print("pas d'acte 1 sur la carte")
		quit(1)
		return
	_cacher_l_interface()
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_scene.add_child(_camera)
	_camera.current = true

	# 1. Maëlle au bord du chemin.
	var maelle: Node3D = _scene.get_node("Pnjs/Maelle")
	_joueur.global_position = maelle.global_position + maelle.global_basis.z * 4.0 + Vector3(1.5, 0.3, 0)
	await _attendre(0.5)
	_viser(maelle.global_position + maelle.global_basis.z * 3.2 + Vector3(-1.2, 1.5, 0.8), maelle.global_position + Vector3.UP * 1.1)
	await _prendre("1-maelle")

	# 2. Le mur des noms : un héros tombé, puis le tien, gravé par Roland.
	Compte.graver(root.get_node("Sauvegarde").compte, "Le Veilleur")
	root.get_node("Joueur").histoire.noter("fait:nom_grave")
	await _attendre(3.0)
	var mur: Node3D = _acte.mur
	var face := mur.global_basis.z
	_joueur.global_position = mur.global_position + face * 3.5 + mur.global_basis.x * 1.5 + Vector3.UP * 0.3
	await _attendre(3.0)  # le nom se grave lettre à lettre
	_viser(mur.global_position + face * 4.2 + Vector3.UP * 1.7 - mur.global_basis.x * 0.8, mur.global_position + Vector3.UP * 1.1)
	await _prendre("2-mur")

	# 3. Le village vide, la trappe ouverte.
	root.get_node("Histoire").deroulement.preparer(3)  # les tables et la trappe ne sont là que pendant la quête 3
	await _attendre(2.0)
	var village: Node3D = _acte.village
	var trappe: Node3D = village.trappe
	trappe.rotation.z = deg_to_rad(104.0)
	village.enfant.global_position = village.plancher.to_global(Vector3(0.0, float(village.reglages["plancher"]["haut_m"]) - 0.78, 0.2))
	village.enfant.visible = true
	var devant: Vector3 = village.plancher.global_basis.z
	_joueur.global_position = trappe.global_position + devant * 2.0 + Vector3.UP * 0.3
	await _attendre(0.5)
	village.enfant.look_at(Vector3(_joueur.global_position.x, village.enfant.global_position.y, _joueur.global_position.z))
	_viser(trappe.global_position + devant * 2.4 + Vector3.UP * 1.6 + village.plancher.global_basis.x * 0.6, trappe.global_position + Vector3(0, 0.3, 0))
	await _prendre("3-enfant")

	# 4. Une porte griffée, de près.
	var porte: Node3D = village.portes[0]
	_viser(porte.global_position + Vector3.UP * 1.8 + porte.global_basis.x * 0.6 + porte.global_basis.z * 0.6, porte.global_position + Vector3(0, 0.1, 0) - porte.global_basis.z * 0.9)
	await _prendre("4-porte")

	# 5. Les tables mises, de loin, dans le village.
	var table: Node3D = village.tables[0]
	_viser(table.global_position + table.global_basis.z * 3.0 + table.global_basis.x * 2.0 + Vector3.UP * 1.8, table.global_position + Vector3.UP * 0.7)
	await _prendre("5-tables")

	# 8 à 10. L'enfant debout : de près, à distance de jeu, à côté du héros.
	var ici: Vector3 = village.to_global(Vector3(1.5, 0, 14))
	ici.y = village._sol_monde(ici, 3.0)
	village.enfant.global_position = ici
	village.enfant.visible = true
	_joueur.global_position = ici + village.global_basis.x * 1.2 + Vector3.UP * 0.3
	await _attendre(1.0)
	var de_face: Vector3 = village.global_basis.z
	village.enfant.look_at(ici + de_face * 5.0)  # son modèle est tourné d'un demi-tour (village_vide.gd) : comme en jeu
	_viser(ici + de_face * 1.9 + Vector3.UP * 1.1, ici + Vector3.UP * 0.9)
	await _prendre("8-enfant-de-pres")
	_viser(ici + de_face * 7.0 + village.global_basis.x * 1.5 + Vector3.UP * 3.2, ici + Vector3.UP * 0.8)
	await _prendre("9-enfant-a-distance-de-jeu")
	_viser(ici + de_face * 3.6 + village.global_basis.x * 0.6 + Vector3.UP * 1.4, ici + village.global_basis.x * 0.6 + Vector3.UP * 0.9)
	await _prendre("10-enfant-a-cote-du-heros")
	# 11. L'enfant qui marche, de trois quarts : le geste « marche », pied en avant.
	var lecteur: AnimationPlayer = village._lecteur
	var marche := str(village.reglages["enfant"].get("gestes", {}).get("marche", "marche"))
	if lecteur != null and lecteur.has_animation(marche):
		lecteur.play(marche)
		lecteur.seek(lecteur.current_animation_length * 0.25, true)
		lecteur.pause()
	print("11 : geste « %s » %s" % [marche, "posé" if lecteur != null and lecteur.has_animation(marche) else "absent"])
	_joueur.global_position = ici + village.global_basis.x * 6.0 + Vector3.UP * 0.3
	await _attendre(0.3)
	_viser(ici + de_face * 2.4 + village.global_basis.x * 1.4 + Vector3.UP * 1.0, ici + Vector3.UP * 0.7)
	await _prendre("11-enfant-qui-marche")
	quit()


func _viser(de: Vector3, vers: Vector3) -> void:
	_camera.look_at_from_position(de, vers)


func _cacher_l_interface() -> void:
	for calque: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		calque.visible = false


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	RenderingServer.render_loop_enabled = false
