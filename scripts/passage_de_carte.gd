extends CanvasLayer
## =============================================================================
## passage_de_carte.gd — L'écran qui couvre un changement de carte, du premier instant au jeu rendu
## =============================================================================
##     var passage := Passage.couvrir(arbre)   # null sans écran
##     await passage.montre                    # dessiné : l'image peut se figer
## Posé à la racine, il survit au changement de carte. Lire une carte fige l'image plusieurs secondes : il est
## dessiné avant, et s'en va quand la nouvelle carte est prête (prechauffage.gd dessine le sien par-dessus).
## Ce qu'on tape ou clique pendant ce temps ne fait rien. Sans cela, la touche Entrée d'un joueur qui s'impatiente
## attend la fin de l'image figée, ouvre le chat de la nouvelle carte, et la partie reste en pause.
## À la fin, la partie reprend seule. Si la fenêtre n'a plus la main, elle attend en pause, l'écran le dit, et elle
## reprend dès que le joueur revient : il ne meurt pas pendant qu'il est ailleurs.
## Derrière l'écran noir de la mort, rien de plus à voir : seules les touches sont retenues.

signal montre

const Mots := preload("res://scripts/mots_du_chargement.gd")
const GROUPE := &"passage_de_carte"
const LEVER_S := 0.35
const SANS_CARTE := 900  # images sans nouvelle carte, une fois la lecture finie : on rend la main

## Un test sans écran le veut quand même.
static var meme_sans_ecran := false
## Vrai si le joueur est là : sa fenêtre a la main. Un test met la sienne. Une fenêtre qui ne l'a jamais eue (écran
## virtuel d'un essai ou d'un film) n'a pas de joueur à attendre.
static var joueur_la := func(fenetre: Window) -> bool:
	_deja_eue = _deja_eue or fenetre.has_focus()
	return fenetre.has_focus() or not _deja_eue
static var _deja_eue := false

var _fond := ColorRect.new()
var _texte := Label.new()
var _ancienne := 0       # l'identité de la carte quittée
var _retenues := 0       # touches et clics tombés pendant l'écran
var _debut := Time.get_ticks_msec()


## L'écran, tout de suite. null s'il n'y en a pas besoin, ou si un changement de carte est déjà en route.
static func couvrir(arbre: SceneTree) -> CanvasLayer:
	if DisplayServer.get_name() == "headless" and not meme_sans_ecran or en_route(arbre):
		return null
	joueur_la.call(arbre.root)  # au clic, il avait la main : le retenir
	var passage := new()
	arbre.root.add_child(passage)
	passage._suivre()
	return passage


static func en_route(arbre: SceneTree) -> bool:
	return arbre.get_first_node_in_group(GROUPE) != null


## Le même avertissement pour qui a déjà son écran (le train, un lieu qui s'ouvre autour du héros) : rend la main
## quand la fenêtre a la main. Rien à attendre : tout de suite.
static func attendre_le_joueur(arbre: SceneTree) -> void:
	if joueur_la.call(arbre.root):
		return
	var attente := new()
	attente.remove_from_group(GROUPE)  # aucune carte ne change
	arbre.root.add_child(attente)
	await attente._attendre_la_fenetre()
	attente.queue_free()


## Retient une touche enfoncée ou la souris. Une touche relâchée passe : sinon elle resterait enfoncée pour le jeu.
static func retenir(evenement: InputEvent, vue: Viewport) -> bool:
	var a_retenir := evenement is InputEventMouse or evenement is InputEventKey and evenement.is_pressed()
	if a_retenir:
		vue.set_input_as_handled()
	return a_retenir and not evenement is InputEventMouseMotion


func _init() -> void:
	name = "PassageDeCarte"
	layer = 99  # juste sous « Chargement… » (prechauffage.gd)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUPE)


func _ready() -> void:
	_fond.color = Color.BLACK
	_fond.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fond)
	_texte.text = Mots.dire("installation")
	_texte.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 60)
	_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # lisible en entier dans une petite fenêtre
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_fond.add_child(_texte)
	_fond.visible = get_tree().get_first_node_in_group("ecran_mort") == null
	get_parent().child_entered_tree.connect(func(_n: Node) -> void: _passer_devant.call_deferred())


# Les touches vont d'abord au dernier enfant de la racine : il repasse devant la carte qui arrive. Le chat, lui, se remet
# dernier à chaque image : il regarde donc le groupe de cet écran (terminal_test.gd, « _en_jeu »).
func _passer_devant() -> void:
	if is_inside_tree() and get_index() != get_parent().get_child_count() - 1:
		get_parent().move_child(self, -1)


func _input(evenement: InputEvent) -> void:
	_retenues += int(retenir(evenement, get_viewport()))


## La carte ne se lit pas : on reste où l'on était.
func renoncer() -> void:
	_noter("la carte ne se lit pas, on reste")
	queue_free()


func _suivre() -> void:
	var arbre := get_tree()
	_ancienne = arbre.current_scene.get_instance_id() if arbre.current_scene != null else 0
	_noter("écran posé avant la lecture")
	for i in 2:  # posé, puis dessiné
		await arbre.process_frame
	montre.emit()
	var images := 0
	while not _arrivee(arbre):
		await arbre.process_frame
		# Une carte neuve peut se préparer aussi longtemps qu'il faut : seule son absence compte.
		images = 0 if _carte_neuve(arbre) else images + 1
		if images > SANS_CARTE:
			_noter("aucune carte n'est venue, l'écran s'en va")
			queue_free()
			return
	await arbre.process_frame
	await _attendre_la_fenetre()
	_noter("carte rendue au joueur en %.1f s, %d touche(s) ou clic(s) sans effet pendant l'écran" % [
		(Time.get_ticks_msec() - _debut) / 1000.0, _retenues])
	set_process_input(false)
	remove_from_group(GROUPE)  # le chat répond dès que les touches vont au jeu, sans attendre la fin du fondu
	var lever := create_tween()
	lever.tween_property(_fond, "modulate:a", 0.0, LEVER_S)
	await lever.finished
	queue_free()


func _carte_neuve(arbre: SceneTree) -> bool:
	return arbre.current_scene != null and arbre.current_scene.get_instance_id() != _ancienne


# La nouvelle carte est là, prête, et son propre écran de chargement est parti.
func _arrivee(arbre: SceneTree) -> bool:
	return _carte_neuve(arbre) and arbre.current_scene.is_node_ready() \
		and not arbre.get_nodes_in_group("prechauffage").any(func(n: Node) -> bool: return n is CanvasLayer)


# La pause d'un menu ou d'une page de l'histoire ouverte par la carte n'est pas à nous : on la rend telle quelle.
func _attendre_la_fenetre() -> void:
	var arbre := get_tree()
	if joueur_la.call(arbre.root):
		return
	var depuis := Time.get_ticks_msec()
	var en_pause := arbre.paused
	arbre.paused = true
	layer = 120  # au-dessus du tunnel du train aussi (voyage.gd)
	_fond.visible = true
	_texte.text = Mots.dire("attend")
	_noter("la fenêtre n'a pas la main : le jeu attend, en pause, et l'écran le dit")
	while not joueur_la.call(arbre.root):
		await arbre.process_frame
	arbre.paused = en_pause
	_noter("le joueur est revenu après %.1f s" % ((Time.get_ticks_msec() - depuis) / 1000.0))


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("chargement", "passage : " + texte)
