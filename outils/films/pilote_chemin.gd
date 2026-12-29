extends RefCounted
## =============================================================================
## pilote_chemin.gd — Un héros qui marche tout seul dans un film
## =============================================================================
## Il marche par les chemins : il contourne les arbres et les murs, passe
## par la porte, et se dégage s'il n'avance plus. Pour les films et les essais, jamais dans
## le jeu. Les chemins viennent de la carte des ennemis (navigation_ennemis.gd, elle-même
## faite avec NavigationServer3D de Godot). Mode d'emploi :
##   (film.gd le crée : « pilote » ; ailleurs : Pilote.new(joueur), une fois la carte chargée)
##   await pilote.aller(self, but, 1.5, 12.0)         # marche et rend la main à l'arrivée
## Ou, dans la boucle d'un combat, une fois par image physique (« await physics_frame ») :
##   pilote.vers(ennemi.global_position)              # tient « avancer » et tourne le cap
##   pilote.regarder(ennemi.global_position)          # tourne sans avancer
##   pilote.arreter()                                 # lâche la touche
##   if pilote.voie_libre(but): ...                   # tout droit, ni arbre ni mur : avant une
##                                                    # charge, un tir ou un coup
##   print(pilote.bilan())                            # écrit à la fin de chaque film : vise moins de 2 %
## Dans le journal : « COINCE image N … » à chaque dégagement.

const COINCE_S := 0.5       # sans avancer aussi longtemps, il se dégage
const AVANCE_M := 0.5       # en COINCE_S, il en fait 5 quand rien ne le gêne
const DEGAGE_S := 0.25      # durée du pas de côté
const RECALCUL_S := 0.4
const TOURNE_RAD_S := 20.0
const ATTEINT_M := 0.35     # à cette distance d'un tournant, il passe au suivant
const DECOR_ET_ARBRES := 1 | 4
const LARGEUR := 0.4        # un peu plus que la capsule du héros (0,35)

var coince_s := 0.0         # temps passé à pousser sans avancer, compté image par image
var marche_s := 0.0         # temps passé à pousser
var total_s := 0.0          # temps confié au pilote, arrêts compris
var degagements := 0

var _joueur: CharacterBody3D
var _navigation: Node
var _chemin := PackedVector3Array()
var _point := 0
var _but := Vector3.INF
var _perime_dans := 0.0
var _traces: Array[Vector3] = []
var _cote := 1.0
var _degage := 0.0
var _sens_degage := Vector3.ZERO
var _tick := 1.0 / Engine.physics_ticks_per_second


func _init(joueur: CharacterBody3D) -> void:
	_joueur = joueur
	_navigation = load("res://scripts/navigation_ennemis.gd").pour(joueur)


## Vrai quand la carte des chemins est calculée ; avant, il va tout droit.
func pret() -> bool:
	return _navigation.est_prete()


## Un pas vers [param but], par le chemin. À appeler une fois par image physique.
func vers(but: Vector3) -> void:
	total_s += _tick
	_surveiller()
	if _degage > 0.0:
		_degage -= _tick
		_pousser(_sens_degage)
		return
	_perime_dans -= _tick
	if _perime_dans <= 0.0 or _but.distance_to(but) > 1.5:
		_calculer(but)
	_pousser(_prochain_sens(but))


## Tourne vers [param lieu] sans avancer.
func regarder(lieu: Vector3) -> void:
	total_s += _tick
	_lacher()
	var sens := _a_plat(lieu - _joueur.global_position)
	if sens.length() > 0.1:
		_tourner(sens)


func arreter() -> void:
	total_s += _tick
	_lacher()


## Marche jusqu'à [param a] mètres de [param but] ; faux si [param limite] secondes passent.
func aller(arbre: SceneTree, but: Vector3, a: float, limite: float) -> bool:
	for i in roundi(limite / _tick):
		if _a_plat(but - _joueur.global_position).length() <= a:
			_lacher()
			return true
		vers(but)
		await arbre.physics_frame
	_lacher()
	print("PILOTE n'arrive pas en %s : arrêté en %s" % [but.round(), _joueur.global_position.round()])
	return false


## Ni arbre ni mur, en ligne droite, d'ici à [param but].
func voie_libre(but: Vector3) -> bool:
	var boule := SphereShape3D.new()
	boule.radius = LARGEUR
	var demande := PhysicsShapeQueryParameters3D.new()
	demande.shape = boule
	demande.collision_mask = DECOR_ET_ARBRES
	demande.exclude = [_joueur.get_rid()]
	demande.transform.origin = _joueur.global_position + Vector3.UP * 1.0
	demande.motion = but - _joueur.global_position
	var part := _joueur.get_world_3d().direct_space_state.cast_motion(demande)
	return part[0] >= 0.99


