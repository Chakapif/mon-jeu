extends SceneTree
## =============================================================================
## photo_quetes_en_chemin.gd — Les choses prises en chemin, quêtes 1 à 5, comme à l'écran
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://outils/photo_quetes_en_chemin.gd -- dossier [quete/etape …]
## Pour chaque étape : l'histoire y est, le héros devant, l'interface du jeu avec l'objectif.
## Sans étape nommée : toutes. N'écrit que ces images, et une ligne par image.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const CARTE := "res://scenes/essai.tscn"
const TAILLE := Vector2i(1600, 900)
## quête/étape -> où est le héros, ce qu'il regarde (y au-dessus du sol).
const VUES := {
	"1/souffle": [Vector3(9, 0, 112), Vector3(16, 1.0, 107)],
	"1/loup": [Vector3(31, 0, 49), Vector3(25, 0.5, 40)],
	"2/bombes": [Vector3(68.5, 0, -8.5), Vector3(65, 1.2, -6)],
	"2/point": [Vector3(68.5, 0, -8.5), Vector3(65, 1.2, -6)],
	"2/os_des_morts": [Vector3(56, 0, -10), Vector3(62, 1.0, -10)],
	"2/coffre": [Vector3(107.5, 1.0, -4.6), Vector3(110, 1.6, -4.6)],
	"3/sac": [Vector3(68.5, 0, -8.5), Vector3(65, 1.2, -6)],
	"3/halte": [Vector3(110.9, 2.1, 52.8), Vector3(110.9, 3.2, 55.6)],
	"4/canon": [Vector3(70.4, 18.6, 13.2), Vector3(68.7, 19.4, 11.4)],
	"5/retour": [Vector3(-10, 0, 34), Vector3(0, 1.0, 26)],
}

var _dossier := "photos"
var _heros: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := Array(OS.get_cmdline_user_args())
	if not mots.is_empty():
		_dossier = mots.pop_front()
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	_heros = current_scene.get_node("Player")
	await _attendre(3.0)
	root.get_node("Joueur").personnage.immortel = true
	_heros.get_node("CombatJoueur").intouchable = true
	for cle: String in VUES:
		if mots.is_empty() or cle in mots:
			await _photographier(cle)
	quit()


func _photographier(cle: String) -> void:
	var d = root.get_node("Histoire").deroulement
	d.preparer(int(cle.get_slice("/", 0)))
	for garde in 12:
		if str(d.etape_en_cours().get("id", "")) == cle.get_slice("/", 1):
			break
		if d.etape_en_cours().get("type", "") == "choisir":
			d.choisir(str(d.etape_en_cours()["options"][0]["id"]))
		else:
			d.finir_etape()
	var de: Vector3 = VUES[cle][0]
	var vers: Vector3 = VUES[cle][1]
	if de.y < 0.5:  # au sol
		var sol: Variant = PlaceDeCombat.terrain(current_scene, Vector3(de.x, 60.0, de.z))
		var bas := float(sol) if sol != null else 0.0
		de.y = bas + 0.2
		vers.y += bas
	_heros.global_position = de
	_heros.velocity = Vector3.ZERO
	var cap := atan2(vers.x - de.x, vers.z - de.z)
	_heros.cap = cap
	_heros.camera_rig.rotation.y = cap + PI
	_heros.camera_rig.pitch_pivot.rotation.x = deg_to_rad(-14.0)
	_heros.reset_physics_interpolation()
	if cle == "5/retour":
		await _attendre_que(func() -> bool: return "gobelin" in str(d.etape_en_cours().get("journal", "")), 25.0)
		await _attendre(0.5)
	else:
		await _attendre(4.5)  # le titre est parti, les phrases du début passent
	await _prendre(cle.replace("/", "-"))


func _attendre(s: float) -> void:
	for i in roundi(s * 60.0):
		await physics_frame


func _attendre_que(quoi: Callable, s: float) -> void:
	for i in roundi(s * 60.0):
		if quoi.call():
			return
		await physics_frame


func _prendre(nom: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join(nom + ".jpg")
	var erreur := root.get_texture().get_image().save_jpg(chemin, 0.85)
	print("%s : %s ; étape %s" % [chemin, "ok" if erreur == OK else "erreur %d" % erreur, root.get_node("Histoire").deroulement.cle_de_l_etape()])
	RenderingServer.render_loop_enabled = false
