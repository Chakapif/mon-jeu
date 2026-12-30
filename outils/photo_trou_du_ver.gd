extends SceneTree
## =============================================================================
## photo_trou_du_ver.gd — Les trous du Ver, vus de près, de biais et du bord
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_trou_du_ver.gd -- planche.jpg
## Trois vues côte à côte d'un trou ouvert sur la plateforme de la terre : d'aplomb, de
## biais au ras du sable, et le héros au bord, caméra derrière lui. Aucun vide ne doit
## se voir au travers.

const SCENE := "res://scenes/boss_final/terre/plateforme.tscn"
const LIEU := Vector3(0.0, 600.0, 0.0)
const CASE := Vector2i(480, 360)
## [d'où par rapport au trou, où regarder]
const VUES := [[Vector3(0.6, 5.5, 0.6), Vector3(0.0, -2.0, 0.0)], [Vector3(6.5, 0.9, 0.0), Vector3(0.0, -1.0, 0.0)],
	[Vector3(-5.4, 2.4, 0.0), Vector3(0.0, -1.5, 0.0)]]

var _oeil := Camera3D.new()


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	root.size = CASE * 2
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	var monde := Node3D.new()
	root.add_child(monde)
	var joueur: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
	monde.add_child(joueur)
	joueur.get_node("StatsVitales").invincible = true
	var plateforme: Node3D = load(SCENE).instantiate()
	plateforme.position = LIEU
	monde.add_child(plateforme)
	joueur.global_position = plateforme.arrivee().origin
	joueur.reset_physics_interpolation()
	await _images(3)
	plateforme.demarrer([joueur], ["air", "eau", "feu"])
	await _images(30)
	var sol: Node3D = plateforme.phase
	sol.arreter()
	var centre: Vector3 = sol._au_sol(joueur.global_position + Vector3(0.0, 0.0, -6.0))
	sol._creuser(centre)
	await _images(60)
	# Le héros au bord, de l'autre côté de l'appareil.
	joueur.global_position = centre + Vector3(-3.0, 0.1, 0.0)
	joueur.velocity = Vector3.ZERO
	joueur.reset_physics_interpolation()
	for toile in root.find_children("*", "CanvasLayer", true, false):
		toile.visible = false
	_oeil.fov = 60.0
	monde.add_child(_oeil)
	var planche := Image.create(CASE.x * VUES.size(), CASE.y, false, Image.FORMAT_RGB8)
	for rang in VUES.size():
		_oeil.make_current()
		_oeil.look_at_from_position(centre + VUES[rang][0], centre + VUES[rang][1])
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(CASE.x, CASE.y, Image.INTERPOLATE_LANCZOS)
		planche.blit_rect(image, Rect2i(Vector2i.ZERO, CASE), Vector2i(CASE.x * rang, 0))
	planche.save_jpg(mots[0] if not mots.is_empty() else "trou_du_ver.jpg", 0.85)
	print("planche : ", planche.get_size())
	quit()


func _images(n: int) -> void:
	for i in n:
		await physics_frame
