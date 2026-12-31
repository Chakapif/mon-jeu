extends Node
## =============================================================================
## cris_du_chef.gd — Un chef crie ses ordres : en entrant, et quand il charge
## =============================================================================
## Posé par ennemi.gd sur ceux dont la fiche (pnjs.json) a des « cris » :
##   "cris": {"entree": {"apres_s": 1.8, "dits": [{"son": "…", "texte": "…"}, …]},
##            "charge": {"dits": [...]}}
## « son » : un évènement de sons.json ou de sons_provisoires.json, joué depuis le chef ;
## « texte » : son sous-titre. L'entrée part quand il arrive dans le monde (après apres_s),
## la charge au début de chaque charge (charge_parable.gd, « commence »).
##
## Une seule voix de chef à la fois : tant qu'un autre parle, celui-ci se tait. Le son et le
## sous-titre s'arrêtent à sa mort, quand il quitte le monde, et pendant la pause. Un son
## absent (couche provisoire éteinte) : ni voix ni sous-titre.
## Au journal : « [cri] <id> : « texte » ».

const NOM := "CrisDuChef"
const GROUPE := &"cris_de_chefs"
const MARGE_S := 0.4  # le sous-titre reste un peu après la voix

var reglages := {}
var _ennemi: Node3D
var _lecteur: AudioStreamPlayer3D
var _calque: CanvasLayer
var _sous_titre: Label
var _texte := ""
var _reste := 0.0


## Appelé par ennemi.gd. Sans cris dans sa fiche : rien.
static func poser(ennemi: Node) -> void:
	if ennemi.donnees.get("cris", {}).is_empty():
		return
	var cris: Node = (load("res://scripts/cris_du_chef.gd") as GDScript).new()
	cris.name = NOM
	ennemi.add_child(cris)


## Celui qui parle en ce moment, ou null.
static func qui_parle(arbre: SceneTree) -> Node:
	for cris: Node in arbre.get_nodes_in_group(GROUPE):
		if cris.parle():
			return cris
	return null


func _ready() -> void:
	_ennemi = get_parent()
	reglages = _ennemi.donnees["cris"]
	add_to_group(GROUPE)
	_lecteur = AudioStreamPlayer3D.new()
	_lecteur.name = "Voix"
	_ennemi.add_child.call_deferred(_lecteur)  # sa voix suit sa tête
	_calque = CanvasLayer.new()
	_calque.layer = 5
	add_child(_calque)
	_sous_titre = Label.new()
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sous_titre.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sous_titre.offset_left = -420.0
	_sous_titre.offset_right = 420.0
	_sous_titre.offset_top = -230.0
	_sous_titre.offset_bottom = -180.0
	_sous_titre.add_theme_font_size_override("font_size", 22)
	_sous_titre.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	_sous_titre.add_theme_color_override("font_outline_color", Color.BLACK)
	_sous_titre.add_theme_constant_override("outline_size", 6)
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_titre.visible = false
	_calque.add_child(_sous_titre)
	_ennemi.mort.connect(taire.bind("sa mort"))
	var charge := _ennemi.get_node_or_null("ChargeParable")
	if charge != null and reglages.has("charge"):
		charge.commence.connect(func(_variante: String) -> void: crier("charge"))
	if reglages.has("entree"):
		var attente := float(reglages["entree"].get("apres_s", 0.0))
		get_tree().create_timer(attente, false).timeout.connect(func() -> void:
			if is_inside_tree():
				crier("entree"))


func _exit_tree() -> void:
	taire("il quitte le monde")


func _notification(quoi: int) -> void:
	# La pause arrête aussi le sous-titre ; le son, lui, s'arrête avec l'arbre.
	if quoi == NOTIFICATION_PAUSED and _sous_titre != null:
		_sous_titre.visible = false
	elif quoi == NOTIFICATION_UNPAUSED and _sous_titre != null:
		_sous_titre.visible = parle()


func parle() -> bool:
	return _reste > 0.0


## Il crie l'un des dits de ce moment. Faux s'il ne peut pas : mort, un autre chef parle, pas de son.
func crier(moment: String) -> bool:
	if not reglages.has(moment) or not _ennemi.est_vivant() or not is_instance_valid(_lecteur):
		return false
	var autre := qui_parle(get_tree())
	if autre != null:
		return false
	var dits: Array = reglages[moment]["dits"]
	var dit: Dictionary = dits.pick_random()
	var sons := get_node_or_null("/root/Sons")
	var fiche: Dictionary = sons.evenements.get(dit["son"], {}) if sons != null else {}
	var fichiers: Array = fiche.get("fichiers", [])
	var flux: AudioStream = sons.obtenir_flux(fichiers.pick_random()) if not fichiers.is_empty() else null
	if flux == null:
		return false
	_lecteur.stream = flux
	_lecteur.bus = fiche.get("bus", "Voix")
	_lecteur.volume_db = float(fiche.get("volume_db", 0.0))
	_lecteur.max_distance = float(fiche.get("portee", 80.0))
	_lecteur.unit_size = _lecteur.max_distance / 4.0
	_lecteur.position = Vector3.UP * 2.0
	_lecteur.play()
	_texte = dit["texte"]
	_reste = flux.get_length() + MARGE_S
	_sous_titre.text = "%s : « %s »" % [_ennemi.donnees.get("nom", "Le chef"), _texte]
	_sous_titre.visible = true
	_noter("%s : « %s »" % [moment, _texte])
	return true


func taire(pourquoi := "") -> void:
	if not parle():
		return
	_reste = 0.0
	if is_instance_valid(_lecteur):
		_lecteur.stop()
	if _sous_titre != null:
		_sous_titre.visible = false
	_noter("se tait : %s" % pourquoi)


func _process(delta: float) -> void:
	if _reste <= 0.0:
		return
	_reste -= delta
	if _reste <= 0.0:
		_sous_titre.visible = false


func _noter(texte: String) -> void:
	var debug := get_node_or_null("/root/Debug")
	if debug != null:
		debug.noter("cri", "%s %s" % [debug.id_de(_ennemi) if debug.has_method("id_de") else _ennemi.name, texte])
