extends SceneTree
## =============================================================================
## photos.gd — Le vieux roi sur son trône, dans la vraie carte d'essai : cinq vues, toujours le même cadrage
## =============================================================================
##   godot --path . --resolution 1280x720 --fixed-fps 30 -s res://outils/vieux_roi/photos.gd -- <dossier>
## De face, de trois quarts et de côté avec le héros debout à côté ; le héros devant lui, comme quand on
## lui parle ; vu de l'entrée de la salle. Les places sont prises dans la salle, pas sur le roi : la même
## commande sur deux versions donne deux images qui se comparent. Il faut un écran (réel ou virtuel).

const Cartes := preload("res://scripts/cartes.gd")
const OutilsJoueur := preload("res://scripts/boss_final/ossature/outils_joueur.gd")
## Repère de la salle : la porte vers +z, le sol à 0,96, l'estrade à 1,41.
const A_COTE := Vector3(-1.75, 1.41, -4.6)
const DEVANT := Vector3(0.0, 0.96, -2.0)
const A_L_ENTREE := Vector3(-1.3, 0.96, 1.0)
## nom : place du héros, œil, ce qu'on vise, champ (degrés)
const VUES := {
	"1_face": [A_COTE, Vector3(-0.55, 2.5, 0.2), Vector3(-0.55, 2.35, -5.0), 45.0],
	"2_trois_quarts": [A_COTE, Vector3(2.0, 2.5, -0.9), Vector3(-0.3, 2.3, -4.9), 45.0],
	"3_cote": [A_COTE, Vector3(2.9, 2.5, -2.9), Vector3(-0.1, 2.2, -4.9), 55.0],
	"4_on_lui_parle": [DEVANT, Vector3(1.2, 2.9, 1.2), Vector3(-0.1, 2.3, -5.0), 50.0],
	"5_de_l_entree": [A_L_ENTREE, Vector3(0.9, 2.6, 5.2), Vector3(0.0, 2.3, -5.0), 60.0],
}


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var demandes := OS.get_cmdline_user_args()
	var dossier: String = demandes[0] if not demandes.is_empty() else "/tmp"
	DirAccess.make_dir_recursive_absolute(dossier)  # sans lui, save_jpg n'écrit rien et ne le dit pas
	root.get_node("Sauvegarde").actif = false
	root.disable_3d = true  # rien n'est dessiné avant la photo : sans carte graphique, une image coûte des secondes
	change_scene_to_file(Cartes.CARTES["essai"]["scene"])
	for i in 900:
		await process_frame
		if current_scene != null and root.get_node_or_null("Histoire") != null:
			break
	await _images(40)
	var heros := get_first_node_in_group("joueur") as CharacterBody3D
	var trones := current_scene.find_children("Trone", "StaticBody3D", true, false).filter(
		func(n: Node) -> bool: return n.get_node_or_null("Devant") != null)
	if get_first_node_in_group(&"osric") == null or heros == null or trones.is_empty():
		print("[ECHEC] pas de roi, pas de trône ou pas de héros")
		quit(1)
		return
	var salle: Node3D = trones[0]
	heros.get_node("CombatJoueur").intouchable = true
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	current_scene.add_child(cam)
	for nom: String in VUES:
		var vue: Array = VUES[nom]
		heros.set_physics_process(true)
		OutilsJoueur.poser(heros, Transform3D(Basis.IDENTITY, salle.to_global(vue[0])))
		await _images(30)
		heros.set_physics_process(false)
		heros.global_position = salle.to_global(vue[0])
		var vers: Vector3 = salle.global_basis.z if vue[0] == A_COTE else -salle.global_basis.z
		heros.knight.global_rotation = Vector3(0.0, atan2(vers.x, vers.z), 0.0)
		cam.fov = vue[3]
		await _photo(cam, "%s/%s.jpg" % [dossier, nom], salle.to_global(vue[1]), salle.to_global(vue[2]))
	quit(0)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _photo(cam: Camera3D, chemin: String, oeil: Vector3, but: Vector3) -> void:
	for calque: Node in root.find_children("*", "CanvasLayer", true, false):
		calque.set("visible", false)
	# Ni noms ni signes : on regarde le roi. Le jeu les rallume à chaque image, d'où le calque.
	for signe: Node in current_scene.find_children("*", "Label3D", true, false) + current_scene.find_children("Gouttes", "GPUParticles3D", true, false):
		signe.set("layers", 0)
	cam.make_current()
	cam.look_at_from_position(oeil, but)
	root.disable_3d = false
	await _images(4)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(chemin, 0.92)
	root.disable_3d = true
	print("PHOTO ", chemin)
