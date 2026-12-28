extends Node3D
## =============================================================================
## petits_vers.gd — Les petits du Ver, sur son dos : ils barrent, puis poursuivent
## =============================================================================
## Ils ne font que mordre : on passe à travers eux, ils ne retiennent personne
## devant la vague. Ceux qu'on n'a pas tués s'accumulent jusqu'à la tête et restent
## pendant l'examen. Réglages : terre.json, « dos », « petits_vers ».

const PetitVer := preload("res://scripts/boss_final/terre/petit_ver.gd")
## Où ils tiennent : au-delà, son dos est trop raide.
const BORD := 3.0
const EN_TRAVERS := 3.5  # m/s

var vers: Array = []

var _dos: Node3D
var _reglages: Dictionary
var _entre_morsures := 0.0
var _vie := 0


func preparer(dos: Node3D) -> void:
	_dos = dos
	_reglages = dos.reglages["petits_vers"]


func vider() -> void:
	for ver in vers:
		if is_instance_valid(ver):
			ver.queue_free()
	vers.clear()


func vivants() -> Array:
	return vers.filter(func(v) -> bool: return is_instance_valid(v) and v.est_vivant())


## Ils sortent à [param distance] mètres de la queue, côte à côte.
func sortir(distance: float) -> void:
	var nombre := mini(int(_reglages["par_sortie"]), int(_reglages["au_plus"]) - vivants().size())
	if _vie == 0:
		_vie = maxi(ExamenDegats.vie_pour(self, float(_reglages["vie_s"])), 1)
	for i in nombre:
		var ver := PetitVer.new(_vie)
		ver.distance = distance
		ver.ecart = (i - (nombre - 1) / 2.0) * 2.2
		add_child(ver)
		ver.placer(_dos.repere_du_dos(distance, ver.ecart), -1.0, 0.0)
		ver.reset_physics_interpolation()
		ver.mort.connect(func() -> void: _dos.plateforme.noter("petit ver tué, %d encore là" % vivants().size()))
		# On le vise et on le frappe comme les autres, mais il ne bloque personne.
		for joueur: CharacterBody3D in _dos.plateforme.joueurs:
			joueur.add_collision_exception_with(ver)
		vers.append(ver)


## La course repart de [param distance] : ils attendent juste derrière.
func ramener(distance: float) -> void:
	for ver in vivants():
		ver.poursuit = true
		ver.distance = minf(ver.distance, distance - 6.0)


func avancer(delta: float) -> void:
	_entre_morsures = maxf(_entre_morsures - delta, 0.0)
	vers = vers.filter(func(v) -> bool: return is_instance_valid(v))
	var rang := 0
	for ver in vivants():
		var proie := _proie(ver)
		if proie != null:
			_conduire(ver, proie, rang, delta)
			_mordre(ver, delta)
		rang += 1
		var devant := 1.0
		if proie != null and _dos.distance_de(proie.global_position) < ver.distance - 0.5:
			devant = -1.0
		ver.placer(_dos.repere_du_dos(ver.distance, ver.ecart), devant, delta)


func _proie(ver: Node3D) -> Node3D:
	var proche: Node3D = null
	for joueur in _dos.joueurs():
		if proche == null or absf(_dos.distance_de(joueur.global_position) - ver.distance) \
				< absf(_dos.distance_de(proche.global_position) - ver.distance):
			proche = joueur
	return proche


# Chacun vise une place à lui autour du héros : ils ne se marchent pas dessus.
func _conduire(ver: Node3D, proie: Node3D, rang: int, delta: float) -> void:
	var la: float = _dos.distance_de(proie.global_position)
	if not ver.poursuit:
		ver.poursuit = la > ver.distance + 0.5
		return
	var allure := float(_reglages["allure"])
	# Son anneau plonge : il nage sous le sable et ressort plus loin.
	if _dos.enfoncement(_dos.rang_a(ver.distance)) > 0.05:
		allure *= 3.0
	var but := la - 0.8 - 0.7 * int(rang / 3.0)
	ver.distance = maxf(move_toward(ver.distance, but, allure * delta), la - float(_reglages["retard_max_m"]))
	var place: float = _dos.ecart_de(proie.global_position) + (rang % 3 - 1) * 0.9
	ver.ecart = move_toward(ver.ecart, clampf(place, -BORD, BORD), EN_TRAVERS * delta)


func _mordre(ver: Node3D, delta: float) -> void:
	ver.recharge = maxf(ver.recharge - delta, 0.0)
	var a_portee: Array = _dos.exposes().filter(func(j: Node3D) -> bool:
		return j.global_position.distance_to(ver.global_position) < float(_reglages["morsure_m"]))
	ver.elan = ver.elan + delta if not a_portee.is_empty() else 0.0
	if ver.elan < float(_reglages["morsure_elan_s"]) or ver.recharge > 0.0 or _entre_morsures > 0.0:
		return
	for joueur in a_portee:
		if _dos.plateforme.blesser(joueur, float(_reglages["morsure_part"]), "morsure d'un petit ver"):
			ver.recharge = float(_reglages["morsure_s"])
			_entre_morsures = float(_reglages["entre_morsures_s"])
			return
