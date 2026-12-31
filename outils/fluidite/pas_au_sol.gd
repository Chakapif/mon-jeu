extends SceneTree
## =============================================================================
## pas_au_sol.gd — Ce que coûte un pas d'ennemi au grand siège, selon l'endroit et la façon de toucher le sol
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/pas_au_sol.gd
## Un soldat marche sur le même trajet, plusieurs fois par façon, DANS UN ORDRE MÉLANGÉ : une façon qui fait perdre
## le sol au soldat rend les suivantes faussement rapides. Avant chaque trajet, il est reposé et a retrouvé le sol.
## « touche » : la part des pas où il touche le sol sans devoir être recollé. « finit » : où il arrive, pour voir si
## une façon plus rapide marche pareil.

const Cartes := preload("res://scripts/cartes.gd")
const PAS := 60
const FOIS := 15
const VITESSE := 5.6
## nom : [départ, direction]. Les créneaux du second mur sont à z = 46, ceux du premier à z = 0.
const TRAJETS := {
	"plat, loin de tout créneau": [Vector3(-9, 7.3, 64), Vector3(1, 0, 0)],
	"plat, en bas, loin des créneaux": [Vector3(-10.6, 0.3, 36), Vector3(0, 0, -1)],
	"sur le premier mur, le long des créneaux": [Vector3(-20, 9.4, -1.2), Vector3(1, 0, 0)],
	"montée du parvis": [Vector3(-10.3, 0.4, 50), Vector3(0, 0, 1)],
}
const CRENEAUX := 256

var _soldat: CharacterBody3D
var _masque := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(5)
	root.get_node("Sauvegarde").actif = false
	change_scene_to_file(Cartes.CARTES["grand_siege"]["scene"])
	for i in 3600:
		await physics_frame
		if current_scene != null and current_scene.is_node_ready():
			break
	for i in 120:
		await physics_frame
	_soldat = current_scene.nuit.creer_un_soldat(Vector3(-9, 7.5, 64), "essai")
	_soldat.set_physics_process(false)
	_masque = _soldat.collision_mask
	for i in 5:
		await physics_frame
	print("MOTEUR physique : %s ; marge %.4f m, recolle %.2f m" % [ProjectSettings.get_setting("physics/3d/physics_engine"),
		_soldat.safe_margin, _soldat.floor_snap_length])
	var facons := ["comme aujourd'hui", "sans les créneaux", "sans recolle", "posé d'un millimètre"]
	for trajet: String in TRAJETS:
		var notes := {}
		for facon: String in facons:
			notes[facon] = {"us": [], "touche": 0.0, "sol": 0.0, "finit": Vector3.ZERO}
		var ordre := []
		for i in FOIS:
			ordre.append_array(facons)
		ordre.shuffle()
		for facon: String in ordre:
			_marcher(TRAJETS[trajet], facon, notes[facon])
		for facon: String in facons:
			var n: Dictionary = notes[facon]
			var us: Array = n["us"]
			us.sort()
			print("PAS %-42s %-22s %4.0f us par pas (de %.0f à %.0f) ; touche %3.0f %%, au sol %3.0f %%, finit %s" % [trajet, facon,
				us[us.size() / 2], us[0], us[-1], 100.0 * n["touche"] / FOIS, 100.0 * n["sol"] / FOIS, (n["finit"] as Vector3).snappedf(0.001)])
	quit()


func _marcher(trajet: Array, facon: String, note: Dictionary) -> void:
	_soldat.collision_mask = _masque
	_soldat.global_position = trajet[0]
	for i in 60:  # il tombe et retrouve le sol
		_soldat.velocity = Vector3(0, -2, 0)
		_soldat.move_and_slide()
	if not _soldat.is_on_floor():
		print("PAS ", facon, " : pas de sol au départ, trajet perdu en ", _soldat.global_position)
	var recolle := _soldat.floor_snap_length
	if facon == "sans les créneaux":
		_soldat.collision_mask = _masque & ~CRENEAUX
	elif facon == "sans recolle":
		_soldat.floor_snap_length = 0.0
	var touche := 0
	var sol := 0
	var temps := 0
	for i in PAS:
		_soldat.velocity = Vector3(trajet[1]) * VITESSE + (Vector3.ZERO if _soldat.is_on_floor() else Vector3(0, _soldat.velocity.y - 9.8 / 60.0, 0))
		var depart := Time.get_ticks_usec()
		if facon == "posé d'un millimètre" and _soldat.is_on_floor() and _soldat.get_slide_collision_count() == 0:
			_soldat.global_position.y -= _soldat.safe_margin
		_soldat._faire_son_pas()
		temps += Time.get_ticks_usec() - depart
		touche += int(_soldat.get_slide_collision_count() > 0)
		sol += int(_soldat.is_on_floor())
	_soldat.floor_snap_length = recolle
	note["us"].append(temps / float(PAS))
	note["touche"] += touche / float(PAS)
	note["sol"] += sol / float(PAS)
	note["finit"] = _soldat.global_position
