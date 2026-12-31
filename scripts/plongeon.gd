extends Node3D
## =============================================================================
## plongeon.gd — Du vol plané, piquer l'épée en avant et s'écraser sur l'ennemi
## =============================================================================
## Touche 1 en vol plané : la voile se ferme, le héros reste suspendu un instant, puis
## fond sur l'ennemi visé, ou là où regarde la caméra (on le dirige en regardant). Le
## choc blesse et repousse tout autour, d'autant plus fort qu'il est tombé de haut.
##
## Juste avant de toucher, l'épée brille : la touche de saut à cet instant le fait
## rebondir, la voile se rouvre, et il peut replonger. Le rebond rend presque toute la
## hauteur s'il a touché quelqu'un, bien moins sinon. Raté, il reste planté dans le sol,
## sans défense, le temps d'en retirer son arme. Une seule pression compte par plongeon.
##
## Tomber de haut blesse, ici comme ailleurs (degats_de_chute.gd, la règle de la carte),
## compté depuis le départ du plongeon. Raté, il paie toute sa chute ; un ennemi dessous
## l'amortit ; rebondir au bon moment l'annule.
##
## Système « plongeon » (data/systemes.json), réglages dans data/plongeon.json.
##   /plongeon : t'envoie en l'air au-dessus d'un groupe d'ennemis debout, au sud de la plaine.
## Ce script décide ; plongeon_vue.gd montre.

signal parti
## [param force] : de 0 (tombé de bas) à 1. [param touches] : les ennemis blessés.
signal choc(point: Vector3, normale: Vector3, force: float, touches: Array)
signal rebondi
signal fini

