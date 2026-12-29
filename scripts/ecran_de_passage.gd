extends CanvasLayer
## =============================================================================
## ecran_de_passage.gd — Un écran noir et une barre, le temps qu'un lieu se prépare
## =============================================================================
##     EcranDePassage.pendant(lieu, camera)   # rend la main tout de suite
##
## Pour un lieu qui apparaît d'un coup autour du héros : la dalle du Néant, les plateformes du
## combat final. Le jeu est en pause derrière, comme il l'était quand l'image se figeait ; le
## décor se dessine par petits lots (premiere_vue.gd), puis la vue revient.

const PremiereVue := preload("res://scripts/premiere_vue.gd")
const Barre := preload("res://scripts/barre_de_chargement.gd")
const LEVER_S := 0.35


static func pendant(lieu: Node3D, du_jeu: Camera3D) -> void:
	if DisplayServer.get_name() == "headless" or du_jeu == null:
		return  # rien à préparer sans écran
	var ecran := new()
	lieu.get_tree().current_scene.add_child(ecran)
	ecran._couvrir(lieu, du_jeu)


func _init() -> void:
	name = "EcranDePassage"
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


func _couvrir(lieu: Node3D, du_jeu: Camera3D) -> void:
	var noir := ColorRect.new()
	noir.color = Color.BLACK
	noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(noir)
	var barre := Barre.new()
	noir.add_child(barre)
	var en_pause := get_tree().paused
	get_tree().paused = true
	await PremiereVue.decouvrir(lieu, du_jeu, barre.avancer)
	if not en_pause:
		get_tree().paused = false
	var lever := create_tween()
	lever.tween_property(noir, "modulate:a", 0.0, LEVER_S)
	await lever.finished
	queue_free()
