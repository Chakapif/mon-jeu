extends SceneTree
## =============================================================================
## photos_tombe.gd — Photos de la tombe du Livre, seule, sans la carte d'essai
## =============================================================================
##   godot --path . -s res://outils/mondes/photos_tombe.gd
## La tombe (scenes/mondes/tombe_du_livre.tscn), son ambiance (data/mondes.json) et ses
## morts, posés comme à la visite. Vues : l'appareil, ce qu'il regarde, le champ (repère de
## la tombe). Photos dans photos_lieux/tombe_du_livre-<vue>.jpg. Rien d'écrit à l'écran.

const PassageMonde := preload("res://scripts/mondes/passage_monde.gd")
const DOSSIER := "res://photos_lieux/"
const VUES := [
	["arrivee", Vector3(0.0, 1.7, 10.0), Vector3(-0.3, 1.6, -7.0), 65.0],
	["colonnes", Vector3(-8.2, 1.6, 1.0), Vector3(1.0, 2.4, -12.0), 60.0],
	["rayon-de-pres", Vector3(3.6, 1.2, -3.0), Vector3(-0.6, 3.5, -7.4), 70.0],
]


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	var fiche: Dictionary = PassageMonde.mondes()["tombe_du_livre"]
	var tombe: Node3D = (load(fiche["scene"]) as PackedScene).instantiate()
	root.add_child(tombe)
	var ciel := WorldEnvironment.new()
	ciel.environment = load(fiche["ambiance"])
	root.add_child(ciel)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	for i in 10:
		await physics_frame
	tombe._faire_naitre_les_ennemis()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	for vue: Array in VUES:
		cam.global_position = tombe.to_global(vue[1])
		cam.look_at(tombe.to_global(vue[2]))
		cam.fov = vue[3]
		for i in 40:
			await process_frame
		var chemin := DOSSIER + "tombe_du_livre-%s.jpg" % vue[0]
		root.get_texture().get_image().save_jpg(chemin, 0.9)
		print("photo : ", chemin)
	quit(0)
