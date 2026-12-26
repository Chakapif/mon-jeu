extends "res://scripts/pnj.gd"
## =========================================================================
## ennemi.gd — PNJ hostile de corps à corps (étape 2.5)
## =========================================================================
## Le modèle, les animations et le Personnage viennent de pnj.gd ; ici, il n'y a
## que le comportement de combat. Ses réglages sont lus dans le catalogue
## (scripts/bdd/data/pnjs.json) d'après "id_pnj".
##
## Machine à états, un seul état à la fois :
##
##   REPOS      immobile, attend que le joueur approche
##      | joueur à moins de "distance_detection"
##      v
##   POURSUITE  court vers le joueur <---------------.
##      | joueur à moins de "portee_attaque"         | joueur hors de portée
##      v                                            |
##   ATTAQUE    frappe toutes les "cadence_attaque" -'
##
##   TOUCHE     courte réaction quand il est frappé, puis POURSUITE
##   RETOUR     à plus de "distance_abandon" de son poste, ou joueur mort : il
##              rentre. Il ignore le joueur tant qu'il n'est pas à moins de 5 m
##              de son poste ; arrivé là, il retrouve tous ses PV (provisoire)
##   MORT       à 0 point de vie : tombe, ne bloque plus ; s'il réapparaît, le
##              corps disparaît et un nouveau revient (voir reapparition.gd)
##
## Pour contourner murs et arbres, l'ennemi suit le
## chemin donné par navigation_ennemis.gd. Sans chemin, il va tout droit ; et
## s'il bute quand même sur un obstacle, il le longe un instant.

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR }

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Reapparition := preload("res://scripts/reapparition.gd")
const RECALCUL_CHEMIN := 0.25  # secondes entre deux recherches de chemin
const RAYON_REPRISE := 5.0     # à cette distance du poste, il repère à nouveau

# Recopiés du catalogue au démarrage (voir pnjs.json).
var pv_max: int
var degats: int                 # PV retirés au joueur par coup
var cadence_attaque: float      # secondes entre deux coups
var delai_impact: float         # secondes avant que le coup parti touche
var portee_attaque: float       # mètres, de centre à centre
var distance_detection: float   # mètres
var distance_abandon: float     # mètres depuis son poste (0 = n'abandonne jamais)
var vitesse: float              # m/s (le joueur fait 5 : on peut fuir)
var duree_reaction: float       # immobilisation quand il est touché
var niveaux_donnes: int         # niveaux gagnés par le joueur quand il meurt
var experience_donnee: int      # expérience gagnée par le joueur quand il meurt
var reapparition: float         # secondes avant le retour (0 = jamais)
var duree_cadavre: float        # secondes avant que le corps disparaisse
var gravite: float = 18.0

var etat: Etat = Etat.REPOS
var poste: Vector3       # là où il a été posé (position dans le monde)

var _joueur: Node3D
var _depart: Transform3D  # posture du départ, reprise à la réapparition
var _recharge := 0.0      # temps restant avant de pouvoir refrapper
var _impact_dans := -1.0  # temps restant avant que le coup parti touche (-1 = aucun)
var _reaction := 0.0
var _bloque := 0.0           # depuis combien de temps il n'avance plus
var _detour := Vector3.ZERO  # direction suivie pour contourner un obstacle
var _detour_restant := 0.0
var _navigation: Node
var _chemin := PackedVector3Array()
var _point := 0                 # prochain point du chemin à atteindre
var _chemin_perime_dans := 0.0

@onready var collision: CollisionShape3D = $Collision


func _init() -> void:
	bibliotheque_animations = "ennemi"


func _ready() -> void:
	add_to_group("ennemis")
	super()
	if donnees["attitude"] != "hostile":
		push_warning("ennemi.gd : '%s' n'est pas hostile dans le catalogue" % id_pnj)
	pv_max = donnees["points_de_vie"]
	degats = donnees["degats"]
	cadence_attaque = donnees["cadence_attaque"]
	delai_impact = donnees["delai_impact"]
	portee_attaque = donnees["portee_attaque"]
	distance_detection = donnees["distance_detection"]
	vitesse = donnees["vitesse"]
	duree_reaction = donnees["duree_reaction"]
	distance_abandon = donnees["distance_abandon"]
	niveaux_donnes = donnees["niveaux_donnes"]
	experience_donnee = donnees["experience_donnee"]
	reapparition = donnees["reapparition"]
	duree_cadavre = donnees["duree_cadavre"]
	_depart = transform
	poste = global_position
	_navigation = Navigation.pour(self)


func _physics_process(delta: float) -> void:
	_recharge = maxf(_recharge - delta, 0.0)

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravite * delta
	velocity.x = 0.0
	velocity.z = 0.0

	if _joueur == null or not is_instance_valid(_joueur):
		_joueur = get_tree().get_first_node_in_group("joueur") as Node3D

	var du_poste := Vector2(poste.x - global_position.x, poste.z - global_position.z).length()
	if distance_abandon > 0.0 and du_poste > distance_abandon:
		_changer_etat(Etat.RETOUR)

	if _joueur == null or not _joueur_vivant():
		if etat != Etat.REPOS:
			_changer_etat(Etat.RETOUR)
		if etat == Etat.RETOUR:
			_rentrer(delta, du_poste)
	elif etat == Etat.RETOUR:
		var ecart := _joueur.global_position - global_position
		if du_poste <= RAYON_REPRISE and Vector2(ecart.x, ecart.z).length() <= distance_detection:
			_soigner()
			_changer_etat(Etat.POURSUITE)
		else:
			_rentrer(delta, du_poste)
	else:
		var vers_joueur := _joueur.global_position - global_position
		var distance := Vector2(vers_joueur.x, vers_joueur.z).length()
		var a_portee := distance <= portee_attaque and absf(vers_joueur.y) < 2.0

		match etat:
			Etat.REPOS:
				if distance <= distance_detection:
					_changer_etat(Etat.POURSUITE)
			Etat.POURSUITE:
				if a_portee:
					_changer_etat(Etat.ATTAQUE)
				else:
					_avancer(delta, _joueur.global_position)
			Etat.ATTAQUE:
				_attaquer(delta, vers_joueur, a_portee)
			Etat.TOUCHE:
				_reaction -= delta
				if _reaction <= 0.0:
					_changer_etat(Etat.POURSUITE)

	move_and_slide()
	if etat == Etat.POURSUITE:
		_contourner(delta, _joueur.global_position)
	elif etat == Etat.RETOUR:
		_contourner(delta, poste)


