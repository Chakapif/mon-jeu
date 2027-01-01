extends CanvasLayer
## =============================================================================
## passer_la_scene.gd — Maintenir Espace pour passer une scène
## =============================================================================
## Système « passer_les_scenes », réservé à la carte d'essai. Rien n'est sauté : le jeu
## joue la fin de la scène très vite, derrière un voile noir. Tout finit donc où la scène
## l'aurait laissé. Pendant ce temps le héros et les ennemis sont arrêtés : aucun coup ne
## part, aucun ne blesse.
##
## Celui qui joue des scènes appelle proposer(self) dans _ready(), fin(self) quand une
## scène vient de finir, et a :
##   scene_a_passer() -> String    le nom de la scène en cours, "" sinon
##   scene_passee()                facultatif : le joueur vient de la passer (couper une voix)
##   a_figer() -> Array            facultatif : ce qui ne doit pas bouger en plus
##   passer_d_un_coup()            facultatif : fait ses étapes lui-même, sans accélérer
##
## Réglages : data/passer_les_scenes.json. Godot n'a rien pour cela ; accélérer passe par
## Engine.time_scale, que suivent ses minuteries et ses animations.

const SYSTEME := "passer_les_scenes"
const GROUPE := &"scenes_a_passer"
const CHEMIN := "res://scripts/bdd/data/passer_les_scenes.json"
const TOUCHE := "sauter"
const RAYON := 17.0

static var _courant: CanvasLayer

var reglages: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
var part := 0.0       # du rond, de 0 à 1
var passe := false    # la fin de la scène se joue très vite

var _hote: Node
var _nom := ""
var _depuis := 0.0
var _relachee := false  # Espace a été vue relâchée depuis le début de la scène
var _reel := 0.0        # secondes réelles depuis le passage
var _allure_d_avant := 1.0
var _arretes: Array = []   # [nœud, son process_mode, son disable_mode ou -1]
var _muets: Array[int] = []
var _muet_encore := 0.0
var _voile: ColorRect
var _rond: Control
var _aide: Label


## [param hote] joue des scènes : le joueur pourra les passer.
static func proposer(hote: Node) -> void:
	if not Catalogue.systeme_actif(SYSTEME):
		return
	hote.add_to_group(GROUPE)
	if not is_instance_valid(_courant):
		_courant = new()
		hote.get_tree().root.add_child.call_deferred(_courant)


## La scène de [param hote] vient de finir : le jeu reprend son allure tout de suite, avant
## que le combat qui commence n'avance d'une image.
static func fin(hote: Node) -> void:
	if is_instance_valid(_courant) and _courant.passe and _courant._hote == hote:
		_courant._reprendre()


func _init() -> void:
	name = "PasserLaScene"
	layer = 90
	process_priority = 1000
	process_mode = Node.PROCESS_MODE_ALWAYS  # une pause ne doit jamais laisser le voile noir


func _ready() -> void:
	_voile = ColorRect.new()
	_voile.color = Color(0.0, 0.0, 0.0, 0.0)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.visible = false
	add_child(_voile)
	_rond = Control.new()
	_rond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rond.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_rond.offset_left = -115.0  # le rond et son texte, ensemble au milieu
	_rond.offset_top = -float(reglages["du_bas_px"])
	_rond.offset_bottom = _rond.offset_top
	_rond.draw.connect(_dessiner)
	add_child(_rond)
	_aide = Label.new()
	_aide.text = "Maintenir Espace pour passer"
	_aide.add_theme_font_size_override("font_size", 17)
	_aide.add_theme_constant_override("outline_size", 6)
	_aide.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_aide.position = Vector2(RAYON + 12.0, -13.0)
	_rond.add_child(_aide)
	_rond.visible = false


func _exit_tree() -> void:
	if passe:
		_reprendre()
	_rendre_le_son()


# Rien ne passe pendant ce court instant : ni sort, ni caméra, ni menu.
func _input(_evenement: InputEvent) -> void:
	if passe:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var reel := delta / maxf(Engine.time_scale, 0.01)
	_suivre_le_voile(reel)
	if passe:
		_reel += reel
		if _scene_de(_hote) == "" or _reel > float(reglages["filet_s"]):
			_reprendre()
		else:
			Engine.time_scale = float(reglages["allure"])  # un ralenti a pu la rendre
		return
	_chercher(reel)
	if _hote == null:
		return
	if get_tree().paused:  # le menu, le chat
		part = 0.0
		_relachee = false
		_rond.visible = false
		return
	var tenue := Input.is_action_pressed(TOUCHE) and not _ecrit()
	if not tenue:
		_relachee = true
	# Appuyée avant la scène (un saut), elle ne compte pas : il faut l'avoir relâchée.
	part += reel / float(reglages["tenir_s"]) if tenue and _relachee else -3.0 * reel
	part = clampf(part, 0.0, 1.0)
	_rond.visible = part > 0.0 or _depuis < float(reglages["aide_s"])
	_rond.queue_redraw()
	if part >= 1.0:
		passer()


