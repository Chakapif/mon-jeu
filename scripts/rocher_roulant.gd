extends RigidBody3D
## =============================================================================
## rocher_roulant.gd — Un rocher plus gros que le héros, qu'un coup fait rouler
## =============================================================================
## Clic droit à côté : le héros frappe et le rocher part à l'opposé de lui, plus vite
## s'il est arrivé en courant. Ensuite, c'est la physique de Godot : il dévale,
## rebondit, s'arrête. Sur son chemin, tout le monde est écrasé, le héros comme les
## ennemis ; les arbres se couchent, les murs cassables se fissurent. Un colosse
## l'arrête. On peut le frapper encore, même en route.
##
## Ce script décide ; rocher_roulant_vue.gd montre. Où ils sont posés, et leur retour :
## rochers_roulants.gd. Réglages : data/rochers_roulants.json.
##
## Il est sur le calque des arbres : il arrête les tirs et les corps, pas la caméra.

## Il vient d'être mis en route.
signal parti
## Un choc contre quelque chose de dur. [param force] : la vitesse perdue, en m/s.
signal cogne(force: float)
signal ecrase(cible: Node3D)
## Il ne bouge plus : {metres, secondes, vite, ennemis, heros, arbres}.
signal arrete(bilan: Dictionary)

const Arbres := preload("res://scripts/arbres.gd")
const Bousculade := preload("res://scripts/bousculade.gd")
const Calques := preload("res://scripts/calques.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const Explosion := preload("res://scripts/explosion.gd")
const MurCassable := preload("res://scripts/mur_cassable.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const Vue := preload("res://scripts/rocher_roulant_vue.gd")
const GESTE := "2H_Melee_Attack_Chop"

var reglages: Dictionary
var roule := false
var vitesse := Vector3.ZERO  ## celle de l'image d'avant : un choc l'a peut-être changée
var bilan := {}

var _maison := Transform3D.IDENTITY
var _deja := {}  # numéro de la cible -> secondes avant de pouvoir être touchée de nouveau
var _lent := 0.0
var _coup_en_route := false
var _traverses: Array[Node] = []  # ceux qu'il traverse pendant qu'il roule
var _immobile := 0.0

@onready var _invite: Label3D = $Invite


func _ready() -> void:
	reglages = Catalogue.reglages_rochers_roulants()
	add_to_group(ToucheFouiller.GROUPE)
	add_to_group("rochers_roulants")
	var boule := SphereShape3D.new()
	boule.radius = rayon()
	$Forme.shape = boule
	collision_layer = Calques.ARBRES
	collision_mask = Calques.OBSTACLES
	mass = 4000.0
	gravity_scale = float(reglages["pesanteur"])
	linear_damp_mode = DAMP_MODE_REPLACE
	angular_damp_mode = DAMP_MODE_REPLACE
	linear_damp = float(reglages["freinage"])
	angular_damp = float(reglages["freinage"])
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	freeze_mode = FREEZE_MODE_STATIC
	freeze = true
	body_entered.connect(_sur_contact)
	_invite.text = ToucheFouiller.invite("pousser")
	_invite.top_level = true  # il ne roule pas avec le rocher
	add_child(Vue.new())


func rayon() -> float:
	return float(reglages["rayon_m"])


## Le pose sur le sol, à ce point : ce sera sa place, où il reviendra.
func poser(sol: Vector3, tour := 0.0) -> void:
	_maison = Transform3D(Basis(Vector3.UP, tour), sol + Vector3.UP * rayon() * 0.9)
	revenir()


## Il retrouve sa place, immobile.
func revenir() -> void:
	if roule:
		_s_arreter()
	global_transform = _maison
	reset_physics_interpolation()
	_immobile = 0.0


func a_sa_place() -> bool:
	return global_position.distance_to(_maison.origin) < 0.5


func maison() -> Vector3:
	return _maison.origin


## Secondes passées sans bouger, loin de sa place.
func attend_depuis() -> float:
	return 0.0 if roule or a_sa_place() else _immobile


# --- Le coup ------------------------------------------------------------------------

func a_portee() -> bool:
	return _heros_a_portee() != null


## Pourquoi il ne roule pas maintenant (refus.gd), "" s'il roule.
func raison_du_refus() -> String:
	var heros := _heros_a_portee()
	if heros == null:
		return "trop loin"
	if _coup_en_route:
		return "le rocher part déjà"
	return "finis d'abord ton geste" if heros.get_node("CombatJoueur").en_action() else ""


func clic_droit() -> bool:
	var heros := _heros_a_portee()
	if heros == null or _coup_en_route or heros.get_node("CombatJoueur").en_action():
		return false
	_coup_en_route = true
	var elan := _elan_de(heros)  # avant que le rocher ne l'arrête
	var vers := _direction_depuis(heros)
	if heros.has_node("Knight"):
		heros.get_node("Knight").rotation.y = atan2(vers.x, vers.z)
	heros.get_node("CombatJoueur")._jouer(GESTE, float(reglages["duree_geste_s"]))
	var coup := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	coup.tween_interval(float(reglages["delai_coup_s"]))
	coup.tween_callback(_recevoir.bind(heros, elan))
	return true


## Le fait partir vers [param direction] (à plat), à [param allure] m/s de plus que ce
## qu'il fait déjà dans ce sens.
func lancer(direction: Vector3, allure: float) -> void:
	var sens := Vector3(direction.x, 0.0, direction.z).normalized()
	if sens == Vector3.ZERO or allure <= 0.0:
		return
	if not roule:
		roule = true
		freeze = false
		_lent = 0.0
		_deja.clear()
		vitesse = Vector3.ZERO
		bilan = {"metres": 0.0, "secondes": 0.0, "vite": 0.0, "ennemis": 0, "heros": 0, "arbres": 0}
	var deja := maxf(vitesse.dot(sens), 0.0) * 0.5
	linear_velocity = sens * minf(allure + deja, float(reglages["vitesse_max"])) + Vector3.UP * 1.2
	angular_velocity = Vector3.UP.cross(sens) * linear_velocity.length() / rayon()
	vitesse = linear_velocity
	_traverser_les_heros(true)
	parti.emit()


func _recevoir(heros: Node3D, elan: float) -> void:
	_coup_en_route = false
	if not is_instance_valid(heros) or not heros.get_node("CombatJoueur").est_vivant() \
			or _distance(heros) > float(reglages["portee_m"]) + 1.0:
		return
	var sens := _direction_depuis(heros)
	var allure := float(reglages["vitesse_du_coup"]) + elan * float(reglages["part_de_l_elan"])
	_noter("frappé en %s : il part à %.0f m/s" % [_debug().lieu(global_position), allure])
	lancer(sens, allure)


func _direction_depuis(heros: Node3D) -> Vector3:
	var sens := (global_position - heros.global_position) * Vector3(1.0, 0.0, 1.0)
	return sens.normalized() if sens.length() > 0.1 else Vector3(sin(heros.cap), 0.0, cos(heros.cap))


# La vitesse du héros vers le rocher.
func _elan_de(heros: Node3D) -> float:
	return maxf((heros.velocity * Vector3(1.0, 0.0, 1.0)).dot(_direction_depuis(heros)), 0.0)


func _heros_a_portee() -> Node3D:
	for heros: Node3D in get_tree().get_nodes_in_group("joueur"):
		var vol := heros.get_node_or_null("VolPlane")
		if _distance(heros) <= float(reglages["portee_m"]) and heros.get_node("CombatJoueur").est_vivant() \
				and (vol == null or not vol.actif()):
			return heros
	return null


# De la surface du rocher au buste.
func _distance(heros: Node3D) -> float:
	return global_position.distance_to(heros.global_position + Vector3.UP) - rayon()


# --- En route -----------------------------------------------------------------------

func _process(_delta: float) -> void:
	_invite.visible = not roule and not _coup_en_route and a_portee()
	_invite.position = global_position + Vector3.UP * (rayon() + 0.7)


func _physics_process(delta: float) -> void:
	if not roule:
		_immobile += delta
		if not _traverses.is_empty():
			_traverser_les_heros(false)
		return
	var v := linear_velocity
	if v.length() > float(reglages["vitesse_max"]):
		v = v.limit_length(float(reglages["vitesse_max"]))
		linear_velocity = v
	var perdu := (vitesse - v).length()
	if perdu > float(reglages["choc_ms"]):
		cogne.emit(perdu)
	vitesse = v
	bilan["metres"] += v.length() * delta
	bilan["secondes"] += delta
	bilan["vite"] = maxf(bilan["vite"], v.length())
	for numero: int in _deja.keys():
		_deja[numero] -= delta
		if _deja[numero] <= 0.0:
			_deja.erase(numero)
	linear_damp = float(reglages["freinage_eau" if dans_l_eau() else "freinage"])
	_traverser_les_heros(v.length() >= float(reglages["vitesse_min"]))
	if v.length() >= float(reglages["vitesse_min"]):
		_coucher_les_arbres(v, delta)
		_ecraser()
	_lent = _lent + delta if v.length() < float(reglages["vitesse_arret"]) else 0.0
	if _lent > 0.5 or bilan["secondes"] > float(reglages["duree_max_s"]) \
			or global_position.y < float(reglages["fond_m"]):
		_s_arreter()


func dans_l_eau() -> bool:
	return global_position.y - rayon() * 0.3 < float(reglages["niveau_eau"])


func _s_arreter() -> void:
	roule = false
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	vitesse = Vector3.ZERO
	_immobile = 0.0
	_noter("arrêté en %s : %.0f m en %.1f s, %.0f m/s au plus, %d ennemi(s) et %d héros touché(s), %d arbre(s) couché(s)" % [
		_debug().lieu(global_position), bilan["metres"], bilan["secondes"], bilan["vite"],
		bilan["ennemis"], bilan["heros"], bilan["arbres"]])
	arrete.emit(bilan)


# Lancé, il passe à travers les héros au lieu de s'arrêter net contre eux : ils sont
# blessés et jetés de côté. Lent ou posé, il redevient dur, une fois qu'ils en sont sortis.
func _traverser_les_heros(oui: bool) -> void:
	for heros in get_tree().get_nodes_in_group("joueur"):
		if oui and heros not in _traverses:
			add_collision_exception_with(heros)
			_traverses.append(heros)
		elif not oui and heros in _traverses and _distance(heros) > 0.5:
			remove_collision_exception_with(heros)
			_traverses.erase(heros)


func _coucher_les_arbres(v: Vector3, delta: float) -> void:
	if v.length() < float(reglages["vitesse_arbre"]):
		return
	var boule := SphereShape3D.new()
	boule.radius = rayon() + 0.2
	var requete := PhysicsShapeQueryParameters3D.new()
	requete.shape = boule
	requete.transform.origin = global_position + v * delta * 2.0
	requete.collision_mask = Calques.ARBRES
	requete.exclude = [get_rid()]
	for touche in get_world_3d().direct_space_state.intersect_shape(requete, 8):
		var arbre: Node = touche["collider"]
		if not Arbres.est_un_arbre(arbre):
			continue
		for metier in get_tree().get_nodes_in_group("metiers"):
			if metier.get("systeme") == "bois" and metier.renverser(arbre, v):
				bilan["arbres"] += 1
				linear_velocity *= 1.0 - float(reglages["perte_par_arbre"])
				vitesse = linear_velocity
				cogne.emit(float(reglages["choc_ms"]))
				break


func _ecraser() -> void:
	for groupe in ["joueur", "ennemis"]:
		for cible: Node3D in get_tree().get_nodes_in_group(groupe):
			if _deja.has(cible.get_instance_id()) or groupe == "ennemis" and cible.get("personnage") == null \
					or Explosion.distance_au_corps(global_position, cible) > rayon() + 0.35 \
					or (cible.global_position - global_position).dot(vitesse) <= 0.0:
				continue
			if groupe == "joueur":
				_ecraser_un_heros(cible)
			elif cible.est_vivant() and not Coulisses.y_est(cible):
				_ecraser_un_ennemi(cible)


# De 0 à 1 : la force d'un choc à la vitesse du moment.
func _force() -> float:
	return clampf(vitesse.length() / float(reglages["vitesse_pleine"]), 0.0, 1.0)


# Trop lourd pour le bouclier. Une esquive passe à travers.
func _ecraser_un_heros(heros: Node3D) -> void:
	var combat := heros.get_node("CombatJoueur")
	if not combat.est_vivant() or combat.pouvoirs != null and combat.pouvoirs.en_esquive():
		return
	_deja[heros.get_instance_id()] = float(reglages["repit_s"])
	bilan["heros"] += 1
	Bousculade.bousculer(heros, _de_cote(heros), float(reglages["recul_m"]) * _force())
	_debug().annoncer_attaque("rocher", "écrasement")
	combat.recevoir_degats(roundi(get_node("/root/Joueur").personnage.obtenir_pv_max()
			* float(reglages["part_du_heros"]) * _force()), true, "rocher")
	ecrase.emit(heros)


func _ecraser_un_ennemi(ennemi: Node3D) -> void:
	_deja[ennemi.get_instance_id()] = float(reglages["repit_s"])
	bilan["ennemis"] += 1
	var colosse: bool = ennemi.has_method("repoussable") and not ennemi.repoussable() \
			or float(ennemi.get("rayon_corps") if "rayon_corps" in ennemi else 0.0) > 0.0
	var part := float(reglages["part_du_colosse" if colosse else "part_de_l_ennemi"]) * _force()
	if not colosse:
		Bousculade.bousculer(ennemi, _de_cote(ennemi), float(reglages["recul_m"]) * _force())
	_debug().annoncer_coup("rocher")
	Explosion.blesser(ennemi, roundi(ennemi.personnage.obtenir_pv_max() * part), false)
	if colosse:
		var normale := ((global_position - ennemi.global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
		linear_velocity = vitesse.bounce(normale) * 0.4
		angular_velocity *= -0.4
		cogne.emit(vitesse.length())
	else:
		linear_velocity *= 1.0 - float(reglages["perte_par_ennemi"])
	vitesse = linear_velocity
	ecrase.emit(ennemi)


# Hors de sa route, du côté où il se trouve déjà : il ne lui repasse pas dessus.
func _de_cote(cible: Node3D) -> Vector3:
	var route := (vitesse * Vector3(1.0, 0.0, 1.0)).normalized()
	var flanc := route.cross(Vector3.UP)
	return flanc * (1.0 if flanc.dot(cible.global_position - global_position) >= 0.0 else -1.0) + route * 0.6


func _sur_contact(corps: Node) -> void:
	if not roule:
		return
	if corps.is_in_group("rochers_roulants"):
		if not corps.roule and vitesse.length() >= float(reglages["vitesse_min"]):
			corps.lancer(corps.global_position - global_position, vitesse.length() * 0.7)
		return
	var mur := MurCassable.de(corps)
	if mur != null and vitesse.length() >= float(reglages["vitesse_mur"]):
		mur.encaisser(1, global_position + vitesse.normalized() * rayon(), vitesse.normalized())


func _noter(message: String) -> void:
	_debug().noter("rocher", message)


func _debug() -> Node:
	return get_node("/root/Debug")
