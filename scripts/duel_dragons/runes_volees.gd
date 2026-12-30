extends Node3D
## =============================================================================
## runes_volees.gd — Les runes prises à Cethiel, qui tournent autour de leur voleur
## =============================================================================
## Enfant du voleur (dragonnet.gd, infernal_de_cethiel.gd). Une par une ; à « runes_max », il
## les lui rend toutes d'un coup : la salve dorée part. Réglages : « runes_… » de la fiche.

var nombre := 0            ## encore sur lui
var _duel: Node            # duel_dragons.gd
var _fiche: Dictionary
var _runes: Array[Node3D] = []
var _tour := 0.0


func preparer(voleur: Node3D, duel: Node, fiche: Dictionary) -> void:
	name = "RunesVolees"
	_duel = duel
	_fiche = fiche
	voleur.add_child(self)


func tourner(delta: float) -> void:
	_tour += delta * 3.0
	for i in _runes.size():
		var ou := Vector3.UP * float(_fiche["runes_haut_m"]) \
				+ Vector3.FORWARD.rotated(Vector3.UP, TAU * i / _runes.size() + _tour) * float(_fiche["runes_loin_m"])
		# Elle vient de leur mère, d'où qu'il soit : on la voit traverser.
		_runes[i].position = _runes[i].position.move_toward(ou, float(_fiche.get("runes_m_s", INF)) * delta)


func prendre() -> void:
	var siennes: Node = _duel.cethiel.get_node_or_null("Runes")
	if siennes == null:
		return
	nombre += 1
	var modele: Node3D = siennes._runes[(nombre - 1) % siennes._runes.size()]
	var rune: Node3D = modele.duplicate()
	add_child(rune)
	if _fiche.has("runes_m_s"):
		rune.global_position = modele.global_position
	rune.scale = Vector3.ONE * float(_fiche["runes_taille"])
	_faire_luire(rune)
	_runes.append(rune)
	_duel.attaques._jouer_son("rune_allumee", global_position)
	_duel.noter("le voleur prend une rune : %d" % nombre)
	if nombre >= int(_fiche["runes_max"]):
		siennes.allumees = siennes._runes.size()  # il les rend toutes, d'un coup : la salve dorée part
		_duel.noter("le voleur jette ses runes")
		vider()


# Volée, elle rougeoie et traîne des braises derrière elle : on voit qu'elle est à lui, plus à sa mère.
func _faire_luire(rune: Node3D) -> void:
	var corps: MeshInstance3D = rune.get_child(0)
	corps.material_override = corps.material_override.duplicate()
	corps.material_override.set_shader_parameter("chaud", 2.4)
	var halo: MeshInstance3D = rune.get_child(1)
	halo.visible = true
	halo.scale = Vector3.ONE * 0.7
	var braises: CPUParticles3D = rune.get_child(2)
	braises.local_coords = false
	braises.amount = 24
	braises.lifetime = 0.6
	braises.gravity = Vector3.ZERO
	braises.initial_velocity_min = 0.0
	braises.initial_velocity_max = 0.15
	braises.emitting = true


func vider() -> void:
	nombre = 0
	for rune in _runes:
		rune.queue_free()
	_runes.clear()
