extends SceneTree
## gestes_du_gardien.gd — Les gestes du corps du gardien des orages, et ceux de la banque
## KayKit sur le même squelette : leur nom et leur durée, et les os du squelette.
##   godot --headless --path . -s res://outils/gestes_du_gardien.gd

const MODELES := ["res://assets/creatures/infernal_lave/infernal_lave.glb",
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_General.glb",
	"res://assets/kaykit/adventurers/Animations/gltf/Rig_Medium/Rig_Medium_MovementBasic.glb"]


func _initialize() -> void:
	for chemin: String in MODELES:
		var scene: Node = (load(chemin) as PackedScene).instantiate()
		print("== ", chemin)
		for lecteur: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
			for nom in lecteur.get_animation_list():
				print("  geste %s : %.2f s" % [nom, lecteur.get_animation(nom).length])
		for os: Skeleton3D in scene.find_children("*", "Skeleton3D", true, false):
			var noms := []
			for i in os.get_bone_count():
				noms.append(os.get_bone_name(i))
			print("  os : ", ", ".join(noms))
		scene.free()
	quit()
