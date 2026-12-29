extends CanvasLayer
## =============================================================================
## ecran_de_passage.gd — Un écran noir et une barre, le temps qu'un lieu se prépare
## =============================================================================
##     EcranDePassage.pendant(lieu, camera)         # le lieu est là : le dessiner ; rend la main tout de suite
##     await EcranDePassage.attendre(arbre, lecture)  # il ne l'est pas encore : finir de le lire
##
## Pour un lieu qui apparaît d'un coup autour du héros : la dalle du Néant, les plateformes du
## combat final. Le jeu est en pause derrière, comme il l'était quand l'image se figeait ; le
## décor se dessine par petits lots (premiere_vue.gd), puis la vue revient.

const PremiereVue := preload("res://scripts/premiere_vue.gd")
const Barre := preload("res://scripts/barre_de_chargement.gd")
const LEVER_S := 0.35

var _noir := ColorRect.new()


static func pendant(lieu: Node3D, du_jeu: Camera3D) -> void:
	if DisplayServer.get_name() == "headless" or du_jeu == null:
		return  # rien à préparer sans écran
	var ecran := new()
	lieu.get_tree().current_scene.add_child(ecran)
	ecran._couvrir(lieu, du_jeu)


## Le temps que [param lecture] (lecture_de_fond.gd) finisse. Le lieu s'ouvre juste après.
static func attendre(arbre: SceneTree, lecture: Node) -> void:
	if DisplayServer.get_name() == "headless" or lecture.finie():
		return
	var ecran := new()
	arbre.current_scene.add_child(ecran)
	var barre: Barre = ecran._noircir()
	var en_pause := arbre.paused
	arbre.paused = true
	while not lecture.finie():
		barre.avancer(lecture.part())
		await arbre.process_frame
	if not en_pause:
		arbre.paused = false
	ecran.queue_free()


func _init() -> void:
	name = "EcranDePassage"
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


func _noircir() -> Barre:
	_noir.color = Color.BLACK
	_noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_noir)
	var barre := Barre.new()
	_noir.add_child(barre)
	return barre


func _couvrir(lieu: Node3D, du_jeu: Camera3D) -> void:
	var barre := _noircir()
	var en_pause := get_tree().paused
	get_tree().paused = true
	await PremiereVue.decouvrir(lieu, du_jeu, barre.avancer)
	if not en_pause:
		get_tree().paused = false
	var lever := create_tween()
	lever.tween_property(_noir, "modulate:a", 0.0, LEVER_S)
	await lever.finished
	queue_free()
