extends Node3D
## =============================================================================
## tonnerre.gd — Sa mort : l'éclair d'abord, le tonnerre bien après
## =============================================================================
## Son énergie fait le tour du fil, de plus en plus vite, et il rapetisse jusqu'à
## une étincelle. Un éclair blanc, sans aucun bruit. Le noir et le silence. Puis le
## tonnerre arrive en retard et souffle les nuages.
##
## Confort (épilepsie) : un SEUL éclair d'écran, qui monte et descend sans à-coup.
## Le silence est un effet posé sur le bus général : le volume choisi par le joueur
## n'est pas touché.

## L'écran est tout noir : c'est le moment de changer le décor.
signal au_noir
## Le tonnerre arrive enfin, et l'image avec lui.
signal tonne
signal finie

enum Temps { TOURS, MONTEE, BLANC, VERS_LE_NOIR, NOIR, RETOUR, FINI }

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const MUET_DB := -80.0

var temps := Temps.TOURS
var elementaire: Node3D
var fil: MeshInstance3D

var _r: Dictionary = Formes.reglages()["mort"]
var _passe := 0.0
var _tour := 0
var _voile: ColorRect
var _boule: Node3D
var _silence: AudioEffectAmplify


func _ready() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 40
	_voile = ColorRect.new()
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.color = Color(1, 1, 1, 0)
	calque.add_child(_voile)
	add_child(calque)
	_boule = Node3D.new()
	_boule.top_level = true
	add_child(_boule)
	var grain := SphereMesh.new()
	grain.radius = 0.5
	grain.height = 1.0
	_boule.add_child(Formes.maille(grain, Formes.lumineuse(Formes.couleur("case"))))
	var lampe := OmniLight3D.new()
	lampe.omni_range = 14.0
	_boule.add_child(lampe)


func _exit_tree() -> void:
	_rendre_le_son()


## Couleur du voile, pour les tests.
func voile() -> Color:
	return _voile.color


func muet() -> bool:
	return _silence != null


func _process(delta: float) -> void:
	_passe += delta
	match temps:
		Temps.TOURS:
			_faire_le_tour()
		Temps.MONTEE:
			_voile.color.a = float(_r["force_du_blanc"]) * minf(_passe / float(_r["montee_s"]), 1.0)
			_ensuite("montee_s", Temps.BLANC)
		Temps.BLANC:
			_ensuite("blanc_s", Temps.VERS_LE_NOIR)
		Temps.VERS_LE_NOIR:
			var part := minf(_passe / float(_r["vers_le_noir_s"]), 1.0)
			var gris := 1.0 - part
			_voile.color = Color(gris, gris, gris, lerpf(float(_r["force_du_blanc"]), 1.0, part))
			if _ensuite("vers_le_noir_s", Temps.NOIR):
				au_noir.emit()
		Temps.NOIR:
			if _ensuite("noir_s", Temps.RETOUR):
				_tonner()
		Temps.RETOUR:
			_voile.color.a = 1.0 - minf(_passe / float(_r["retour_s"]), 1.0)
			if _ensuite("retour_s", Temps.FINI):
				finie.emit()


func _ensuite(duree: String, suivant: Temps) -> bool:
	if _passe < float(_r[duree]):
		return false
	_passe = 0.0
	temps = suivant
	return true


func _faire_le_tour() -> void:
	var durees: Array = _r["tours_s"]
	var part := _passe / float(durees[_tour])
	if is_instance_valid(fil):
		_boule.global_position = fil.point_a(fil.longueur() * minf(part, 1.0)) + Vector3.UP * 0.6
	if is_instance_valid(elementaire):
		elementaire.rapetisser(1.0 - (_tour + minf(part, 1.0)) / durees.size())
	if part < 1.0:
		return
	_passe = 0.0
	_tour += 1
	if _tour < durees.size():
		return
	_boule.hide()
	if is_instance_valid(elementaire):
		elementaire.montrer(false)
	_faire_silence()
	temps = Temps.MONTEE


func _faire_silence() -> void:
	_silence = AudioEffectAmplify.new()
	_silence.volume_db = MUET_DB
	AudioServer.add_bus_effect(0, _silence)


func _rendre_le_son() -> void:
	if _silence == null:
		return
	for i in range(AudioServer.get_bus_effect_count(0) - 1, -1, -1):
		if AudioServer.get_bus_effect(0, i) == _silence:
			AudioServer.remove_bus_effect(0, i)
	_silence = null


func _tonner() -> void:
	_rendre_le_son()
	Formes.son(self, "tonnerre", global_position)
	Formes.son(self, "choc", global_position)
	tonne.emit()
