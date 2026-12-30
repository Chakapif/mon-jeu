extends SceneTree
## Construit scenes/boss_dragon.tscn autour de assets/dragons/cethiel/boss.glb :
##   godot --headless --path . -s res://outils/dragons/creer_scene_boss.gd
## Le modèle seul, sans comportement ni collision.

const MODELE := "res://assets/dragons/cethiel/boss.glb"
const SORTIE := "res://scenes/boss_dragon.tscn"
const OS_GUEULE := "jaw_upper"
## Gueule dans le repère de cet os, au milieu des mâchoires ouvertes (pose « crache ») : son +Z
## est la direction du souffle.
const GUEULE := [-0.061685, 0.000223, -0.046209, -0.044705, -0.019795, 0.059581, -0.011695, 0.074488, 0.015972, 0.041288, 0.089498, -0.057533]
## Instants des coups, en secondes dans leur animation.
const IMPACTS := {"impact_attaque": 1.3, "impact_coup_de_pied": 1.3}


func _initialize() -> void:
	var racine := Node3D.new()
	racine.name = "BossDragon"
	for nom in IMPACTS:
		racine.set_meta(nom, IMPACTS[nom])
	var modele: Node3D = (load(MODELE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	modele.name = "Modele"
	racine.add_child(modele)
	modele.owner = racine

	var attache := BoneAttachment3D.new()
	attache.name = "AttacheGueule"
	racine.add_child(attache)
	attache.owner = racine
	var squelette: Skeleton3D = modele.find_children("*", "Skeleton3D", true, false)[0]
	attache.set_use_external_skeleton(true)
	attache.set_external_skeleton(NodePath("../" + String(racine.get_path_to(squelette))))
	attache.bone_name = OS_GUEULE

	var gueule := Marker3D.new()
	gueule.name = "Gueule"
	var v := GUEULE
	gueule.transform = Transform3D(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]),
			Vector3(v[6], v[7], v[8]), Vector3(v[9], v[10], v[11]))
	attache.add_child(gueule)
	gueule.owner = racine

	var paquet := PackedScene.new()
	var erreur := paquet.pack(racine)
	if erreur == OK:
		erreur = ResourceSaver.save(paquet, SORTIE)
	print("scène : ", SORTIE, " ", error_string(erreur))
	racine.free()
	quit(0 if erreur == OK else 1)
