extends SceneTree
## =============================================================================
## photo_choc_du_siege.gd — L'aube du grand siège, trois vues pour le juge
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_choc_du_siege.gd -- dossier
## Le grand siège seul (banc.gd), repris au moment « charge » : du haut de la tour est du mur, vers
## la pente des cavaliers et la vallée. rangs.jpg : la ligne sur la crête, l'armée tient ses rangs ;
## choc.jpg : une seconde après le choc ; fuite.jpg : huit secondes après, la débandade au loin.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const TAILLE := Vector2i(1600, 900)

var _dossier := "photos"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() > 0:
		_dossier = mots[0]
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai+mondes/grand_siege")
	var banc := Banc.new()
	root.add_child(banc)
	current_scene = banc
	var nuit: Node3D = banc.nuit
	for i in 60 * 3:
		await physics_frame
	nuit.aller_au_moment(PackedStringArray(["charge"]))
	root.get_node("Joueur").personnage.immortel = true
	var oeil := Camera3D.new()
	banc.add_child(oeil)
	oeil.fov = 58.0
	oeil.global_position = Vector3(44.0, 17.0, 2.0)
	oeil.look_at(Vector3(18.0, -4.0, -40.0))
	oeil.make_current()
	var temps := 0.0
	var fait := 0
	var choc := -1.0
	while temps < 90.0 and fait < 3:
		await physics_frame
		temps += 1.0 / 60.0
		if fait == 0 and nuit.charge.commencee and nuit.charge._temps >= 14.0:
			fait += 1
			await _photo(nuit, "rangs", "la ligne sur la crête, l'armée tient ses rangs")
		if choc < 0.0 and nuit.charge.a_choque:
			choc = temps
		if fait == 1 and choc >= 0.0 and temps >= choc + 1.0:
			fait += 1
			await _photo(nuit, "choc", "une seconde après le choc")
		if fait == 2 and choc >= 0.0 and temps >= choc + 8.0:
			fait += 1
			oeil.look_at(Vector3(0.0, -6.0, -90.0))
			await _photo(nuit, "fuite", "huit secondes après le choc, la débandade gagne le fond de la gorge")
	if fait < 3:
		root.get_node("Debug").noter("siege", "photo : il en manque, %d sur 3 (la charge n'est pas venue à temps)" % fait)
	quit(0 if fait == 3 else 1)


func _photo(nuit: Node3D, nom: String, quoi: String) -> void:
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	nuit.noter("photo : %s, %s (%s)" % [chemin, quoi, "ok" if erreur == OK else "erreur %d" % erreur])
