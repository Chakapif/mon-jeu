extends Node
## =============================================================================
## silence.gd — Se figer quand le tonnerre se tait (« un, deux, trois, soleil »)
## =============================================================================
## Le tonnerre gronde : on court. Il baisse, et la lumière avec lui : il est temps
## de s'arrêter. Il se tait : qui bouge encore est entendu (signal entendu).
## [member force] va de 1 (gronde) à 0 (silence) : le son et la lumière la suivent.

signal entendu(joueur: Node3D)

enum Temps { GRONDE, BAISSE, SILENCE }

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const GRONDEMENT := "res://assets/sons/rpg/stones_03.ogg"

var joueurs: Array = []
var temps := Temps.GRONDE
var force := 1.0

var _r: Dictionary = Formes.reglages()["phase_circuit"]["silence"]
var _reste := 0.0
var _rang := 0
var _avant := {}  # joueur -> position à l'image d'avant
var _pris: Array = []
var _lecteur: AudioStreamPlayer


func _ready() -> void:
	_reste = _duree_du_grondement()
	_lecteur = AudioStreamPlayer.new()
	if ResourceLoader.exists(GRONDEMENT):
		_lecteur.stream = load(GRONDEMENT)
	if AudioServer.get_bus_index("Bruitages") >= 0:
		_lecteur.bus = &"Bruitages"
	_lecteur.pitch_scale = 0.4
	_lecteur.finished.connect(_lecteur.play)
	add_child(_lecteur)
	_lecteur.play()


func silencieux() -> bool:
	return temps == Temps.SILENCE


func _duree_du_grondement() -> float:
	var durees: Array = _r["gronde_s"]
	_rang += 1
	return float(durees[(_rang - 1) % durees.size()])


func _physics_process(delta: float) -> void:
	_reste -= delta
	match temps:
		Temps.GRONDE:
			force = minf(force + delta * 3.0, 1.0)
			if _reste <= 0.0:
				temps = Temps.BAISSE
				_reste = float(_r["baisse_s"])
		Temps.BAISSE:
			force = clampf(_reste / float(_r["baisse_s"]), 0.0, 1.0)
			if _reste <= 0.0:
				temps = Temps.SILENCE
				_reste = float(_r["silence_s"])
				_pris.clear()
		Temps.SILENCE:
			force = 0.0
			_ecouter(delta)
			if _reste <= 0.0:
				temps = Temps.GRONDE
				_reste = _duree_du_grondement()
	_lecteur.volume_db = linear_to_db(maxf(force, 0.001))
	for joueur: Node3D in joueurs:
		if is_instance_valid(joueur):
			_avant[joueur] = joueur.global_position


# Une fois par silence et par joueur.
func _ecouter(delta: float) -> void:
	for joueur: Node3D in joueurs:
		if not is_instance_valid(joueur) or joueur in _pris or not _avant.has(joueur):
			continue
		if joueur.global_position.distance_to(_avant[joueur]) / delta > float(_r["bouge_ms"]):
			_pris.append(joueur)
			entendu.emit(joueur)
