extends SceneTree
## =============================================================================
## photo_fosse_du_siege.gd — Devant la tour de la porte du grand siège, deux vues pour le juge
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_fosse_du_siege.gd -- dossier [prefixe]
## Le grand siège seul (banc.gd), pendant l'attente : du haut du mur, au-dessus de la tour est
## de la porte, on regarde où le héros tombait (<prefixe>mur.jpg) ; puis depuis ce creux, vers la
## chaussée et la tour (<prefixe>creux.jpg). Une lumière blanche éclaire le sol, la nuit le cache.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const TAILLE := Vector2i(1600, 900)
const CREUX := Vector2(19.3, -5.4)

var _dossier := "photos"
var _prefixe := ""


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() > 0:
		_dossier = mots[0]
	if mots.size() > 1:
		_prefixe = mots[1]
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
	var sol: float = nuit.hauteur(CREUX.x, CREUX.y)
	banc.heros.global_position = Vector3(19.2, nuit.hauteur(19.2, -6.8) + 0.05, -6.8)
	var lampe := OmniLight3D.new()
	lampe.omni_range = 30.0
	lampe.light_energy = 4.0
	banc.add_child(lampe)
	lampe.global_position = Vector3(16.0, 8.0, -12.0)
	var oeil := Camera3D.new()
	banc.add_child(oeil)
	oeil.fov = 62.0
	oeil.global_position = Vector3(24.5, 11.0, 0.4)
	oeil.look_at(Vector3(16.0, sol, -9.0))
	oeil.make_current()
	await _photo("mur", "du haut du mur, au-dessus de la poterne, vers la tour de la porte ; le sol en (%.1f, %.1f) est à %.2f m" % [CREUX.x, CREUX.y, sol])
	oeil.global_position = Vector3(19.6, nuit.hauteur(19.6, -3.4) + 1.6, -3.4)
	oeil.look_at(Vector3(10.0, sol + 0.6, -14.0))
	await _photo("creux", "depuis le creux, vers la chaussée")
	quit(0)


func _photo(nom: String, quoi: String) -> void:
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(_prefixe + nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	root.get_node("Debug").noter("siege", "photo : %s, %s (%s)" % [chemin, quoi, "ok" if erreur == OK else "erreur %d" % erreur])
