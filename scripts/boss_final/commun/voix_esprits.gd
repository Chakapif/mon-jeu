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
## Pas de fichier : silence. Rien ne s'écrit à l'écran.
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


func _ready() -> void:
	_lecteur = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("Voix") >= 0:
		_lecteur.bus = &"Voix"
	_lecteur.volume_db = float(_reglage("volume_db"))
	_lecteur.finished.connect(_rendre_le_son)
	add_child(_lecteur)


func _exit_tree() -> void:
	taire()


func dire(esprit: String, erreur: String, fois: int) -> void:
	var majeure := not esprit in acquis
	if _lecteur == null or parle() and (_majeure or not majeure):
		return
	var indice := clampi(fois, 1, INDICES)
	Punitions.noter("voix prévue : %s/%s_%d" % [esprit, erreur, indice])
	var flux := _flux(esprit, erreur, indice)
	if flux == null:
		return
	taire()
	_majeure = majeure
	_lecteur.stream = flux
	_lecteur.play()
	_baisser_le_reste()
	phrase_dite.emit(esprit, erreur, indice)


func parle() -> bool:
	return _lecteur != null and _lecteur.playing


## La phrase est coupée net (l'élément de cet esprit vient d'être détruit).
func taire() -> void:
	if _lecteur != null:
		_lecteur.stop()
		_lecteur.stream = null
	_rendre_le_son()


func _reglage(nom: String) -> Variant:
	return ReglagesBossFinal.lire("commun")["voix"][nom]


# Sans indice à ce niveau, le précédent vaut mieux que le silence.
func _flux(esprit: String, erreur: String, indice: int) -> AudioStream:
	for i in range(indice, 0, -1):
		for extension: String in EXTENSIONS:
			var chemin := "%s/%s/%s_%d.%s" % [_reglage("dossier"), esprit, erreur, i, extension]
			if ResourceLoader.exists(chemin):
				return load(chemin) as AudioStream
	return null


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
	for baisse in _baisses:
		var bus := AudioServer.get_bus_index(baisse[0])
		for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
			if AudioServer.get_bus_effect(bus, i) == baisse[1]:
				AudioServer.remove_bus_effect(bus, i)
	_baisses.clear()
