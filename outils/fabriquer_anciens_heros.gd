extends SceneTree
## =============================================================================
## fabriquer_anciens_heros.gd — Les os de ceux qui sont venus trop tôt, devant le portail du sorcier
## =============================================================================
##   godot --path . -s res://outils/fabriquer_anciens_heros.gd     (avec écran : sans, Godot ne rend pas les maillages)
## Couche des squelettes réalistes comme leur mort les laisse, et n'en fait qu'un maillage d'une
## seule matière, avec leurs épées plantées en terre : un seul dessin pour tous. Relancé, il refait le fichier.

const MODELE := "res://assets/creatures/squelettes/squelette-epee.glb"
const SORTIE := "res://assets/portail_crocs/anciens_heros.res"
const AnimationsKayKit := preload("res://scripts/animations_kaykit.gd")
const GESTES := ["Death_A", "Death_B", "Sit_Floor_Idle"]
const FICHIERS := [
	"res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_General.glb",
	"res://assets/kaykit/character-animations/gltf/Rig_Medium/Rig_Medium_Simulation.glb",
]
## Devant le portail, son avant vers +Z : [x, z, tour en degrés, geste, part du geste, taille].
## Deux sont restés assis contre les crocs, les autres couchés de part et d'autre du chemin.
const CORPS := [
	[-2.7, 1.5, 25.0, "Sit_Floor_Idle", 0.5, 1.0], [3.5, 1.9, -30.0, "Sit_Floor_Idle", 0.0, 0.97],
	[-1.5, 3.4, 200.0, "Death_A", 1.0, 1.0], [2.5, 3.6, 95.0, "Death_B", 1.0, 0.96],
	[-2.5, 6.1, 310.0, "Death_B", 0.97, 1.03], [3.1, 6.3, 20.0, "Death_A", 0.96, 1.0],
]
## Les épées plantées : [x, z, tour en degrés, penchée de combien de degrés]
const EPEES := [[-0.9, 2.5, 40.0, 14.0], [2.9, 4.7, 120.0, 22.0], [-3.2, 4.4, 250.0, 9.0]]
const ENFONCEE_M := 0.3


func _initialize() -> void:
	_fabriquer.call_deferred()


func _fabriquer() -> void:
	var corps: Node3D = (load(MODELE) as PackedScene).instantiate()
	root.add_child(corps)
	var lecteur := AnimationPlayer.new()
	corps.add_child(lecteur)
	print("gestes chargés : ", AnimationsKayKit.charger(lecteur, corps, "mort", GESTES, [], FICHIERS))
	var simple: MeshInstance3D = null
	var arme: MeshInstance3D = null
	for maillage: MeshInstance3D in corps.find_children("*", "MeshInstance3D", true, false):
		print("  ", maillage.name, " : ", maillage.mesh.get_surface_count(), " matière(s), ", maillage.mesh.get_faces().size() / 3, " triangles")
		if String(maillage.name).begins_with("Loin"):
			simple = maillage
		elif String(maillage.name).begins_with("Arme"):
			arme = maillage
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
	for plantee: Array in EPEES:
		_planter(tout, arme.mesh, plantee)
	var maillage := tout.commit()
	maillage.surface_set_material(0, simple.get_active_material(0))
	print("ANCIENS HEROS : ", error_string(ResourceSaver.save(maillage, SORTIE, ResourceSaver.FLAG_COMPRESS)), ", ", maillage.get_faces().size() / 3, " triangles, ",
		FileAccess.get_file_as_bytes(SORTIE).size() / 1024, " Ko, boîte ", maillage.get_aabb())
	quit()


# L'épée du modèle au repos pointe vers +Z : on la dresse, pointe en bas.
func _planter(tout: SurfaceTool, epee: Mesh, ou: Array) -> void:
	var tableaux := epee.surface_get_arrays(0)
	tableaux[Mesh.ARRAY_BONES] = null
	tableaux[Mesh.ARRAY_WEIGHTS] = null
	var nue := ArrayMesh.new()
	nue.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	var boite := nue.get_aabb()
	print("  épée : ", boite)
	var pointe := Vector3(boite.get_center().x, boite.get_center().y, boite.end.z - ENFONCEE_M)
	var pose := Basis(Vector3.UP, deg_to_rad(ou[2])) * Basis(Vector3.RIGHT, deg_to_rad(90.0 + float(ou[3])))
	tout.append_from(nue, 0, Transform3D(pose, Vector3(ou[0], 0.0, ou[1])) * Transform3D(Basis.IDENTITY, -pointe))