## Passe la scène en cours. Sans effet s'il n'y en a pas.
func passer() -> void:
	if passe or _hote == null or not is_instance_valid(_hote):
		return
	var heros := get_tree().get_first_node_in_group("joueur")
	if heros != null and heros.process_mode == Node.PROCESS_MODE_DISABLED:
		return  # le retour d'un autre monde le tient le temps que l'image revienne (passage_monde.gd) : on l'endormirait pour de bon
	_noter("%s : passée après %.1f s" % [_nom, _depuis])
	_rond.visible = false
	part = 0.0
	if _hote.has_method("passer_d_un_coup"):
		_hote.passer_d_un_coup()
		_oublier()
		return
	# Dernier enfant, premier servi : une carte ouverte après lui recevrait Échap avant lui.
	get_parent().move_child(self, -1)
	passe = true
	_reel = 0.0
	_allure_d_avant = maxf(Engine.time_scale, 1.0)  # un ralenti ne reprendra pas
	if _hote.has_method("scene_passee"):
		_hote.scene_passee()
	_couper_le_son()
	_arreter_le_monde()
	Engine.time_scale = float(reglages["allure"])


# --- Quelle scène -----------------------------------------------------------------

func _chercher(reel: float) -> void:
	var hote: Node = null
	var nom := ""
	for candidat in get_tree().get_nodes_in_group(GROUPE):
		nom = _scene_de(candidat)
		if nom != "":
			hote = candidat
			break
	if hote != _hote or nom != _nom:
		_oublier()
		_hote = hote
		_nom = nom
	_depuis += reel


func _scene_de(hote: Node) -> String:
	return hote.scene_a_passer() if is_instance_valid(hote) and hote.is_inside_tree() else ""


func _oublier() -> void:
	_hote = null
	_nom = ""
	_depuis = 0.0
	_relachee = false
	part = 0.0
	_rond.visible = false


func _ecrit() -> bool:
	var champ := get_viewport().gui_get_focus_owner()
	return champ is LineEdit or champ is TextEdit


# --- Pendant le passage -----------------------------------------------------------

# Le héros, et tous les ennemis sauf les boss et les acteurs de la scène. Leur corps reste
# à sa place dans le monde : personne n'« entre » ni ne « sort » de nulle part.
func _arreter_le_monde() -> void:
	var qui: Array = get_tree().get_nodes_in_group("joueur")
	for ennemi in get_tree().get_nodes_in_group("ennemis"):
		if not ennemi.is_in_group("boss") and not _hote.is_ancestor_of(ennemi):
			qui.append(ennemi)
	if _hote.has_method("a_figer"):
		qui.append_array(_hote.a_figer())
	for noeud: Node in qui:
		var corps := noeud as CollisionObject3D
		_arretes.append([noeud, noeud.process_mode, corps.disable_mode if corps != null else -1])
		if corps != null:
			corps.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
		noeud.process_mode = Node.PROCESS_MODE_DISABLED


func _relancer_le_monde() -> void:
	for arrete: Array in _arretes:
		if not is_instance_valid(arrete[0]):
			continue
		arrete[0].process_mode = arrete[1]
		if arrete[2] >= 0:
			arrete[0].disable_mode = arrete[2]
	_arretes.clear()


func _reprendre() -> void:
	passe = false
	Engine.time_scale = _allure_d_avant
	_relancer_le_monde()
	_muet_encore = float(reglages["muet_apres_s"])
	_noter("%s : finie en %.1f s%s" % [_nom, _reel, " (arrêtée par le filet)" if _scene_de(_hote) != "" else ""])
	_oublier()


# Trente secondes de bruits en une seule : on ne les entend pas.
func _couper_le_son() -> void:
	for nom: String in reglages["bus_muets"]:
		var bus := AudioServer.get_bus_index(nom)
		if bus >= 0 and not AudioServer.is_bus_mute(bus):
			AudioServer.set_bus_mute(bus, true)
			_muets.append(bus)


func _rendre_le_son() -> void:
	for bus in _muets:
		AudioServer.set_bus_mute(bus, false)
	_muets.clear()


func _suivre_le_voile(reel: float) -> void:
	_voile.color.a = move_toward(_voile.color.a, 1.0 if passe else 0.0,
		reel / float(reglages["voile_vient_s" if passe else "voile_part_s"]))
	_voile.visible = _voile.color.a > 0.0  # transparent mais visible, il serait dessiné sur tout l'écran
	if not passe and not _muets.is_empty():
		_muet_encore -= reel
		if _muet_encore <= 0.0:
			_rendre_le_son()


func _dessiner() -> void:
	_rond.draw_arc(Vector2.ZERO, RAYON, 0.0, TAU, 48, Color(0, 0, 0, 0.45), 6.0, true)
	_rond.draw_arc(Vector2.ZERO, RAYON, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
	if part > 0.0:
		_rond.draw_arc(Vector2.ZERO, RAYON, -PI / 2.0, -PI / 2.0 + TAU * part, 48, Color(1.0, 0.9, 0.65), 4.0, true)


func _noter(texte: String) -> void:
	get_node("/root/Debug").noter("scene", texte)