const Bousculade := preload("res://scripts/bousculade.gd")
const Calques := preload("res://scripts/calques.gd")
const Chute := preload("res://scripts/degats_de_chute.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Coulisses := preload("res://scripts/coulisses.gd")
const ChampDesMorts := preload("res://scripts/lieux/champ/champ_des_morts.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Vue := preload("res://scripts/plongeon_vue.gd")
const GESTE := "2H_Melee_Attack_Chop"
## Le geste du choc ; tant qu'il joue, animation_chevalier.gd laisse la place.
const BIBLIOTHEQUE := "plongeon"
## Au-delà, en une image, il a été emmené ailleurs (mort, retour au départ).
const SAUT_DE_POSITION := 3.0

enum Etat { REPOS, SUSPENDU, PLONGE, AU_SOL }

var reglages: Dictionary
var etat := Etat.REPOS
var direction := Vector3.DOWN
var rebonds := 0  ## à la suite, depuis le premier plongeon

var _joueur: CharacterBody3D
var _vol: Node3D
var _combat: Node
var _cible: Node3D
var _haut := 0.0
var _temps := 0.0     # dans l'étape en cours
var _repos := 0.0     # ce qu'il reste à passer planté dans le sol
var _saut := INF      # secondes depuis que la touche de saut est pressée
var _saut_pris := false
var _a_touche := false
var _chute := 0.0     # m tombés, pas encore payés
var _force := 0.0
var _avant := Vector3.ZERO


func _ready() -> void:
	set_physics_process(false)
	set_process_input(false)
	if not Catalogue.systeme_actif("plongeon"):
		return
	reglages = Catalogue.reglages_plongeon()
	add_to_group("plongeon")
	Commandes.ajouter("plongeon", "t'envoie en l'air au-dessus d'un groupe d'ennemis : touche 1 pour plonger", commande)
	_trouver_le_heros.call_deferred()
	add_child(Vue.new())
	set_process_input(true)


# Le héros de cet écran. À plusieurs, chacun aura son propre nœud.
func _trouver_le_heros() -> void:
	_joueur = get_tree().get_first_node_in_group("joueur")
	_vol = _joueur.get_node("VolPlane")
	_combat = _joueur.get_node("CombatJoueur")
	AnimationsKayKit.charger(_joueur.animation_player, _joueur.knight, BIBLIOTHEQUE, [reglages["choc_geste"]], [])
	_vol.vol_change.connect(func(en_vol: bool) -> void:
		if not en_vol and etat == Etat.REPOS:
			rebonds = 0)


func heros() -> CharacterBody3D:
	return _joueur


func en_cours() -> bool:
	return etat != Etat.REPOS


# Avant l'interface, qui refuserait la touche 1 en vol. Étourdi, ni plongeon ni rebond.
func _input(evenement: InputEvent) -> void:
	if _joueur == null or evenement.is_echo() or Etourdissement.est_etourdi(_joueur):
		return
	if evenement.is_action_pressed("objet_1") and peut_plonger():
		plonger()
	elif evenement.is_action_pressed("sauter") and en_cours():
		if not _saut_pris:
			_saut_pris = true
			_saut = 0.0
	else:
		return
	get_viewport().set_input_as_handled()


## En vol plané, assez haut, et vivant.
func peut_plonger() -> bool:
	return etat == Etat.REPOS and _vol.actif() and _vol.etat == _vol.Etat.PLANE and _combat.est_vivant() \
			and _hauteur() >= float(reglages["hauteur_min_m"])


func plonger() -> void:
	_cible = _cible_visee()
	etat = Etat.SUSPENDU
	_temps = 0.0
	_saut = INF
	_saut_pris = false
	_a_touche = false
	_haut = _joueur.global_position.y
	_avant = _joueur.global_position
	direction = _vers_le_but()
	_vol.arreter("plongeon")
	_vol.set_physics_process(false)  # il décroche un joueur immobile
	_joueur.set_physics_process(false)  # ni marche ni gravité : c'est ici qu'il avance
	_joueur.velocity = Vector3.ZERO
	var trajet := _hauteur() / maxf(-direction.y, 0.2) / float(reglages["vitesse"])
	_combat._jouer(GESTE, (float(reglages["elan_s"]) + trajet) / 0.62)  # la lame s'abat au choc
	_noter("départ en %s, à %.0f m du sol, vers %s" % [_debug().lieu(_joueur.global_position), _hauteur(),
		_debug().id_de(_cible) if _cible != null else "le sol"])
	parti.emit()
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_temps += delta
	_saut += delta
	if not _combat.est_vivant() or _joueur.global_position.distance_to(_avant) > SAUT_DE_POSITION:
		_finir()
		return
	match etat:
		Etat.SUSPENDU:
			_se_tourner(1.0)
			if _temps >= float(reglages["elan_s"]):
				etat = Etat.PLONGE
				_temps = 0.0
		Etat.PLONGE:
			_foncer(delta)
		Etat.AU_SOL:
			if _saut_pris and _saut <= _temps + float(reglages["fenetre_avant_s"]) \
					and _temps <= float(reglages["fenetre_apres_s"]):
				_rebondir()
			elif _chute > 0.0 and _temps > float(reglages["fenetre_apres_s"]):
				_payer_la_chute()
			elif _temps >= _repos:
				_finir()
	if is_inside_tree() and en_cours():
		_avant = _joueur.global_position


func _foncer(delta: float) -> void:
	var voulue := _vers_le_but()
	var angle := direction.angle_to(voulue)
	if angle > 0.001:
		direction = direction.slerp(voulue, minf(1.0, deg_to_rad(float(reglages["virage_deg_s"])) * delta / angle)).normalized()
	var allure := float(reglages["vitesse"]) * minf(1.0, 0.35 + _temps * 5.0)
	_joueur.velocity = direction * allure
	_joueur.move_and_slide()
	_se_tourner(0.5)
	if _vol._dans_l_eau():
		_joueur.velocity = Vector3.DOWN * 4.0
		_noter("dans l'eau, en %s" % _debug().lieu(_joueur.global_position))
		_finir()
	elif _joueur.get_slide_collision_count() > 0:
		var contact := _joueur.get_slide_collision(0)
		_s_ecraser(contact.get_position(), contact.get_normal())
	elif _cible != null and is_instance_valid(_cible) and Explosion.distance_au_corps(_joueur.global_position + Vector3.UP, _cible) < 1.2:
		_s_ecraser(_joueur.global_position, Vector3.UP)
	elif _temps > float(reglages["duree_max_s"]):
		_finir()


## Secondes avant de toucher, à cette allure ; INF s'il n'y a rien devant.
func avant_le_choc() -> float:
	if etat != Etat.PLONGE:
		return INF
	var ici := _joueur.global_position
	var touche := _rayon(ici, ici + direction * 60.0, _joueur.collision_mask)
	return INF if touche.is_empty() else ici.distance_to(touche["position"]) / float(reglages["vitesse"])


func _s_ecraser(point: Vector3, normale: Vector3) -> void:
	var tombe := maxf(_haut - _joueur.global_position.y, 0.0)
	_force = clampf(inverse_lerp(float(reglages["hauteur_min_m"]), float(reglages["hauteur_pleine_m"]), tombe), 0.0, 1.0)
	etat = Etat.AU_SOL
	_temps = 0.0
	_joueur.velocity = Vector3.ZERO
	_se_redresser()
	_mettre_un_genou_a_terre()
	get_tree().call_group("degats_de_chute", "se_rattraper", _joueur)  # comptée ici, pas deux fois
	_chute = tombe
	var touches := _blesser_autour(_joueur.global_position)
	_a_touche = not touches.is_empty()
	_repos = float(reglages["repos_touche_s" if _a_touche else "repos_rate_s"])
	_noter("choc en %s : tombé de %.0f m, %d touché(s)" % [_debug().lieu(point), tombe, touches.size()])
	choc.emit(point, normale, _force, touches)


func _blesser_autour(centre: Vector3) -> Array:
	var rayon := lerpf(reglages["rayon_min_m"], reglages["rayon_max_m"], _force)
	var touches: Array = []
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if ennemi.get("personnage") == null or not ennemi.est_vivant() or Coulisses.y_est(ennemi) \
				or Explosion.distance_au_corps(centre + Vector3.UP, ennemi) > rayon:
			continue
		if Explosion.voit(self, centre + Vector3.UP, ennemi.global_position + Explosion.HAUTEUR_CORPS, ennemi) \
				or Explosion.voit(self, centre + Vector3.UP * 1.7, ennemi.global_position + Explosion.HAUTEUR_TETE, ennemi):
			touches.append(ennemi)
	for ennemi: Node3D in touches:
		var colosse: bool = ennemi.has_method("repoussable") and not ennemi.repoussable() \
				or "rayon_corps" in ennemi and ennemi.rayon_corps > 0.0
		var sorte := "du_colosse" if colosse else "de_l_ennemi"
		var part := lerpf(reglages["part_%s_min" % sorte], reglages["part_%s_max" % sorte], _force)
		if not colosse:
			Bousculade.bousculer(ennemi, ennemi.global_position - centre + direction * 0.5, float(reglages["recul_m"]) * (0.5 + 0.5 * _force))
		_debug().annoncer_coup("plongeon")
		Explosion.blesser(ennemi, roundi(ennemi.personnage.obtenir_pv_max() * part))
	return touches


# Trop tard pour rebondir : la chute blesse, selon la règle de la carte.
func _payer_la_chute() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	var perte := roundi(Chute.degats(_chute, personnage.obtenir_pv_max(), personnage.reduction_chute())
			* float(reglages["chute_touche" if _a_touche else "chute_rate"]))
	_chute = 0.0
	if perte <= 0 or not Catalogue.systeme_actif("degats_de_chute"):
		return
	_debug().annoncer_attaque("chute", "plongeon")
	_joueur.get_node("StatsVitales").blesser(perte)
	_noter("la chute lui coûte %d points de vie" % perte)


# La hauteur rendue dépend de celle d'où il est tombé : elle finit par s'épuiser.
func _rebondir() -> void:
	var tombe := maxf(_haut - _joueur.global_position.y, 0.0)
	var hauteur := clampf(tombe * float(reglages["rebond_touche" if _a_touche else "rebond_vide"]),
			float(reglages["rebond_min_m"]), float(reglages["rebond_max_m"]))
	var suite := rebonds + 1
	_finir()
	rebonds = suite
	_noter("rebond n° %d, de %.0f m" % [suite, hauteur])
	_vol.decoller({"hauteur_saut": hauteur, "vitesse_montee": reglages["vitesse_du_rebond"]}, false, "rebond")
	rebondi.emit()


func _finir() -> void:
	etat = Etat.REPOS
	rebonds = 0
	_chute = 0.0
	set_physics_process(false)
	_se_redresser()
	_cible = null
	_joueur.set_physics_process(true)
	_vol.set_physics_process(true)
	_joueur.reprendre_animation()
	fini.emit()


# --- Où il va ---------------------------------------------------------------------

func _hauteur() -> float:
	var ici := _joueur.global_position
	var sol := _rayon(ici, ici + Vector3.DOWN * 300.0, Calques.OBSTACLES)
	return 300.0 if sol.is_empty() else ici.y - sol["position"].y


func _cible_visee() -> Node3D:
	var ciblage := _joueur.get_node_or_null("Ciblage")
	var cible: Node3D = ciblage.cible_actuelle() if ciblage != null else null
	if cible == null or not cible.est_vivant() or cible.global_position.y > _joueur.global_position.y - 2.0 \
			or cible.global_position.distance_to(_joueur.global_position) > float(reglages["portee_cible_m"]):
		return null
	return cible


# Vers l'ennemi visé, sinon vers ce que la caméra a en son centre ; toujours en descendant.
func _vers_le_but() -> Vector3:
	var ici := _joueur.global_position
	var but: Vector3
	if _cible != null and is_instance_valid(_cible) and _cible.est_vivant():
		but = _cible.global_position
	else:
		var camera := get_viewport().get_camera_3d()
		var devant := -camera.global_basis.z
		var vu := _rayon(camera.global_position, camera.global_position + devant * 250.0, Calques.OBSTACLES)
		but = camera.global_position + devant * 60.0 if vu.is_empty() else vu["position"]
	var vers := (but - ici).normalized()
	var plat := Vector3(vers.x, 0.0, vers.z)
	if plat.length() < 0.01:
		return Vector3.DOWN
	var pente := clampf(asin(clampf(-vers.y, -1.0, 1.0)), deg_to_rad(float(reglages["pente_min_deg"])), PI / 2.0)
	return plat.normalized() * cos(pente) + Vector3.DOWN * sin(pente)


func _rayon(de: Vector3, a: Vector3, masque: int) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(de, a, masque, [_joueur.get_rid()]))


# La tête la première, dans le sens de la chute.
func _se_tourner(poids: float) -> void:
	var chevalier: Node3D = _joueur.knight
	_joueur.cap = atan2(direction.x, direction.z)
	chevalier.rotation.y = lerp_angle(chevalier.rotation.y, _joueur.cap, poids)
	chevalier.rotation.x = lerpf(chevalier.rotation.x, asin(clampf(-direction.y, 0.0, 1.0)) * 0.7, poids * 0.5)
	chevalier.rotation.z = 0.0


# Le clip est pris à un moment précis, et n'avance presque plus : il tient la pose.
func _mettre_un_genou_a_terre() -> void:
	var lecteur: AnimationPlayer = _joueur.animation_player
	var clip := BIBLIOTHEQUE + "/" + String(reglages["choc_geste"])
	if not lecteur.has_animation(clip):
		_noter("genou à terre impossible : pas de clip %s" % clip)
		return
	_noter("un genou à terre (%s, à %.0f %% du clip)" % [clip, float(reglages["choc_moment"]) * 100.0])
	lecteur.play(clip, 0.0, 0.04)
	lecteur.seek(lecteur.get_animation(clip).length * float(reglages["choc_moment"]), true)


func _se_redresser() -> void:
	_joueur.knight.rotation.x = 0.0
	_joueur.knight.rotation.z = 0.0


# --- La commande ------------------------------------------------------------------

func commande(_arguments: PackedStringArray) -> String:
	if _joueur == null or not _combat.est_vivant() or _vol.actif() or en_cours():
		return "Pas maintenant : pose-toi d'abord."
	# La plaine : du ciel, on y voit les ennemis. Loin du héros ils n'existent pas encore
	# (bulle_ennemis.gd) : on lit leurs postes.
	var ici := Vector3(reglages["essai_x"], 0.0, reglages["essai_z"])
	var la := Vector3.INF
	for bulle in get_tree().get_nodes_in_group("postes_ennemis"):
		for poste: Dictionary in bulle.obtenir_postes():
			var place: Vector3 = poste["position"] * Vector3(1.0, 0.0, 1.0)
			# Un mort couché sous terre ne se voit ni ne se touche : un groupe debout.
			if poste["vivant"] and place.distance_to(ici) < la.distance_to(ici) \
					and not ChampDesMorts.y_dort(get_tree(), place, str(poste["id_pnj"])):
				la = place
	if la == Vector3.INF:
		return "Aucun ennemi sur la carte."
	var ecart := ici - la
	ecart = ecart.normalized() if ecart.length() > 1.0 else Vector3.BACK
	var point := la + ecart * float(reglages["essai_recul_m"])
	var sol := _rayon(point + Vector3.UP * 60.0, point + Vector3.DOWN * 30.0, Calques.OBSTACLES)
	_joueur.global_position = (point if sol.is_empty() else sol["position"]) + Vector3.UP * 0.2
	_joueur.velocity = Vector3.ZERO
	_joueur.cap = atan2(-ecart.x, -ecart.z)
	_joueur.camera_rig.tourner(angle_difference(_joueur.camera_rig.rotation.y, _joueur.cap + PI), 0.0, false)
	_joueur.reset_physics_interpolation()
	_vol.decoller({"hauteur_saut": reglages["essai_hauteur_m"]}, false, "/plongeon")
	return "En haut : 1 pour plonger. L'épée brille : saute."


func _noter(message: String) -> void:
	_debug().noter("plongeon", message)


func _debug() -> Node:
	return get_node("/root/Debug")
