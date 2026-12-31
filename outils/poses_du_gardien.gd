extends SceneTree
## poses_du_gardien.gd — Pour chaque geste du gardien des orages, à chaque vingtième de sa
## durée : la hauteur de sa tête, de ses genoux et de ses hanches, par rapport à debout (« Repos »).
## Sert à trouver une vraie pose à genou.
##   godot --headless --path . -s res://outils/poses_du_gardien.gd

const SCENE := "res://scenes/lieux/gardien_orages.tscn"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	Catalogue.choisir_reglages("essai")
	var monde := Node3D.new()
	root.add_child(monde)
	var lui: CharacterBody3D = load(SCENE).instantiate()
	monde.add_child(lui)
	for i in 5:
		await physics_frame
	lui.set_physics_process(false)
	var lecteur: AnimationPlayer = lui.lecteur
	var os: Skeleton3D = lui._os
	var noms := []
	for i in os.get_bone_count():
		noms.append(os.get_bone_name(i))
	print("os : ", ", ".join(noms))
	var debout := _mesurer(lecteur, os, lui.bibliotheque_animations + "/Repos", 0.0)
	print("debout : tête %.2f, genoux %.2f, hanches %.2f" % debout)
	for nom in lecteur.get_animation_list():
		var long := lecteur.get_animation(nom).length
		print("== %s (%.2f s)" % [nom, long])
		for k in 21:
			var m := _mesurer(lecteur, os, nom, long * k / 20.0)
			print("  %.2f : tête %.2f, genoux %.2f, hanches %.2f" % [k / 20.0, m[0], m[1], m[2]])
	quit()


# [tête, le plus bas des deux genoux, hanches], en mètres au-dessus de ses pieds.
func _mesurer(lecteur: AnimationPlayer, os: Skeleton3D, nom: String, t: float) -> Array:
	lecteur.play(nom)
	lecteur.seek(t, true)
	lecteur.pause()
	os.force_update_all_bone_transforms()
	var bas := os.global_position.y
	var haut := func(os_nom: String) -> float:
		var i := os.find_bone(os_nom)
		return (os.global_transform * os.get_bone_global_pose(i).origin).y - bas if i >= 0 else -1.0
	var genou: float = minf(haut.call("lowerleg.l"), haut.call("lowerleg.r"))
	return [haut.call("head"), genou, haut.call("hips")]
