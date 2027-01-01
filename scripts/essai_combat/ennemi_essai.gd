extends "res://scripts/ennemi.gd"
## Squelette du brouillon. Il court à sa place autour du joueur, annonce son
## coup, puis frappe là où il regardait :
##   orange = il vise encore, rouge = il ne peut plus changer de direction.

enum Phase { APPROCHE, PREPARE, SUITE, SONNE }

## Clip d'attaque -> [bras levé à partir de, jusqu'à, impact], en secondes du clip.
const GESTES := {
	"1H_Melee_Attack_Chop": [0.40, 0.50, 0.60],
	"1H_Melee_Attack_Slice_Diagonal": [0.20, 0.32, 0.42],
	"2H_Melee_Attack_Chop": [0.45, 0.66, 0.85],
}
const DUREE_COUP := 0.13  # fin de la préparation : l'arme s'abat

var reglages: RefCounted
var effets: Node
var essai: Node
var rapide := false
## Angle autour du joueur et distance, donnés par essai_combat.gd.
var place_angle := 0.0
var place_rayon := 1.6
var cache_depuis := 0.0  # secondes sans être vu du joueur

var phase: Phase = Phase.APPROCHE
var _temps := 0.0
var _repos := 0.0
var _poussee := Vector3.ZERO
var _fige := 0.0
var _allure := 1.0
var _angle := 0.0
var _en_marche := true
var _eclair := 0.0
var _voile: StandardMaterial3D
var _pieces: Array[Node] = []


func _ready() -> void:
	super()
	_ajouter_animations(["Idle_Combat", "Cheer"])
	distance_abandon = 0.0
	personnage.definir_pv_max(reglages.squelette_pv)
	personnage.definir_pv(reglages.squelette_pv)
	vitesse = reglages.rapide_vitesse if rapide else reglages.squelette_vitesse
	collision_mask = 1  # ils se repoussent entre eux sans se bloquer
	_pieces = modele_racine.find_children("*", "MeshInstance3D", true, false)
	_voile = effets.creer_voile()
	_repos = randf_range(0.0, 0.3)
	_joueur = get_tree().get_first_node_in_group("joueur")
	_angle = atan2(_vers_joueur().x, _vers_joueur().z)
	modele_racine.global_rotation.y = _angle
	if rapide:
		modele_racine.scale = Vector3.ONE * 0.9
	_animer(anim_poursuite, vitesse / 3.5)


func _ajouter_animations(noms: Array) -> void:
	var source: AnimationPlayer = modele_racine.find_children("*", "AnimationPlayer", true, false)[0]
	var bibliotheque := lecteur.get_animation_library(bibliotheque_animations)
	for nom in noms:
		if not bibliotheque.has_animation(nom):
			var anim := source.get_animation(nom).duplicate() as Animation
			anim.loop_mode = Animation.LOOP_LINEAR
			bibliotheque.add_animation(nom, anim)


func prepare_un_coup() -> bool:
	return phase == Phase.PREPARE and est_vivant()


func figer(duree: float) -> void:
	_fige = duree


func _physics_process(delta: float) -> void:
	_eclair = maxf(_eclair - delta, 0.0)
	if _fige > 0.0:
		_fige -= delta
		lecteur.speed_scale = 0.0
		_colorer()
		return
	lecteur.speed_scale = _allure
	velocity = Vector3(0.0, 0.0 if is_on_floor() else velocity.y - gravite * delta, 0.0)
	_temps += delta
	match phase:
		Phase.APPROCHE: _approcher(delta)
		Phase.PREPARE: _preparer(delta)
		Phase.SUITE:
			if _temps >= reglages.squelette_suite:
				_repos = randf_range(reglages.squelette_repos_min, reglages.squelette_repos_max)
				_passer(Phase.APPROCHE)
		Phase.SONNE:
			if _temps >= _repos:
				_repos = 0.3
				_passer(Phase.APPROCHE)
	_s_ecarter()
	velocity += _poussee
	_poussee = _poussee.move_toward(Vector3.ZERO, 18.0 * delta)
	move_and_slide()
	if phase == Phase.APPROCHE and _en_marche and _vers_joueur().length() > 2.0:
		_contourner(delta, _joueur.global_position)  # un arbre sur le chemin
	modele_racine.global_rotation.y = lerp_angle(modele_racine.global_rotation.y, _angle,
		minf(14.0 * delta, 1.0))
	# Le modèle bascule en arrière quand il est touché, puis se redresse.
	modele_racine.rotation.x = lerpf(modele_racine.rotation.x, 0.0, minf(10.0 * delta, 1.0))
	_colorer()


func _approcher(delta: float) -> void:
	var vers := _vers_joueur()
	if not _joueur_vivant():
		_animer("Cheer")
		return
	_repos -= delta
	_angle = atan2(vers.x, vers.z)
	if vers.length() <= reglages.squelette_distance_attaque and _repos <= 0.0 and essai.peut_attaquer():
		essai.noter_attaque()
		_passer(Phase.PREPARE)
		var geste: Array = GESTES[anim_attaque]
		var attente: float = reglages.squelette_preparation - DUREE_COUP
		_animer(anim_attaque, geste[0] / (attente * 0.6), true)
		return

	# Aller à sa place en tournant autour du joueur, sans lui passer au travers.
	var mon_angle := atan2(-vers.x, -vers.z)
	var ecart := angle_difference(mon_angle, place_angle)
	var rayon := place_rayon
	if absf(ecart) > 0.6:
		ecart = clampf(ecart, -0.6, 0.6)
		rayon = maxf(place_rayon, 2.2)
	var but := _joueur.global_position + Vector3(sin(mon_angle + ecart), 0.0, cos(mon_angle + ecart)) * rayon
	var trajet := Vector3(but.x - global_position.x, 0.0, but.z - global_position.z)
	_en_marche = trajet.length() > (0.2 if _en_marche else 0.6)
	if not _en_marche:
		_animer("Idle_Combat")
		return
	var direction := trajet.normalized()
	if vers.length() > 8.0:
		direction = _vers_prochain_point(delta, _joueur.global_position)
	if _detour_restant > 0.0:
		_detour_restant -= delta
		direction = _detour
	if vers.length() > 4.0:
		_angle = atan2(direction.x, direction.z)
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	_animer(anim_poursuite, vitesse / 3.5)


