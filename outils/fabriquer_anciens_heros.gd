extends SceneTree
## =============================================================================
## fabriquer_anciens_heros.gd — Les os de ceux qui sont venus trop tôt, devant le portail du sorcier
## =============================================================================
##   godot --path . -s res://outils/fabriquer_anciens_heros.gd     (avec écran : sans, Godot ne rend pas les maillages)
## Couche des squelettes réalistes comme leur mort les laisse, et n'en fait qu'un maillage d'une
## seule matière : un seul dessin pour tous. Relancé, il refait le fichier.

const MODELE := "res://assets/creatures/squelettes/squelette-epee.glb"
const SORTIE := "res://assets/portail_crocs/anciens_heros.res"
const AnimationsKayKit := preload("res://scripts/animations_kaykit.gd")
## Devant le portail, son avant vers +Z : [x, z, tour en degrés, geste, part du geste, taille]
const CORPS := [
	[-2.5, 3.0, 200.0, "Death_A", 1.0, 1.0], [3.0, 2.4, 95.0, "Death_B", 1.0, 0.96], [-1.6, 5.6, 310.0, "Death_B", 0.97, 1.03],
	[2.1, 5.0, 20.0, "Death_A", 0.96, 1.0], [-4.3, 5.2, 140.0, "Death_A", 1.0, 0.94],
]


func _initialize() -> void:
	_fabriquer.call_deferred()


func _fabriquer() -> void:
	var corps: Node3D = (load(MODELE) as PackedScene).instantiate()
	root.add_child(corps)
	var lecteur := AnimationPlayer.new()
	corps.add_child(lecteur)
	print("gestes chargés : ", AnimationsKayKit.charger(lecteur, corps, "mort", ["Death_A", "Death_B"], []))
	var simple: MeshInstance3D = null
	for maillage: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		print("  ", maillage.name, " : ", maillage.mesh.get_surface_count(), " matière(s), ", maillage.mesh.get_faces().size() / 3, " triangles")
		if String(maillage.name).begins_with("Loin"):
			simple = maillage
	var tout := SurfaceTool.new()
	for mort: Array in CORPS:
		lecteur.play("mort/" + mort[3])
		lecteur.seek(lecteur.get_animation("mort/" + mort[3]).length * float(mort[4]), true)
		await process_frame
		await process_frame
		var fige := simple.bake_mesh_from_current_skeleton_pose()
		var bas := INF
		var vers := simple.global_transform
		for sommet in fige.get_faces():
			bas = minf(bas, (vers * sommet).y)
		# À peine enfoncés : l'herbe et la terre les ont pris.
		var place := Transform3D(Basis(Vector3.UP, deg_to_rad(mort[2])).scaled(Vector3.ONE * float(mort[5])), Vector3(mort[0], 0.0, mort[1]))
		tout.append_from(fige, 0, place * Transform3D(Basis.IDENTITY, Vector3(0.0, -bas - 0.05, 0.0)) * vers)
	var maillage := tout.commit()
	maillage.surface_set_material(0, simple.get_active_material(0))
	print("ANCIENS HEROS : ", error_string(ResourceSaver.save(maillage, SORTIE, ResourceSaver.FLAG_COMPRESS)), ", ", maillage.get_faces().size() / 3, " triangles, ",
		FileAccess.get_file_as_bytes(SORTIE).size() / 1024, " Ko, boîte ", maillage.get_aabb())
	quit()
