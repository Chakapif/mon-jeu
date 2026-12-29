extends RefCounted
## =============================================================================
## poursuite_gardien.gd — Un gardien des îles saute après le joueur tombé
## =============================================================================
## Carte d'essai (« poursuite » de gardiens_realistes.json). Le joueur tombe de l'île :
## le gardien court au bord, saute, et le combat continue en bas. Il remonte si le joueur
## est revenu sur l'île, ou trop loin trop longtemps. Le tuer en bas ouvre aussi le pont.
## Il ne va pas dans l'eau : il attend sur la rive, et ne se pose que sur une place libre.
## Employé par gardien_realiste.gd, qui garde ses attaques et son allure.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const Effets := preload("res://scripts/effets_danger.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const PLUS_BAS := 4.0      # mètres sous l'île : le joueur en est tombé
const POSE := 3.0          # m/s : il ne tombe plus
const COURSE_MAX_S := 3.0  # un arbre peut lui barrer le bord : il saute quand même
const BOSSE := 1.5         # mètres de plus au milieu du saut

enum { SUR_L_ILE, VERS_LE_BORD, EN_L_AIR, AU_SOL }

var etape := SUR_L_ILE

var _g: Node3D  # le gardien
var _reglages: Dictionary
var _centre: Vector3  # son île
var _rayon: float
var _bord: Vector3  # d'où il saute, et où il remonte
var _de: Vector3
var _vers: Vector3
var _temps := 0.0
var _perdu := 0.0


func _init(gardien: Node3D, reglages: Dictionary) -> void:
	_g = gardien
	_reglages = reglages
	_centre = gardien.centre_ile
	_rayon = gardien.rayon_ile
	_bord = _centre


func au_sol() -> bool:
	return etape == AU_SOL


## Vrai s'il s'en occupe : le combat attend.
func avancer(delta: float) -> bool:
	if etape == EN_L_AIR:
		return _sauter(delta)
	var joueur := _g.get_tree().get_first_node_in_group("joueur") as CharacterBody3D
	if joueur == null or not joueur.get_node("CombatJoueur").est_vivant():
		_temps = 0.0
		return false
	match etape:
		SUR_L_ILE:
			return _guetter(delta, joueur)
		VERS_LE_BORD:
			return _courir(delta, joueur)
	return _se_battre(delta, joueur)


## La hauteur du sol sous un point ; celle de l'eau là où il y en a.
func sol(point: Vector3) -> float:
	var y: Variant = PlaceDeCombat.terrain(_g, point + Vector3.UP * 3.0)
	return maxf(y if y != null else point.y, PlaceDeCombat.NIVEAU_EAU)


func au_sec(point: Vector3) -> bool:
	var y: Variant = PlaceDeCombat.terrain(_g, point + Vector3.UP * 3.0)
	return y != null and y > PlaceDeCombat.NIVEAU_EAU


## Vrai si, en bas, il peut se battre contre qui se tient là. Mesuré du sol, pas de son corps :
## la Tisseuse bondit à 4 m, et son attaque s'annulait en plein saut.
func a_portee(point: Vector3) -> bool:
	return Bulle.distance_a_plat(point, _g.global_position) <= float(_reglages["lache_m"]) \
		and absf(point.y - _g.centre_ile.y) < PLUS_BAS and au_sec(point)


func _guetter(delta: float, joueur: CharacterBody3D) -> bool:
	var ici := joueur.global_position
	var tombe: bool = ici.y < _centre.y - PLUS_BAS and absf(joueur.velocity.y) < POSE \
		and Bulle.distance_a_plat(ici, _centre) < float(_reglages["lache_m"]) and not _perche(ici)
	_temps = _temps + delta if tombe else 0.0
	if _temps < float(_reglages["attente_s"]):
		return false
	_temps = 0.0  # sans place où se poser, il cherchera de nouveau
	var place := _ou_se_poser(ici)
	if place == Vector3.INF:
		return false
	_vers = place
	_bord = _centre + ((place - _centre) * Vector3(1, 0, 1)).normalized() * (_rayon - _g.marge_bord)
	etape = VERS_LE_BORD
	return true


