extends Node
## Remplace combat_joueur.gd dans le brouillon. L'épée frappe toute seule ; le
## joueur n'a que trois actions : coup puissant (1), poignards (2), esquive
## (3 ou Espace). Mêmes noms de fonctions que l'original : main.gd, player.gd et
## projectile.gd s'en servent sans changement.

signal recharge_change(index: int, restant: float)
signal tombe

enum Action { AUCUNE, ESQUIVE, PUISSANT, POIGNARDS }

const Projectile := preload("res://scripts/projectile.gd")
const Geste := preload("res://scripts/essai_combat/geste.gd")
const HAUTEUR_TIR := Vector3(0.0, 1.0, 0.0)
## Geste de l'épée : [clip, instant de départ, instant de l'impact, fin].
const COUPS := [
	["1H_Melee_Attack_Slice_Horizontal", 0.05, 0.27, 0.6],
	["1H_Melee_Attack_Slice_Diagonal", 0.08, 0.41, 0.7],
	["1H_Melee_Attack_Chop", 0.10, 0.60, 0.85],
]

var stats: StatsVitales
var reglages: RefCounted
var effets: Node
var geste: Geste
var souffle := 100.0
var action: Action = Action.AUCUNE
# Compteurs lus par les sondes.
var coups_recus := 0
var esquives_reussies := 0
var contres_reussis := 0

var _joueur: CharacterBody3D
var _chevalier: Node3D
var _camera: Node3D
var _pivot_clavier := 0.0
var _recharges := [0.0, 0.0, 0.0]
var _reste := 0.0             # fin de l'action en cours
var _impact_dans := -1.0
var _cible: Node3D
var _epee_dans := 0.0
var _epee_impact := -1.0
var _numero_coup := 0
var _contres := []            # ennemis surpris en pleine préparation
var _invulnerable := 0.0
var _esquive_direction := Vector3.ZERO
var _esquive_temps := 0.0
var _pause_souffle := 0.0
var _demandes := [0.0, 0.0, 0.0]  # appuis un peu trop tôt : temps restant pour les honorer
var _voile: StandardMaterial3D
var _pieces: Array[Node] = []


func _ready() -> void:
	_joueur = get_parent()
	_joueur.add_to_group("joueur")
	_chevalier = _joueur.get_node("Knight")
	_camera = _joueur.get_node("CameraPivot")
	_pivot_clavier = _camera.vitesse_pivot_clavier
	stats = _joueur.get_node("StatsVitales")
	stats.pv_change.connect(_sur_pv_change)

	var squelette: Skeleton3D = _chevalier.find_children("*", "Skeleton3D", true, false)[0]
	_pieces = squelette.find_children("*", "MeshInstance3D", true, false)
	_voile = effets.creer_voile()
	geste = Geste.new()
	squelette.add_child(geste)
	var clips := ["2H_Melee_Attack_Spin", "Throw", "Dodge_Forward", "Dodge_Backward",
		"Dodge_Left", "Dodge_Right", "Death_A"]
	for coup in COUPS:
		clips.append(coup[0])
	geste.preparer(clips)
	var main_droite := BoneAttachment3D.new()
	main_droite.bone_name = "handslot.r"
	squelette.add_child(main_droite)
	main_droite.add_child(load("res://assets/kaykit/adventurers/Assets/gltf/sword_1handed.gltf").instantiate())


## Tout remettre à neuf (nouvelle partie).
func recommencer() -> void:
	_annuler()
	souffle = reglages.souffle_max
	_recharges = [0.0, 0.0, 0.0]
	for i in 3:
		recharge_change.emit(i, 0.0)
	_epee_dans = 0.0
	_invulnerable = 0.0
	_demandes = [0.0, 0.0, 0.0]
	geste.arreter()


# --- Commandes ------------------------------------------------------------

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_SPACE and est_vivant():
		lancer_case(2)
		get_viewport().set_input_as_handled()


