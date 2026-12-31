extends SceneTree
## =============================================================================
## photo_derniere_charge.gd — Deux vues de la dernière charge, sur la vraie carte
## =============================================================================
##   godot --fixed-fps 60 --path . -s res://scripts/photo_derniere_charge.gd -- --dossier=photos
## Le bouton d'« À tester » (/derniere_charge), puis : la traversée, vue de côté, et
## l'encerclement, vu d'en haut. Écrit charge.jpg et encercles.jpg dans le dossier.

const Cartes := preload("res://scripts/cartes.gd")
const DerniereCharge := preload("res://scripts/grand_siege/derniere_charge.gd")

var _dossier := "photos"


func _initialize() -> void:
	_tout.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _tout() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--dossier="):
			_dossier = argument.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(_dossier)
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 60 * 60:
		await process_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	await _images(120)
	var nuit: Node3D = current_scene.nuit
	var d: Node3D = nuit.get_node("DerniereCharge")
	root.get_node("Joueur").personnage.immortel = true
	print("/derniere_charge -> ", d.aller())
	for i in 60 * 30:
		if d.phase != DerniereCharge.Phase.ATTEND:
			break
		await process_frame
	await _images(150)
	var vue := Camera3D.new()
	current_scene.add_child(vue)
	var roi: Vector3 = d._poses[0]["ou"]
	var heros: Vector3 = nuit.heros().global_position
	var milieu := (roi + heros) * 0.5
	var cote: Vector3 = d._sur_le_chemin(d._tete - 3.0, 0.0).basis.x
	vue.global_position = milieu + cote * 9.0 + Vector3.UP * 3.0
	vue.look_at(milieu + Vector3.UP * 1.0)
	vue.fov = 60.0
	vue.make_current()
	await _images(3)
	root.get_texture().get_image().save_jpg(_dossier + "/charge.jpg", 0.88)
	print("image : charge.jpg, %s à %s, le héros à %s" % [d.roi, roi, heros])
	for i in 60 * 40:
		if d.phase != DerniereCharge.Phase.TRAVERSE:
			break
		await process_frame
	await _images(60 * 14)
	var centre: Vector3 = d._chemin.sample_baked(d._long)
	vue.global_position = centre + Vector3(-11.0, 9.0, 11.0)
	vue.look_at(centre + Vector3.UP * 0.5)
	await _images(3)
	root.get_texture().get_image().save_jpg(_dossier + "/encercles.jpg", 0.88)
	print("image : encercles.jpg, %d cavaliers debout, %d morts autour" % [d.debout.size() - 1, d._autour.size()])
	quit(0)
