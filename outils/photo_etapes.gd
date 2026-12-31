extends SceneTree
## =============================================================================
## photo_etapes.gd — Une image par étape d'une quête de l'histoire, dans le jeu
## =============================================================================
##   godot --path . --resolution 1280x720 -s res://outils/photo_etapes.gd -- dossier 10b [torche colline]
## La carte d'essai, l'histoire au début de la quête (« /histoire 10b »). À chaque étape voulue,
## le héros est posé à « recul_m » du but, tourné vers lui, avec la caméra et l'écran du jeu ;
## l'image faite, l'étape est passée. Ce n'est pas une preuve de jeu : les essais le sont.
## Rien n'est dessiné pendant la mise en place. N'écrit que ces images.

const CARTE := "res://scenes/essai.tscn"
const LieuVivant := preload("res://scripts/lieux/lieu_vivant.gd")
const TAILLE := Vector2i(1280, 720)
const RECUL_M := 9.0
const DESSINEES := 6

var _dossier := "photos"
var _joueur: CharacterBody3D


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var mots := OS.get_cmdline_user_args()
	if mots.size() < 2:
		print("photo_etapes : il faut un dossier et une quête")
		quit(2)
		return
	_dossier = mots[0]
	var voulues := Array(mots.slice(2))
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.size = TAILLE
	RenderingServer.render_loop_enabled = false
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	Catalogue.forcer_systeme("tout_perdu_a_la_mort", false)
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _attendre(3.0)
	_joueur = current_scene.get_node("Player")
	root.get_node("Joueur").personnage.immortel = true
	var histoire := root.get_node("Histoire")
	print(histoire._commande({"numero": mots[1]}))
	var d = histoire.deroulement
	var quete := str(d.quete_en_cours().get("id", ""))
	for garde in 40:
		if str(d.quete_en_cours().get("id", "")) != quete:
			break
		var etape: Dictionary = d.etape_en_cours()
		_preparer_le_lieu(quete, str(etape["id"]))
		if voulues.is_empty() or str(etape["id"]) in voulues:
			await _montrer(etape)
		d.finir_etape(str(etape["id"]))
		await _attendre(0.5)
	print("PHOTOS FINIES")
	quit()


# Ce que le joueur aurait fait avant cette étape, quand cela se voit.
func _preparer_le_lieu(quete: String, etape: String) -> void:
	if quete == "10b_les_sept_feux":
		var feux := LieuVivant.trouver(self, "feux")
		var pris: int = {"torche": 0, "colline": 1, "carrefour": 5, "repli": 7}.get(etape, 0)
		for rang in pris:
			if not feux.buchers[rang].allume:
				feux._allumer(feux.buchers[rang], "pour l'image")


func _montrer(etape: Dictionary) -> void:
	var l: Array = etape.get("lieu", [_joueur.global_position.x, 0.0, _joueur.global_position.z])
	var but := Vector3(l[0], 0.0, l[2])
	var depuis := Vector3(_joueur.global_position.x, 0.0, _joueur.global_position.z)
	var vers := (but - depuis).normalized() if depuis.distance_to(but) > 1.0 else Vector3.FORWARD
	var recul := maxf(RECUL_M, float(etape.get("reglages", {}).get("pres_m", 0.0)) + 5.0)  # pas dans l'étape : elle passerait
	_joueur.global_position = _sol(but - vers * recul) + Vector3.UP * 0.2
	await _preparer_le_pays(_joueur.global_position)
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = atan2(vers.x, vers.z)
	_joueur.camera_rig.rotation.y = _joueur.cap + PI
	_joueur.reset_physics_interpolation()
	await _attendre(4.0)
	RenderingServer.render_loop_enabled = true
	for i in DESSINEES:
		await process_frame
	await RenderingServer.frame_post_draw
	var chemin := _dossier.path_join("%s.jpg" % etape["id"])
	root.get_texture().get_image().save_jpg(chemin, 0.8)
	RenderingServer.render_loop_enabled = false
	print("photo_etapes : %s" % chemin)


# De l'autre côté de la porte de guerre : tout le pays, tout de suite, puis le héros sur son sol.
func _preparer_le_pays(ici: Vector3) -> void:
	for pays: Node3D in get_nodes_in_group("pays_voisins"):
		if pays.chez_lui(ici):
			pays.etre_pret(ici)
			await physics_frame
			await physics_frame
			_joueur.global_position = _sol(ici) + Vector3.UP * 0.2


func _sol(point: Vector3) -> Vector3:
	var rayon := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 60.0, point + Vector3.DOWN * 60.0)
	rayon.exclude = [_joueur.get_rid()]
	var touche := _joueur.get_world_3d().direct_space_state.intersect_ray(rayon)
	return touche["position"] if not touche.is_empty() else point


func _attendre(secondes: float) -> void:
	await create_timer(secondes).timeout
