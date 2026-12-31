extends SceneTree
## =============================================================================
## photo_chaudron_du_siege.gd — Le chaudron du rempart, de nuit, pour le juge
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_chaudron_du_siege.gd -- dossier
## Le grand siège seul (banc.gd), pendant l'attente, la nuit. vide.jpg : de près et d'en haut, la
## marmite vide, son dedans et son fond ; pres.jpg : pleine, l'huile et sa fumée ; loin.jpg : sur
## le chemin de ronde, de loin ; verse.jpg : elle bascule vers le dehors.

const Banc := preload("res://scripts/grand_siege/banc.gd")
const TAILLE := Vector2i(1600, 900)

var _dossier := "photos"
var _oeil: Camera3D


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
	root.get_node("Joueur").personnage.immortel = true
	for i in 60 * 3:
		await physics_frame
	var prep: Node3D = nuit.preparatifs
	var chaudron: Node3D = prep._chaudron
	var ici := chaudron.global_position
	_oeil = Camera3D.new()
	banc.add_child(_oeil)
	_oeil.fov = 50.0
	_oeil.make_current()
	var faites := 0
	faites += await _photo(nuit, "vide", "la marmite vide, de près et d'en haut : son dedans, son fond",
		ici + Vector3(0.9, 2.3, 1.3), ici + Vector3(0, 0.55, 0))
	prep.faits.append("huile")
	prep._remplir_le_chaudron()
	for i in 60 * 2:
		await physics_frame
	faites += await _photo(nuit, "pres", "pleine : l'huile au bord, qui fume",
		ici + Vector3(1.6, 1.7, 2.0), ici + Vector3(0, 0.8, 0))
	faites += await _photo(nuit, "loin", "de loin, sur le chemin de ronde, la nuit",
		ici + Vector3(9.0, 3.2, 4.5), ici + Vector3(0, 0.9, 0))
	var verse := prep.create_tween()
	verse.tween_property(prep._bascule, "rotation:x", deg_to_rad(-38.0), 0.4)
	for i in 30:
		await physics_frame
	faites += await _photo(nuit, "verse", "elle bascule vers le dehors pour verser",
		ici + Vector3(2.6, 1.6, 0.4), ici + Vector3(0, 0.8, -0.3))
	quit(0 if faites == 4 else 1)


func _photo(nuit: Node3D, nom: String, quoi: String, ou: Vector3, vers: Vector3) -> int:
	_oeil.global_position = ou
	_oeil.look_at(vers)
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.9)
	print("%s : %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur])
	nuit.noter("photo : %s, %s (%s)" % [chemin, quoi, "ok" if erreur == OK else "erreur %d" % erreur])
	return 1 if erreur == OK else 0