## Longueur du chemin jusqu'à [param but], INF s'il n'y en a pas.
func longueur(but: Vector3) -> float:
	var route: PackedVector3Array = _navigation.chemin(_joueur.global_position, but)
	if route.is_empty() or _a_plat(route[-1] - but).length() > 2.0:
		return INF
	var total := 0.0
	for i in range(1, route.size()):
		total += route[i - 1].distance_to(route[i])
	return total


## La part du temps passée coincé, à écrire dans le journal.
func bilan() -> String:
	return "PILOTE coincé %.1f s sur %.0f s (%.1f %%), dont %.0f s à marcher ; %d dégagements" % [
		coince_s, total_s, 100.0 * coince_s / maxf(total_s, 0.01), marche_s, degagements]


## Repart de zéro, au début d'un combat à mesurer.
func remettre_a_zero() -> void:
	coince_s = 0.0
	marche_s = 0.0
	total_s = 0.0
	degagements = 0


func _calculer(but: Vector3) -> void:
	_but = but
	_perime_dans = RECALCUL_S
	_chemin = _navigation.chemin(_joueur.global_position, but)
	_point = 1  # le premier est sa propre position


# Le prochain tournant ; sans chemin, tout droit.
func _prochain_sens(but: Vector3) -> Vector3:
	var ici := _joueur.global_position
	while _point < _chemin.size():
		var reste := _a_plat(_chemin[_point] - ici)
		var troncon := _a_plat(_chemin[_point] - _chemin[_point - 1])
		if reste.length() > ATTEINT_M and (reste.dot(troncon) > 0.0 or reste.length() > 1.5):
			return reste
		_point += 1
	return _a_plat(but - ici)


func _pousser(sens: Vector3) -> void:
	if sens.length() < 0.05:
		_lacher()
		return
	_tourner(sens)
	# De dos, il tourne d'abord : sinon il part dans le mur d'à côté.
	if absf(angle_difference(_joueur.cap, atan2(sens.x, sens.z))) > 1.2:
		Input.action_release("avancer")
		return
	Input.action_press("avancer")
	marche_s += _tick


func _tourner(sens: Vector3) -> void:
	_joueur.cap = rotate_toward(_joueur.cap, atan2(sens.x, sens.z), TOURNE_RAD_S * _tick)


func _lacher() -> void:
	Input.action_release("avancer")
	_traces.clear()


# Une demi-seconde à pousser sans avancer : un pas de côté, puis un nouveau chemin.
func _surveiller() -> void:
	if not Input.is_action_pressed("avancer") or _retenu():
		_traces.clear()
		return
	if not _traces.is_empty() and _a_plat(_joueur.global_position - _traces[-1]).length() < 0.02:
		coince_s += _tick
	_traces.append(_joueur.global_position)
	if _traces.size() * _tick < COINCE_S:
		return
	var avant: Vector3 = _traces.pop_front()
	if _a_plat(_joueur.global_position - avant).length() >= AVANCE_M:
		return
	degagements += 1
	_traces.clear()
	_cote = -_cote
	var devant := Vector3(sin(_joueur.cap), 0.0, cos(_joueur.cap))
	for essai in 2:
		_sens_degage = (devant.cross(Vector3.UP) * _cote - devant * 0.4).normalized()
		if not _joueur.test_move(_joueur.global_transform.translated(Vector3.UP * 0.3), _sens_degage * 1.5):
			break
		_cote = -_cote
	_degage = DEGAGE_S
	_perime_dans = 0.0
	print("COINCE image %d en %s contre %s" % [Engine.get_process_frames(), _joueur.global_position.snapped(Vector3.ONE * 0.1), _contre_quoi()])


# Un coup, un étourdissement ou la mort le retiennent : il n'est pas coincé.
func _retenu() -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	return combat != null and combat.facteur_vitesse() < 0.5 or _joueur.get_node("RetourAuSpawn").en_cours()


func _contre_quoi() -> String:
	var noms := []
	for i in _joueur.get_slide_collision_count():
		var choc := _joueur.get_slide_collision(i)
		if absf(choc.get_normal().y) < 0.7:
			noms.append(str(choc.get_collider().name))
	return ", ".join(noms) if not noms.is_empty() else "rien"


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
