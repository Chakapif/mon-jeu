extends "res://scripts/ennemi.gd"
## =============================================================================
## archer_porte.gd — Un tireur dans la nacelle d'un éléphant de guerre
## =============================================================================
## Un tireur ordinaire de pnjs.json : vie, tir, dégâts, butin et quêtes sont ceux de
## tous. En plus, tant qu'il a une monture (elephant.gd) :
##   - il tient sa place dans la nacelle et tire dès que l'éléphant se bat, qu'il
##     marche, charge ou soit sonné ;
##   - l'épée ne l'atteint pas, un tir ou un sort oui : on l'abat séparément ;
##   - blessé, il réveille l'éléphant.
## L'éléphant mort, il saute à terre et se bat à pied, avec la même détection et le
## même abandon que sa monture. Rentré au poste, il s'efface quand un nouvel éléphant
## y est revenu, avec son équipage au complet.

const PlaceDeCombat := preload("res://scripts/place_de_combat.gd")
const SAUT := Vector2(4.0, 4.5)   # m/s, vers l'extérieur et vers le haut
const RELEVER := 0.5              # s, au sol, avant de reprendre le combat
const CHUTE := 0.7                # s, pour le corps d'un mort tombé de la nacelle
const ECART_CHUTE := 3.2          # m entre l'axe de l'éléphant et le corps tombé
const RELAIS := 8.0               # m du poste : l'éléphant neuf occupe déjà la place

var monture: Node3D   # null : à pied
var place := Vector3.ZERO  # dans la nacelle, en mètres

var _elan := Vector3.ZERO
var _en_l_air := false
var _nom_monture: NodePath


func _ready() -> void:
	set_meta("poste_bulle", true)  # son retour vient avec un nouvel éléphant
	super()
	if monture == null:
		return
	collision_mask = 0
	distance_min = 0.0  # dans la nacelle, il ne recule pas
	cadence_attaque *= float(monture.reglages["equipage"]["cadence"])
	_recharge = randf_range(0.3, 1.0) * cadence_attaque  # pas tous ensemble
	_tenir_sa_place()


# Personne d'autre ne retire son corps, sauf dans une vague.
func _process(delta: float) -> void:
	if est_vivant():
		return
	duree_cadavre -= delta
	if duree_cadavre <= 0.0:
		queue_free()


func _physics_process(delta: float) -> void:
	if monture != null:
		_combattre_dans_la_nacelle(delta)
	elif _en_l_air:
		_retomber(delta)
	else:
		super(delta)
		if etat in [Etat.REPOS, Etat.RETOUR] and _elephant_revenu():
			queue_free()


# --- Dans la nacelle --------------------------------------------------------------

func _tenir_sa_place() -> void:
	global_position = monture.nacelle().translated_local(place).origin


func _combattre_dans_la_nacelle(delta: float) -> void:
	velocity = Vector3.ZERO
	vitesse_voulue = Vector3.ZERO
	_tenir_sa_place()
	lecteur.active = monture.lecteur.active
	if not lecteur.active:
		return
	_recharge = maxf(_recharge - delta, 0.0)
	_trouver_le_joueur()
	if etat == Etat.TOUCHE:
		_reaction -= delta
		if _reaction > 0.0:
			return
	if _joueur == null or not _joueur_vivant() or not monture.se_bat():
		_changer_etat(Etat.REPOS)
		_regarder(monture.avant())
		return
	_changer_etat(Etat.ATTAQUE)
	var vers := _joueur.global_position - global_position
	var a_portee := vers.length() <= portee_attaque and _voit_joueur()
	if a_portee or _impact_dans >= 0.0:
		_tirer_et_garder_ses_distances(delta, vers, a_portee)
	else:
		_regarder(vers)


func repoussable() -> bool:
	return monture == null


func subir_degats(montant: int) -> void:
	super(montant)
	if monture != null and est_vivant():
		monture.rejoindre(_acharne)


func provoquer(duree: float) -> void:
	super(duree)
	if monture != null:
		monture.provoquer(duree)


func oublier_joueur() -> void:
	if monture == null:
		super()


# --- Quitter la nacelle ---------------------------------------------------------------

## L'éléphant vient de mourir.
func descendre() -> void:
	get_node("/root/Debug").raconter(self, "sa monture est morte : il saute de la nacelle")
	var dehors := _dehors()
	_quitter_la_monture()
	# Là-haut, il tire moins souvent : sans ça, à terre, il finirait cette longue attente.
	_recharge = minf(_recharge, cadence_attaque)
	_elan = dehors * SAUT.x + Vector3.UP * SAUT.y
	_en_l_air = true
	_changer_etat(Etat.POURSUITE)


func _dehors() -> Vector3:
	var vers: Vector3 = global_position - monture.nacelle().origin
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.1 else -(monture.avant() as Vector3)


func _quitter_la_monture() -> void:
	var elephant := monture
	monture = null
	_nom_monture = NodePath(elephant.name)
	distance_detection = maxf(distance_detection, elephant.distance_detection)
	distance_abandon = elephant.distance_abandon
	distance_min = donnees["distance_min"]
	cadence_attaque = donnees["cadence_attaque"]
	reparent(elephant.get_parent())
	poste = elephant.poste
	collision_mask = Calques.OBSTACLES | Calques.PERSONNAGES
	reset_physics_interpolation()


func _retomber(delta: float) -> void:
	_elan.y -= gravite * delta
	velocity = _elan
	move_and_slide()
	if not is_on_floor():
		return
	_en_l_air = false
	velocity = Vector3.ZERO
	_changer_etat(Etat.TOUCHE)
	_reaction = RELEVER
	_jouer(_au_hasard("touches", anim_touche), true)


# Son éléphant est de retour au poste, avec un équipage neuf.
func _elephant_revenu() -> bool:
	var elephant := get_parent().get_node_or_null(_nom_monture)
	return elephant != null and elephant.est_vivant() \
		and Bulle.distance_a_plat(global_position, poste) < RELAIS


# --- Sa mort --------------------------------------------------------------------------

## L'éléphant vient de mourir et l'écrase en tombant. Ce n'est pas un coup du héros :
## ni chiffre ni critique, mais sa mort compte comme les autres (coup_donne.gd).
func mourir_dans_la_chute() -> void:
	personnage.definir_pv(0)
	_mourir()


func _mourir() -> void:
	var elephant := monture
	var dehors := _dehors() if elephant != null else Vector3.ZERO
	if elephant != null:
		_quitter_la_monture()
	super()
	if elephant != null:
		_tomber_mort(elephant, dehors)


# Son butin se fouille au sol, à côté de l'éléphant.
func _tomber_mort(elephant: Node3D, dehors: Vector3) -> void:
	var ici := elephant.global_position + dehors * ECART_CHUTE
	var sol: Variant = PlaceDeCombat.terrain(self, ici + Vector3.UP * 2.0)
	if sol != null:
		ici.y = sol
	var chute := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	chute.tween_property(self, "global_position:x", ici.x, CHUTE)
	chute.tween_property(self, "global_position:z", ici.z, CHUTE)
	chute.tween_property(self, "global_position:y", ici.y, CHUTE).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
