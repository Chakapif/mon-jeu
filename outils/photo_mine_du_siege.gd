extends SceneTree
## =============================================================================
## photo_mine_du_siege.gd — Les porteurs de la mine, trois images pour le juge
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_mine_du_siege.gd -- dossier
## Le grand siège seul (banc.gd), depuis le moment « mine » : du rempart, les porteurs qui courent
## avec leur tonneau et un autre abattu, sa charge par terre (porteurs.jpg) ; du dehors, le pied du
## pan, les charges posées et le mur fendu (pied.jpg) ; de la cour, la face intérieure fendue
## (cour.jpg). Sans échelles ni bélier, pour ne voir qu'eux. Ce qui se passe est au journal.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Mission := preload("res://scripts/mission.gd")
const TAILLE := Vector2i(1920, 1017)

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	root.add_child(banc)
	current_scene = banc
	var nuit: Node3D = banc.nuit
	for i in 60 * 120:
		await physics_frame
		if Navigation.pour(nuit).est_prete():
			break
	nuit.reglages["suite"]["mine"]["porteurs"]["lachee"]["saute_part"] = 0.0  # la charge lâchée reste à voir
	nuit.aller_au_moment(PackedStringArray(["mine"]))
	nuit.reglages["debout_max"] = 0
	root.get_node("Joueur").personnage.immortel = true
	var mine: Node3D = nuit.suite.mine
	# L'image est lente sur le serveur (quelques secondes chacune) : la scène est posée, pas attendue.
	await _image()
	for i in 3:
		mine._sortir_un_porteur()
	var parts := [0.3, 0.5, 0.68]
	for i in mine._courent.size():
		mine._courent[i]["t"] = parts[i]
	await _image()
	Mission.blesser(mine.porteurs()[1], 100000000, "photo", "une flèche")  # sa charge tombe, mèche allumée
	await _image()
	banc.heros.global_position = Vector3(-13.5, 9.1, -0.6)
	banc.heros.rotation.y = 0.0  # tourné vers le dehors
	var oeil := Camera3D.new()
	banc.add_child(oeil)
	oeil.fov = 60.0
	oeil.global_position = Vector3(-11.0, 12.8, -0.9)  # au-dessus du parapet : le pied du mur se voit
	oeil.look_at(Vector3(-11.0, -2.5, -19.0))
	oeil.make_current()
	await _photo("porteurs")
	# Plus tard : les charges posées, le pan fendu. Le temps passe vite, le temps que tout se pose.
	nuit.heure += 95.0
	Engine.time_scale = 30.0
	for i in 4:
		await _image()
	Engine.time_scale = 1.0
	print("photo : %d charge(s) posée(s), %d fissure(s)" % [mine.charges, mine._fissures.filter(func(f: Decal) -> bool: return f.visible).size()])
	oeil.global_position = Vector3(-4.0, nuit.hauteur(-4.0, -15.0) + 1.7, -15.0)
	oeil.look_at(Vector3(-12.0, 1.5, -2.4))
	await _photo("pied")
	oeil.global_position = Vector3(-7.5, 1.8, 13.0)
	oeil.look_at(Vector3(-12.0, 4.0, 2.2))
	await _photo("cour")
	quit(0)


func _image() -> void:
	await physics_frame
	root.get_node("Joueur").personnage.restaurer_tout()


func _photo(nom: String) -> void:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	root.get_node("Debug").noter("siege", "photo : %s (%s)" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