## 0 : coup puissant, 1 : poignards, 2 : esquive.
func lancer_case(index: int) -> bool:
	if not est_vivant() or index > 2:
		return false
	if index == 2 and _souffle_dans() > reglages.tampon:
		effets.refuser_esquive()
		return false
	if _peut(index):
		_demandes[index] = 0.0
		match index:
			0: _frapper_fort()
			1: _lancer_poignard()
			2: _esquiver()
		return true
	_demandes[index] = reglages.tampon
	return false


func _peut(index: int) -> bool:
	if action == Action.ESQUIVE or _recharges[index] > 0.0:
		return false
	match index:
		0: return action != Action.PUISSANT
		1: return action == Action.AUCUNE
	return souffle >= reglages.souffle_minimum


## Secondes avant d'avoir assez de souffle pour esquiver.
func _souffle_dans() -> float:
	if souffle >= reglages.souffle_minimum:
		return 0.0
	return maxf(_pause_souffle, 0.0) + (reglages.souffle_minimum - souffle) / reglages.souffle_remontee


## Un appui un peu en avance n'est pas perdu. Chaque action a sa mémoire : un
## appui sur 1 n'efface plus une esquive demandée. Pendant un autre geste, le coup
## puissant et les poignards attendent la fin du geste.
func _honorer_les_demandes(delta: float) -> void:
	for index in [2, 0, 1]:
		if _demandes[index] <= 0.0:
			continue
		if _peut(index):
			lancer_case(index)
		elif index == 2 or action == Action.AUCUNE:
			_demandes[index] -= delta


func _annuler() -> void:
	action = Action.AUCUNE
	_impact_dans = -1.0
	_epee_impact = -1.0
	_reste = 0.0
	_contres.clear()
	_joueur.collision_mask = 3
	_camera.vitesse_pivot_clavier = _pivot_clavier


# --- Esquive ----------------------------------------------------------------

func _esquiver() -> void:
	_annuler()
	action = Action.ESQUIVE
	_reste = reglages.esquive_duree
	_esquive_temps = 0.0
	_invulnerable = reglages.esquive_invulnerable
	souffle = maxf(souffle - reglages.souffle_esquive, 0.0)
	_pause_souffle = reglages.souffle_pause
	var avant: Vector3 = _joueur.devant()
	var droite := avant.cross(Vector3.UP)
	var clip := "Dodge_Forward"
	_esquive_direction = avant
	if Input.is_action_pressed("pivoter_gauche") or Input.is_action_pressed("pas_gauche"):
		_esquive_direction = -droite
		clip = "Dodge_Left"
	elif Input.is_action_pressed("pivoter_droite") or Input.is_action_pressed("pas_droite"):
		_esquive_direction = droite
		clip = "Dodge_Right"
	elif Input.is_action_pressed("reculer"):
		_esquive_direction = -avant
		clip = "Dodge_Backward"
	geste.jouer(clip, 0.0, 0.40 / reglages.esquive_duree, 0.40, true)
	# On passe entre les ennemis, et A / D ne tournent plus le héros un instant.
	_joueur.collision_mask = 1
	_camera.vitesse_pivot_clavier = 0.0
	effets.poussiere(_joueur.global_position)


## Appelée par player.gd à chaque image.
func vitesse_imposee(delta: float) -> Vector3:
	if action != Action.ESQUIVE:
		return Vector3.ZERO
	# Départ vif, arrivée douce ; la moyenne vaut 1.
	var part := clampf((_esquive_temps + delta * 0.5) / reglages.esquive_duree, 0.0, 1.0)
	_esquive_temps += delta
	return _esquive_direction * (reglages.esquive_distance / reglages.esquive_duree) * (1.6 - 1.2 * part)


# --- Coup puissant ------------------------------------------------------------

func _frapper_fort() -> void:
	_annuler()
	action = Action.PUISSANT
	_reste = reglages.puissant_duree
	_impact_dans = reglages.puissant_impact
	_recharger(0, reglages.puissant_recharge)
	# Appuyé à temps : ce coup-là ne nous touchera plus.
	for ennemi in _ennemis_a(reglages.puissant_portee + 0.3):
		if ennemi.prepare_un_coup():
			_contres.append(ennemi)
	geste.jouer("2H_Melee_Attack_Spin", 0.40, 0.30 / reglages.puissant_impact, 1.3, true)


