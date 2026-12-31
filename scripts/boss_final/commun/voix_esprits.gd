class_name VoixEsprits
extends Node
## =============================================================================
## voix_esprits.gd — Les esprits expliquent les erreurs, à voix haute
## =============================================================================
##     voix.dire("air", "chute", 1)
## [fois] 1, 2, ou 3 et plus : trois indices de plus en plus clairs. Punitions
## l'appelle toute seule à chaque erreur : un module n'a rien à faire.
##
## Une seule voix à la fois. Un esprit pas encore acquis (erreur majeure) coupe la
## parole à un esprit acquis ; sinon la phrase en cours finit et l'autre se tait.
## Jamais deux fois de suite la même phrase : redite, l'indice d'avant la remplace.
## Pas de fichier : silence. Ce qui est dit s'écrit sous l'image tant qu'elle parle
## (phrases_esprits.json). Elle se tait à la mort du joueur, en quittant le combat, et
## attend pendant la pause.
##
## Les sons viendront à la fin. En attendant, chaque phrase laisse son nom au journal
## de partie (--debug) : « voix prévue : air/chute_1 ».

## Une phrase commence vraiment (fichier trouvé).
signal phrase_dite(esprit: String, erreur: String, indice: int)

const INDICES := 3
const EXTENSIONS := ["ogg", "wav", "mp3"]
const BUS_BAISSES := ["Musique", "Bruitages", "Ambiance"]

## Les éléments posés dans le Néant (tenu à jour par punitions.gd).
var acquis: Array = []

var _lecteur: AudioStreamPlayer
var _majeure := false  # celle qu'on entend
var _baisses := []     # [bus, effet]
var _derniere := ""    # la dernière phrase dite : esprit/erreur_indice
var _sous_titre: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE  # la pause l'arrête, même sous un combat qui tourne toujours
	_lecteur = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Voix") >= 0:
		_lecteur.bus = &"Voix"
	_lecteur.volume_db = float(_reglage("volume_db"))
	_lecteur.finished.connect(_rendre_le_son)
	add_child(_lecteur)
	_poser_le_sous_titre()
	var joueur := get_node_or_null("/root/Joueur")
	if joueur != null and "personnage" in joueur and joueur.personnage != null:
		joueur.personnage.pv_change.connect(_sur_pv)


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	if parle():
		Punitions.noter("voix coupée : le joueur est mort")
	taire()


func _notification(quoi: int) -> void:
	if _sous_titre == null:
		return
	if quoi == NOTIFICATION_PAUSED:
		_lecteur.stream_paused = true
		_sous_titre.visible = false
	elif quoi == NOTIFICATION_UNPAUSED:
		_lecteur.stream_paused = false
		_sous_titre.visible = _lecteur.stream != null


func _exit_tree() -> void:
	taire()


func dire(esprit: String, erreur: String, fois: int) -> void:
	var majeure := not esprit in acquis
	if _lecteur == null or parle() and (_majeure or not majeure):
		return
	var indice := clampi(fois, 1, INDICES)
	Punitions.noter("voix prévue : %s/%s_%d" % [esprit, erreur, indice])
	var trouve := _flux(esprit, erreur, indice)
	var dit := indice  # celui qu'on attendait, même si c'est le précédent qu'on entend
	if not trouve.is_empty() and _cle(esprit, erreur, trouve[1]) == _derniere:
		# Déjà dite juste avant : celle d'avant, ou celle d'après pour la première ; sinon rien.
		trouve = _flux(esprit, erreur, trouve[1] - 1 if trouve[1] > 1 else 2)
		if not trouve.is_empty() and _cle(esprit, erreur, trouve[1]) == _derniere:
			trouve = []
		Punitions.noter("voix : %s, pas deux fois de suite : %s" % [_derniere, "rien" if trouve.is_empty() else "l'indice %d" % trouve[1]])
		dit = 0 if trouve.is_empty() else trouve[1]
	if trouve.is_empty():
		return
	taire()
	_majeure = majeure
	_derniere = _cle(esprit, erreur, trouve[1])
	_lecteur.stream = trouve[0]
	_lecteur.play()
	_baisser_le_reste()
	_ecrire(esprit, erreur, trouve[1])
	phrase_dite.emit(esprit, erreur, dit)


static func _cle(esprit: String, erreur: String, indice: int) -> String:
	return "%s/%s_%d" % [esprit, erreur, indice]


func parle() -> bool:
	return _lecteur != null and _lecteur.playing


## La phrase est coupée net (l'élément de cet esprit vient d'être détruit).
func taire() -> void:
	if _lecteur != null:
		_lecteur.stop()
		_lecteur.stream = null
	_rendre_le_son()


## Ce qui s'écrit sous l'image pendant qu'elle parle ; vide : rien.
func sous_titre() -> String:
	return _sous_titre.text if _sous_titre != null and _sous_titre.visible else ""


func _reglage(nom: String) -> Variant:
	return ReglagesBossFinal.lire("commun")["voix"][nom]


# Sans indice à ce niveau, le précédent vaut mieux que le silence : [le son, son indice].
func _flux(esprit: String, erreur: String, indice: int) -> Array:
	for i in range(indice, 0, -1):
		for extension: String in EXTENSIONS:
			var chemin := "%s/%s/%s_%d.%s" % [_reglage("dossier"), esprit, erreur, i, extension]
			if ResourceLoader.exists(chemin):
				return [load(chemin) as AudioStream, i]
	return []


# Sous l'image, au-dessus des phrases de l'histoire (histoire.gd) : elles ne s'écrasent pas.
func _poser_le_sous_titre() -> void:
	var toile := CanvasLayer.new()
	toile.layer = 20
	add_child(toile)
	_sous_titre = Label.new()
	_sous_titre.name = "SousTitre"
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sous_titre.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sous_titre.offset_left = -420.0
	_sous_titre.offset_right = 420.0
	_sous_titre.offset_top = -240.0
	_sous_titre.offset_bottom = -180.0
	_sous_titre.add_theme_font_size_override("font_size", 20)
	_sous_titre.add_theme_color_override("font_shadow_color", Color.BLACK)
	_sous_titre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sous_titre.visible = false
	toile.add_child(_sous_titre)


func _ecrire(esprit: String, erreur: String, indice: int) -> void:
	var phrases: Dictionary = ReglagesBossFinal.lire("phrases_esprits")
	var trois: Array = phrases.get(esprit, {}).get(erreur, [])
	if trois.size() < indice or _sous_titre == null:
		return
	_sous_titre.text = "%s — %s" % [phrases["noms"].get(esprit, esprit), trois[indice - 1]]
	_sous_titre.visible = true


# Un effet ajouté à chaque bus : les volumes réglés par le joueur ne changent pas.
func _baisser_le_reste() -> void:
	for nom: String in BUS_BAISSES:
		var bus := AudioServer.get_bus_index(nom)
		if bus < 0:
			continue
		var effet := AudioEffectAmplify.new()
		AudioServer.add_bus_effect(bus, effet)
		_baisses.append([nom, effet])
		create_tween().tween_property(effet, "volume_db", float(_reglage("baisse_db")), float(_reglage("fondu_s")))


func _rendre_le_son() -> void:
	if _sous_titre != null:
		_sous_titre.visible = false
	for baisse in _baisses:
		var bus := AudioServer.get_bus_index(baisse[0])
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == baisse[1]:
				AudioServer.remove_bus_effect(bus, i)
	_baisses.clear()