func _avancer(delta: float, cible: Vector3) -> void:
	var direction := _vers_prochain_point(delta, cible)
	if _detour_restant > 0.0:
		_detour_restant -= delta
		direction = _detour
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	_regarder(direction)


func _rentrer(delta: float, du_poste: float) -> void:
	if du_poste <= RAYON_REPRISE:
		_soigner()
	if du_poste > 0.5:
		_avancer(delta, poste)
		return
	_changer_etat(Etat.REPOS)
	_regarder(_depart.basis.z)


func _soigner() -> void:
	if personnage.obtenir_pv() < pv_max:
		personnage.definir_pv(pv_max)


## Direction à suivre : le prochain point du chemin, sinon tout droit.
func _vers_prochain_point(delta: float, cible: Vector3) -> Vector3:
	_chemin_perime_dans -= delta
	if _chemin_perime_dans <= 0.0:
		# Un peu de hasard : les ennemis ne cherchent pas tous à la même image.
		_chemin_perime_dans = RECALCUL_CHEMIN + randf() * 0.1
		_chemin = _navigation.chemin(global_position, cible)
		# Le premier point est sa propre position, projetée sur la carte : en
		# pente elle tombe derrière lui, et il ferait demi-tour à chaque calcul.
		_point = 1
	while _point < _chemin.size():
		var ecart := _chemin[_point] - global_position
		ecart.y = 0.0
		if ecart.length() > 0.3:
			return ecart.normalized()
		_point += 1
	var tout_droit := cible - global_position
	return Vector3(tout_droit.x, 0.0, tout_droit.z).normalized()


## Si un obstacle le freine, repart un court instant le long de celui-ci.
func _contourner(delta: float, cible: Vector3) -> void:
	var reelle := get_real_velocity()
	if Vector2(reelle.x, reelle.z).length() > vitesse * 0.5:
		_bloque = 0.0
		return
	_bloque += delta
	if _bloque < 0.2:
		return
	# Une collision peut avoir plusieurs contacts, et le premier est souvent le
	# sol : on les regarde tous.
	var normales: Array[Vector3] = []
	for i in get_slide_collision_count():
		var choc := get_slide_collision(i)
		for c in choc.get_collision_count():
			normales.append(choc.get_normal(c))
	for normale in normales:
		if absf(normale.y) > 0.7:
			continue  # c'est le sol
		var longer := Vector3(-normale.z, 0.0, normale.x).normalized()
		var vers := cible - global_position
		if longer.dot(vers) < 0.0:
			longer = -longer
		_detour = longer
		_detour_restant = 0.5
		_bloque = 0.0
		return


func _attaquer(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	_regarder(vers_joueur)
	if _impact_dans >= 0.0:
		# Un coup est parti : on attend le moment de l'impact.
		_impact_dans -= delta
		if _impact_dans < 0.0 and a_portee:
			var combat := _joueur.get_node_or_null("CombatJoueur")
			if combat != null:
				combat.recevoir_degats(degats)
	elif not a_portee:
		_changer_etat(Etat.POURSUITE)
	elif _recharge <= 0.0:
		_recharge = cadence_attaque
		_impact_dans = delai_impact
		_jouer(anim_attaque, true)
	elif not lecteur.is_playing():
		_jouer(anim_repos)


## Appelé par l'attaque du joueur.
func subir_degats(montant: int) -> void:
	if etat == Etat.MORT or montant <= 0:
		return
	personnage.modifier_pv(-montant)
	if not personnage.est_vivant():
		_mourir()
		return
	if etat == Etat.RETOUR:
		return  # il encaisse sans répondre (provisoire)
	_changer_etat(Etat.TOUCHE)
	_reaction = duree_reaction
	_jouer(anim_touche, true)


## Appelé à la mort du joueur : retour au poste.
func oublier_joueur() -> void:
	if etat != Etat.MORT and etat != Etat.REPOS:
		_changer_etat(Etat.RETOUR)


func est_vivant() -> bool:
	return etat != Etat.MORT


func _mourir() -> void:
	_changer_etat(Etat.MORT)
	_jouer(anim_mort, true)
	velocity = Vector3.ZERO
	# Plus de physique, plus de collision : le corps reste là sans bloquer.
	set_physics_process(false)
	collision.set_deferred("disabled", true)
	if reapparition > 0.0:
		Reapparition.prevoir(self, _depart)


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat == etat:
		return
	etat = nouvel_etat
	_impact_dans = -1.0  # changer d'état annule le coup en cours
	_chemin_perime_dans = 0.0
	match etat:
		Etat.REPOS, Etat.ATTAQUE:
			_jouer(anim_repos)  # en attaque : le coup remplace le repos
		Etat.POURSUITE, Etat.RETOUR:
			_jouer(anim_poursuite)


func _joueur_vivant() -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	return combat == null or combat.est_vivant()


func _regarder(direction: Vector3) -> void:
	modele_racine.global_rotation.y = atan2(direction.x, direction.z) + decalage_orientation