func _preparer(_delta: float) -> void:
	var duree: float = reglages.squelette_preparation
	var geste: Array = GESTES[anim_attaque]
	var attente := duree - DUREE_COUP
	var devant := Vector3(sin(_angle), 0.0, cos(_angle))
	if _temps < duree * reglages.squelette_suivi:
		var vers := _vers_joueur()
		_angle = atan2(vers.x, vers.z)
		if vers.length() > 1.4:
			velocity.x = devant.x * reglages.squelette_marche_prepa
			velocity.z = devant.z * reglages.squelette_marche_prepa
	if _temps >= attente:
		_allure = (geste[2] - geste[1]) / DUREE_COUP
		if _vers_joueur().length() > 1.2:
			velocity.x = devant.x * reglages.squelette_elan / DUREE_COUP
			velocity.z = devant.z * reglages.squelette_elan / DUREE_COUP
	elif _temps >= attente * 0.6:
		_allure = (geste[1] - geste[0]) / (attente * 0.4)  # le bras reste levé
	if _temps >= duree:
		_allure = 1.0
		_passer(Phase.SUITE)
		_frapper(devant)


func _frapper(devant: Vector3) -> void:
	effets.balayage(global_position, _angle, reglages.squelette_angle, reglages.squelette_portee,
		Color(1.0, 0.25, 0.1, 0.4), 0.14)
	var vers := _vers_joueur()
	if vers.length() <= reglages.squelette_portee \
			and rad_to_deg(devant.angle_to(vers)) <= reglages.squelette_angle / 2.0:
		_joueur.get_node("CombatJoueur").recevoir_degats(reglages.squelette_degats, self)


## Touché par le joueur. [param interrompt] : seul le coup puissant arrête son geste.
func encaisser(montant: int, poussee: Vector3, interrompt := false, etourdi := 0.0) -> void:
	if not est_vivant():
		return
	_eclair = 0.09
	personnage.modifier_pv(-montant)
	var elan := poussee.normalized()
	effets.eclats(global_position + Vector3.UP * 1.1, elan, 5, global_position.y)
	if not personnage.est_vivant():
		_exploser(poussee)
		return
	modele_racine.rotation.x = -0.22
	if interrompt:
		_poussee = poussee
		_repos = maxf(etourdi, 0.35)
		_passer(Phase.SONNE)
		_animer("Hit_B", 0.5 if etourdi > 0.0 else 1.0, true)
		if etourdi > 0.0:
			effets.texte(global_position + Vector3.UP * 2.4, "Sonné", Color(1.0, 0.9, 0.3), 48)
	else:
		_fige = reglages.arret_epee
		if phase != Phase.PREPARE:
			_poussee = poussee


## Appelée par projectile.gd (le poignard).
func subir_degats(montant: int) -> void:
	encaisser(montant, -_vers_joueur().normalized() * 2.0)


func oublier_joueur() -> void:
	pass


func _exploser(poussee: Vector3) -> void:
	etat = Etat.MORT
	set_physics_process(false)
	remove_from_group("ennemis")
	effets.exploser(self, poussee)
	mort.emit()
	queue_free()


# Ils se poussent doucement au lieu de se superposer.
func _s_ecarter() -> void:
	for autre in essai.ennemis:
		if autre == self or not is_instance_valid(autre) or not autre.est_vivant():
			continue
		var ecart: Vector3 = global_position - autre.global_position
		ecart.y = 0.0
		if ecart.length() < 1.0:
			if ecart.length() < 0.01:
				ecart = Vector3(randf() - 0.5, 0.0, randf() - 0.5)
			velocity += ecart.normalized() * (1.0 - ecart.length()) * 6.0


func _colorer() -> void:
	var couleur := Color(0, 0, 0, 0)
	if _eclair > 0.0:
		couleur = Color(1.0, 1.0, 1.0, 0.9)
	elif phase == Phase.PREPARE:
		var part: float = _temps / reglages.squelette_preparation
		couleur = Color(1.0, 0.55, 0.05, 0.25 + 0.3 * part) if part < reglages.squelette_suivi \
			else Color(1.0, 0.08, 0.02, 0.65 + 0.2 * sin(_temps * 50.0))
	elif phase == Phase.SONNE and _repos > 0.5:
		couleur = Color(1.0, 0.9, 0.2, 0.25 + 0.15 * sin(_temps * 14.0))
	effets.regler_voile(_voile, _pieces, couleur)


func _vers_joueur() -> Vector3:
	var vers := _joueur.global_position - global_position
	return Vector3(vers.x, 0.0, vers.z)


func _passer(nouvelle: Phase) -> void:
	phase = nouvelle
	_temps = 0.0


func _animer(nom: String, allure := 1.0, depuis_le_debut := false) -> void:
	_allure = allure
	lecteur.speed_scale = allure
	var complet := bibliotheque_animations + "/" + nom
	if not depuis_le_debut and lecteur.current_animation == complet:
		return
	if not lecteur.has_animation(complet):
		return
	if depuis_le_debut:
		lecteur.stop()
	lecteur.play(complet, 0.12)
