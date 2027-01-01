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
const Passage := preload("res://scripts/passage_de_carte.gd")
const LEVER_S := 0.35
const LOTS := 0.9  # la part de la barre pour les petits lots ; le reste, la première image entière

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
	# Rien ne se voit derrière le noir : sans la 3D, chaque image ne coûte presque rien et la
	# lecture, qui avance d'image en image, finit bien plus tôt. Redite à chaque image, puis
	# toujours rallumée : ni une autre attente, ni le préchauffage de la carte (prechauffage.gd),
	# ni une carte quittée en route ne peuvent la laisser éteinte.
	var fenetre := arbre.root.get_viewport()
	ecran.tree_exited.connect(func() -> void: fenetre.disable_3d = false)  # dès qu'il ne couvre plus rien
	var debut := Time.get_ticks_msec()
	var images := 0
	while is_instance_valid(lecture) and not lecture.finie():
		if not is_instance_valid(ecran) or not ecran.is_inside_tree():
			break  # la carte est quittée : plus rien ne couvre l'écran
		fenetre.disable_3d = true
		barre.avancer(lecture.part())
		await arbre.process_frame
		images += 1
	fenetre.disable_3d = false
	await Passage.attendre_le_joueur(arbre)
	if not en_pause:
		arbre.paused = false
	if is_instance_valid(ecran):
		ecran.queue_free()
	arbre.root.get_node("Debug").noter("lecture", "%s : écran noir %d ms en %d images, la 3D éteinte, le temps de finir la lecture" % [
		lecture.name if is_instance_valid(lecture) else "lecture partie avant la fin", Time.get_ticks_msec() - debut, images])


func _init() -> void:
	name = "EcranDePassage"
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


# Une touche tapée pendant l'attente n'ouvre ni chat ni menu derrière le noir.
func _input(evenement: InputEvent) -> void:
	Passage.retenir(evenement, get_viewport())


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
	await _decouvrir(lieu, du_jeu, func(part: float) -> void: barre.avancer(part * LOTS))
	# La première image entière coûte encore : derrière le noir, le jeu toujours en pause.
	var debut := Time.get_ticks_msec()
	for i in 2:
		await get_tree().process_frame
	get_node("/root/Debug").noter("lecture", "première image entière en %d ms" % (Time.get_ticks_msec() - debut))
	barre.avancer(1.0)
	await Passage.attendre_le_joueur(get_tree())
	if not en_pause:
		get_tree().paused = false
	var lever := create_tween()
	lever.tween_property(_noir, "modulate:a", 0.0, LEVER_S)
	await lever.finished
	queue_free()


# Dessine une fois tout ce qu'il y a dans ce lieu, par la caméra du jeu, derrière l'écran noir : sans
# cela, l'image s'arrête au moment où il se lève. [param dire] reçoit la part faite, de 0 à 1.
func _decouvrir(lieu: Node3D, du_jeu: Camera3D, dire: Callable) -> void:
	var nom := lieu.name
	var dessins := PremiereVue.dessins(lieu)
	var vue := PremiereVue.new(du_jeu)
	get_tree().current_scene.add_child(vue)
	var debut := Time.get_ticks_msec()
	await vue.montrer(dessins, dire, 1)
	vue.finir()
	get_node("/root/Debug").noter("lecture", "%s : %d dessins préparés en %d ms, le plus long %d ms (%s)" % [
		nom, dessins.size(), Time.get_ticks_msec() - debut, roundi(vue.pire_ms), vue.pire_lot])