func _impact_puissant() -> void:
	var touches := 0
	var contre := false
	for ennemi in _ennemis_a(reglages.puissant_portee + 0.3):
		var surpris: bool = ennemi in _contres or ennemi.prepare_un_coup()
		var degats: int = reglages.puissant_degats
		if surpris:
			degats = int(degats * reglages.contre_multiplicateur)
			contre = true
			contres_reussis += 1
		touches += 1
		ennemi.encaisser(degats, _vers(ennemi).normalized() * reglages.puissant_recul, true,
			reglages.contre_etourdi if surpris else 0.0)
	_contres.clear()
	effets.coup_puissant(_joueur.global_position, reglages.puissant_portee, touches, contre)


## Vrai si le coup puissant serait un contre maintenant (la case s'allume).
func contre_possible() -> bool:
	return est_vivant() and _recharges[0] <= 0.0 and _ennemis_a(reglages.puissant_portee).any(
		func(ennemi): return ennemi.prepare_un_coup())


# --- Poignards ----------------------------------------------------------------

func _lancer_poignard() -> void:
	_annuler()
	action = Action.POIGNARDS
	_reste = reglages.poignard_duree
	_impact_dans = reglages.poignard_impact
	_recharger(1, reglages.poignard_recharge)
	_cible = _plus_proche(reglages.poignard_portee)
	geste.jouer("Throw", 0.40, 0.33 / reglages.poignard_impact, 0.95)


func _envoyer_poignard() -> void:
	var depart := _joueur.global_position + HAUTEUR_TIR
	var direction: Vector3 = _joueur.devant()
	if _valide(_cible):
		direction = (_cible.global_position + HAUTEUR_TIR - depart).normalized()
	var projectile := Projectile.new()
	projectile.direction = direction
	projectile.vitesse = reglages.poignard_vitesse
	projectile.portee = reglages.poignard_portee
	projectile.degats = reglages.poignard_degats
	projectile.chemin_modele = "res://assets/kaykit/adventurers/Assets/gltf/dagger.gltf"
	projectile.tireur = _joueur.get_rid()
	projectile.add_to_group("projectiles_joueur")
	projectile.position = depart
	_joueur.get_parent().add_child(projectile)


# --- Épée automatique ---------------------------------------------------------

func _epee(delta: float) -> void:
	_epee_dans -= delta
	if _epee_impact >= 0.0:
		_epee_impact -= delta
		if _epee_impact < 0.0:
			_impact_epee()
	elif action == Action.AUCUNE and _epee_dans <= 0.0 and _valide(_cible):
		_epee_dans = reglages.epee_cadence
		_epee_impact = reglages.epee_impact
		var coup: Array = COUPS[_numero_coup % COUPS.size()]
		_numero_coup += 1
		geste.jouer(coup[0], coup[1], (coup[2] - coup[1]) / reglages.epee_impact, coup[3])


func _impact_epee() -> void:
	var portee: float = reglages.epee_portee + 0.3  # il a pu reculer pendant le geste
	var proche := _plus_proche(portee)
	var vers: Vector3 = _joueur.devant() if proche == null else _vers(proche)
	effets.balayage(_joueur.global_position, atan2(vers.x, vers.z), reglages.epee_arc,
		reglages.epee_portee, Color(0.85, 0.93, 1.0, 0.5), 0.16)
	if proche == null:
		return
	for ennemi in _ennemis_a(portee):
		if rad_to_deg(vers.angle_to(_vers(ennemi))) <= reglages.epee_arc / 2.0:
			ennemi.encaisser(reglages.epee_degats, _vers(ennemi).normalized() * reglages.recul_epee)
	geste.figer(reglages.arret_epee)


