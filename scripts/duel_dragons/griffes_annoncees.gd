extends Node
## =============================================================================
## griffes_annoncees.gd — Les griffes de Cethiel, espacées et annoncées
## =============================================================================
## Dans le combat à deux, un coup de griffe coûte autant qu'une erreur mineure : il ne
## tombe donc plus en rafale. Elle lève la patte, la zone paraît, puis elle frappe.
## Portée, angle et gestes restent ceux de boss_griffes.gd ; « griffes » de
## duel_dragons.json donne le rythme.

var duel: Node                # duel_dragons.gd
var _attente := 0.0
var _annonce := 0.0           # secondes avant le coup ; 0 : aucun en cours
var _zone: Node3D


func en_cours() -> bool:
	return _annonce > 0.0


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	var boss: Node3D = duel.cethiel
	if not duel.est_la("cethiel") or boss.phase != boss.Phase.PAUSE:
		_renoncer()
		return
	var griffes: Node = boss.get_node("Griffes")
	if _annonce > 0.0:
		_annonce -= delta
		if _annonce <= 0.0:
			_lacher_les_griffes()
			boss._journal("griffes, joueur %s" % ("touché" if duel.coups.frapper("cethiel", "griffes", griffes.a_portee) else "manqué"))
	elif _attente <= 0.0 and duel.joueur.get_node("CombatJoueur").est_vivant() \
			and griffes.a_portee(duel.joueur.global_position) \
			and boss.distance_bord(duel.joueur.global_position) > -0.5:  # sous son ventre (au bord de l'eau) : le coup de pied
		_annonce = duel.reglages["griffes"]["annonce_s"]
		_attente = duel.reglages["griffes"]["intervalle_s"]
		griffes._montrer(boss)
		_zone = duel.annoncer("griffes", _tour(boss, griffes), _annonce)


# Le bord de ce qui est touché : jusqu'à « portee_m » de son corps, dans l'angle.
func _tour(boss: Node3D, griffes: Node) -> PackedVector3Array:
	var demi := deg_to_rad(float(griffes.reglages["angle_deg"]) / 2.0)
	var tour := PackedVector3Array([boss.global_position])
	for i in 13:
		var sens: Vector3 = boss.avant().rotated(Vector3.UP, lerpf(-demi, demi, i / 12.0))
		var loin := 0.0
		while boss.distance_bord(boss.global_position + sens * (loin + 0.25)) <= float(griffes.reglages["portee_m"]):
			loin += 0.25
		tour.append(boss.global_position + sens * loin)
	return tour


# Le coup part : le dessin en relief ouvre ses sillons et s'efface seul.
func _lacher_les_griffes() -> void:
	if is_instance_valid(_zone) and _zone.has_method("frapper"):
		_zone.frapper()
		_zone = null
	_renoncer()


func _renoncer() -> void:
	_annonce = 0.0
	if is_instance_valid(_zone):
		if _zone.has_method("lacher"):
			_zone.lacher()
		else:
			_zone.queue_free()
	_zone = null
