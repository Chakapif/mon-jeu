extends Node
## =============================================================================
## nuit.gd — Quête 2 : la nuit tombe sur la forteresse, le jour se lève après la vague
## =============================================================================
## Enfant de acte1a.gd. La carte n'a pas d'heure : on baisse le soleil (le nœud « Sun »),
## la lumière ambiante et la luminosité de l'environnement tant que l'histoire en est aux
## étapes de « quand » (data/essai/histoire/acte1a.json, clé « nuit »), puis on les rend.
## Au journal : quand elle tombe, quand le jour se lève.

const VEILLE_S := 0.5

var acte: Node  # acte1a.gd
var reglages: Dictionary
var tombee := false
var _veille := 0.0
var _soleil: DirectionalLight3D
var _monde: Environment
var _jour := {}  # les valeurs d'avant la nuit
var _tween: Tween


func _process(delta: float) -> void:
	_veille -= delta
	if _veille > 0.0:
		return
	_veille = VEILLE_S
	var voulue := _voulue()
	if voulue == tombee:
		return
	if not _trouver():
		return
	tombee = voulue
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	var duree := float(reglages["tombe_s"] if voulue else reglages["leve_s"])
	for cle: String in _jour:
		var cible: float = _jour[cle] * (float(reglages["part"][cle]) if voulue else 1.0)
		_tween.tween_property(_soleil if cle == "light_energy" else _monde, cle, cible, duree)
	acte.noter("nuit : %s" % ("elle tombe sur la forteresse" if voulue else "le jour se lève"))


# Retirée en pleine nuit, la carte restant là (relever_sur_place.gd) : le jour est rendu tel qu'il était.
func _exit_tree() -> void:
	if _tween != null:
		_tween.kill()
	if is_instance_valid(_soleil) and _monde != null:
		for cle: String in _jour:
			(_soleil if cle == "light_energy" else _monde).set(cle, _jour[cle])


func _trouver() -> bool:
	if _soleil != null and is_instance_valid(_soleil):
		return true
	var carte := get_tree().current_scene
	if carte == null:
		return false
	_soleil = carte.get_node_or_null("Sun") as DirectionalLight3D
	var monde := carte.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _soleil == null or monde == null or monde.environment == null:
		_soleil = null
		return false
	_monde = monde.environment
	_jour = {"light_energy": _soleil.light_energy, "ambient_light_energy": _monde.ambient_light_energy}
	if _monde.adjustment_enabled:
		_jour["adjustment_brightness"] = _monde.adjustment_brightness
	return true


func _voulue() -> bool:
	var d = acte.deroulement()
	if d == null:
		return false
	var quand: Dictionary = reglages["quand"]
	var quete := str(d.quete_en_cours().get("id", ""))
	return quand.has(quete) and str(d.etape_en_cours().get("id", "")) in quand[quete]