# --- À chaque image -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not est_vivant():
		geste.torsion = 0.0
		return
	for i in 3:
		if _recharges[i] > 0.0:
			_recharger(i, maxf(_recharges[i] - delta, 0.0))
	_invulnerable = maxf(_invulnerable - delta, 0.0)
	_pause_souffle -= delta
	if _pause_souffle <= 0.0:
		souffle = minf(souffle + reglages.souffle_remontee * delta, reglages.souffle_max)

	if _impact_dans >= 0.0:
		_impact_dans -= delta
		if _impact_dans < 0.0:
			if action == Action.PUISSANT:
				_impact_puissant()
			else:
				_envoyer_poignard()
	if action != Action.AUCUNE:
		_reste -= delta
		if _reste <= 0.0:
			_annuler()
			_epee_dans = minf(_epee_dans, 0.05)  # l'épée reprend aussitôt
	_honorer_les_demandes(delta)

	if action != Action.POIGNARDS:
		_cible = _plus_proche(reglages.epee_portee)
	_epee(delta)
	_regarder_la_cible(delta)
	effets.regler_voile(_voile, _pieces, Color(0.35, 0.65, 1.0, 0.45) if _invulnerable > 0.0 \
		else Color(1.0, 0.1, 0.05, effets.rouge * 0.6))


# À l'arrêt, le chevalier se tourne vers l'ennemi. En courant, il garde sa route
# et seul son buste se tourne.
func _regarder_la_cible(delta: float) -> void:
	geste.en_course = _joueur.en_deplacement
	var torsion := 0.0
	if action == Action.AUCUNE or action == Action.POIGNARDS:
		if vise_un_ennemi():
			var angle := atan2(_vers(_cible).x, _vers(_cible).z)
			_chevalier.rotation.y = lerp_angle(_chevalier.rotation.y, angle, minf(18.0 * delta, 1.0))
		elif _valide(_cible):
			torsion = clampf(angle_difference(_chevalier.rotation.y,
				atan2(_vers(_cible).x, _vers(_cible).z)), -1.4, 1.4)
	geste.torsion = lerpf(geste.torsion, torsion, minf(14.0 * delta, 1.0))


## Lue par player.gd : faux = il ramène le chevalier dans le cap du héros.
func vise_un_ennemi() -> bool:
	return not _joueur.en_deplacement and action != Action.ESQUIVE and _valide(_cible)


# --- Dégâts reçus ---------------------------------------------------------------

func recevoir_degats(montant: int, source: Node = null) -> void:
	if not est_vivant():
		return
	if _invulnerable > 0.0:
		esquives_reussies += 1
		effets.texte(_joueur.global_position + Vector3.UP * 2.2, "Esquivé", Color(0.6, 0.85, 1.0), 48)
		return
	if source != null and source in _contres:
		return
	coups_recus += 1
	effets.joueur_touche()
	stats.blesser(montant)


func est_vivant() -> bool:
	return stats != null and not stats.est_mort()


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv > 0 or geste == null:
		return
	_annuler()
	geste.jouer("Death_A", 0.0, 1.2, 10.0, true, true)
	effets.regler_voile(_voile, _pieces, Color(0, 0, 0, 0))
	get_tree().call_group("projectiles_joueur", "queue_free")
	tombe.emit()


# --- Petits outils ----------------------------------------------------------------

func _recharger(index: int, restant: float) -> void:
	_recharges[index] = restant
	recharge_change.emit(index, restant)


func _vers(ennemi: Node3D) -> Vector3:
	var vers := ennemi.global_position - _joueur.global_position
	return Vector3(vers.x, 0.0, vers.z)


# Sans type : un ennemi mort a pu être supprimé entre-temps.
func _valide(ennemi) -> bool:
	return is_instance_valid(ennemi) and ennemi.est_vivant()


func _ennemis_a(portee: float) -> Array:
	return get_tree().get_nodes_in_group("ennemis").filter(func(ennemi):
		return ennemi.est_vivant() and _vers(ennemi).length() <= portee \
			and absf(ennemi.global_position.y - _joueur.global_position.y) < 2.0)


func _plus_proche(portee: float) -> Node3D:
	var meilleur: Node3D = null
	for ennemi in _ennemis_a(portee):
		if meilleur == null or _vers(ennemi).length() < _vers(meilleur).length():
			meilleur = ennemi
	return meilleur