func _courir(delta: float, joueur: CharacterBody3D) -> bool:
	_temps += delta
	if _g.sur_l_ile(joueur.global_position):
		etape = SUR_L_ILE
		_temps = 0.0
		return false
	var reste := (_bord - _g.global_position) * Vector3(1, 0, 1)
	if reste.length() < 0.4 or _temps > COURSE_MAX_S:
		_partir(_vers, "saute de son île après le joueur")
		return true
	_g._regarder(reste)
	_g.velocity = reste.normalized() * _g.vitesse
	_g.move_and_slide()
	_g.global_position = _g._ramener(_g.global_position)
	return true


func _partir(vers: Vector3, quoi: String) -> void:
	_g._annuler()
	etape = EN_L_AIR
	_temps = 0.0
	_perdu = 0.0
	_g.velocity = Vector3.ZERO
	_de = _g.global_position
	_vers = vers
	_g._regarder((_vers - _de) * Vector3(1, 0, 1))
	_g._jouer(_g.anim_repos)
	var debug: Node = _g.get_node("/root/Debug")
	debug.noter("gardien", "%s %s, vers %s" % [debug.id_et_lieu(_g), quoi, debug.lieu(_vers)])


# En descendant il part à plat puis tombe ; en montant, l'inverse.
func _sauter(delta: float) -> bool:
	_temps += delta
	var part := minf(_temps / float(_reglages["saut_s"]), 1.0)
	var chute := part * part if _vers.y < _de.y else 1.0 - (1.0 - part) * (1.0 - part)
	var ici := _de.lerp(_vers, part)
	ici.y = lerpf(_de.y, _vers.y, chute) + sin(part * PI) * BOSSE
	_g.global_position = ici
	if part >= 1.0:
		_se_poser()
	return true


func _se_poser() -> void:
	_temps = 0.0
	var en_bas := _vers.y < _de.y
	etape = AU_SOL if en_bas else SUR_L_ILE
	_g.centre_ile = _vers if en_bas else _centre
	_g.rayon_ile = float(_reglages["rayon_m"]) if en_bas else _rayon
	_g._attente = float(_reglages["repos_s"])  # le temps de le voir arriver
	var nuage := Node3D.new()
	nuage.top_level = true
	_g.add_child(nuage)
	nuage.global_position = _vers
	Effets.poussiere_ronde(nuage, 0.5, 3.0, 1.5)
	_g.get_tree().create_timer(1.5, false, true).timeout.connect(nuage.queue_free)


func _se_battre(delta: float, joueur: CharacterBody3D) -> bool:
	var ici := joueur.global_position
	var revenu := Bulle.distance_a_plat(ici, _centre) <= _rayon + 0.5 and absf(ici.y - _centre.y) < PLUS_BAS
	var loin := Bulle.distance_a_plat(ici, _g.global_position) > float(_reglages["lache_m"]) \
		or ici.y - _g.global_position.y > PLUS_BAS
	_perdu = _perdu + delta if loin else 0.0
	if revenu or _perdu > float(_reglages["perdu_s"]):
		_partir(_bord, "remonte sur son île")
		return true
	if _g.zones.is_empty():
		_g.centre_ile = Vector3(_g.global_position.x, sol(_g.global_position), _g.global_position.z)
	return false


# La place libre la plus proche du joueur, à quelques pas de lui.
func _ou_se_poser(joueur: Vector3) -> Vector3:
	for distance: float in [6.0, 9.0, 13.0, 18.0, 24.0]:
		for i in 16:
			var place := joueur + Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0) * distance
			if PlaceDeCombat.libre(_g, place):
				place.y = sol(place + Vector3.UP)
				return place
	return Vector3.INF


# Sur une autre île, un pont ou l'escalier.
func _perche(point: Vector3) -> bool:
	return _g.get_tree().get_nodes_in_group("iles_volantes").any(
		func(iles: Node) -> bool: return iles.porte(point))
