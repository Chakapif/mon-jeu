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
## Un tireur (clé "attaque" dans pnjs.json) lance un projectile depuis
## "portee_attaque", s'il voit le joueur, et recule sous "distance_min".
##
## Loin du joueur (bulle_monde.gd), un ennemi tranquille ne calcule plus rien.
##
## Pour contourner murs et arbres, l'ennemi suit le
## chemin donné par navigation_ennemis.gd. Sans chemin, il va tout droit ; et
## s'il bute quand même sur un obstacle, il le longe un instant.

## Émis une fois, à la mort.
signal mort
## Émis quand le corps vient d'être fouillé.
signal butin_pris

## Émis quand un coup s'abat ou qu'un tir part, qu'il touche ou non.
signal coup_donne

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT, RETOUR }

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Reapparition := preload("res://scripts/reapparition.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Projectile := preload("res://scripts/projectile.gd")
const Butin := preload("res://scripts/butin.gd")
## Hauteur, au-dessus des pieds, d'où part un tir et qu'il vise.
const HAUTEUR_TIR := Vector3(0.0, 1.0, 0.0)
const RECALCUL_CHEMIN := 0.25  # secondes entre deux recherches de chemin
const RAYON_REPRISE := 5.0     # à cette distance du poste, il repère à nouveau
# Faire le tour des voisins qui barrent la route du joueur (mètres).
const DISTANCE_TOUR := 6.0     # plus loin, inutile de s'en soucier
const RAYON_TOUR := 2.5        # cercle suivi, derrière ceux qui frappent à 1,6 m
const PASSAGE := 0.9           # un voisin plus près de sa ligne la barre

# Même règle que le joueur (player.gd) : course et recul sont à leur cadence
# normale à ces vitesses (m/s), accélèrent au-delà, sans dépasser CADENCE_MAX.
const ALLURE_COURSE := 3.5
const ALLURE_RECUL := 2.1
const CADENCE_MAX := 2.0

# Recopiés du catalogue au démarrage (voir pnjs.json).
var pv_max: int
var degats: int                 # PV retirés au joueur par coup
var cadence_attaque: float      # secondes entre deux coups
var delai_impact: float         # secondes avant que le coup parti touche
var portee_attaque: float       # mètres, de centre à centre
var distance_detection: float   # mètres
var distance_abandon: float     # mètres depuis son poste (0 = n'abandonne jamais)
var vitesse: float              # m/s (le joueur fait 10 : on peut fuir)
var duree_reaction: float       # immobilisation quand il est touché
var niveaux_donnes: int         # niveaux gagnés par le joueur quand il meurt
var experience_donnee: int      # expérience gagnée par le joueur quand il meurt
var reapparition: float         # secondes avant le retour (0 = jamais)
var duree_cadavre: float        # secondes avant que le corps disparaisse
var attaque: Dictionary         # tir : voir pnjs.json ; vide au corps à corps
var distance_min: float         # un tireur recule quand le joueur est plus près
var gravite: float = 18.0
## L'objet que porte le corps ({id, rarete, quantite}), {} s'il n'y a rien.
var butin := {}
## Commun à tous les ennemis ; les tests en fixent la graine.
static var tirage := RandomNumberGenerator.new()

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
var _sens := 0.0             # côté par lequel il fait le tour (0 = aucun)
var _sens_restant := 0.0     # temps pendant lequel il s'en souvient
var _tourne := false         # fait-il le tour en ce moment ?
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
	attaque = donnees["attaque"]
	distance_min = donnees["distance_min"]
	_depart = transform
	poste = global_position
	_navigation = Navigation.pour(self)


## Course et recul suivent la vitesse ; les autres gestes gardent leur durée.
func _jouer(nom: String, depuis_le_debut := false) -> void:
	super(nom, depuis_le_debut)
	var cadence := 1.0
	if donnees["attitude"] == "hostile":
		if nom == anim_poursuite:
			cadence = vitesse / ALLURE_COURSE
		elif nom == donnees["animations"]["recul"]:
			cadence = vitesse * 0.6 / ALLURE_RECUL
	# vitesse vaut 0 avant la fin de _ready : seul le repos est joué alors.
	lecteur.speed_scale = minf(cadence, CADENCE_MAX) if cadence > 0.0 else 1.0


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

	# La distance seule décide, jamais ce que voit la caméra.
	var endormi := etat == Etat.REPOS and is_on_floor() and _joueur != null \
		and Bulle.distance_a_plat(global_position, _joueur.global_position) > Bulle.RAYON_ACTIF
	lecteur.active = not endormi
	if endormi:
		return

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
		if not attaque.is_empty():
			# Un tireur a aussi besoin de voir sa cible.
			a_portee = distance <= portee_attaque and etat != Etat.REPOS and _voit_joueur()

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
				if attaque.is_empty():
					_attaquer(delta, vers_joueur, a_portee)
				else:
					_tirer_et_garder_ses_distances(delta, vers_joueur, a_portee)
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
	_tourne = false
	if etat == Etat.POURSUITE and attaque.is_empty():
		direction = _faire_le_tour(delta, cible, direction)
	velocity.x = direction.x * vitesse
	velocity.z = direction.z * vitesse
	_regarder(direction)


## Si un voisin se tient entre lui et le joueur, tourne autour du joueur,
## toujours du même côté, jusqu'à trouver le passage libre. Sans cela, ceux de
## derrière poussent contre les premiers et n'attaquent jamais.
func _faire_le_tour(delta: float, cible: Vector3, direction: Vector3) -> Vector3:
	_sens_restant -= delta
	if _sens_restant <= 0.0:
		_sens = 0.0
	var vers := cible - global_position
	vers.y = 0.0
	var distance := vers.length()
	if distance > DISTANCE_TOUR:
		return direction
	var devant := vers / distance
	var travers := Vector3(-devant.z, 0.0, devant.x)
	var genant := Vector3.ZERO
	var plus_pres := distance
	for voisin: Node3D in get_tree().get_nodes_in_group("ennemis"):
		if voisin == self or not voisin.est_vivant():
			continue
		var ecart := voisin.global_position - global_position
		ecart.y = 0.0
		var le_long := ecart.dot(devant)
		if le_long > 0.0 and le_long < plus_pres and absf(ecart.dot(travers)) < PASSAGE:
			plus_pres = le_long
			genant = ecart
	if genant == Vector3.ZERO:
		return direction
	if _sens == 0.0:
		var cote := travers.dot(genant)  # on part à l'opposé du gêneur
		if absf(cote) < 0.2:
			cote = 1.0 if get_index() % 2 == 0 else -1.0
		_sens = -signf(cote)
	_sens_restant = 1.5
	_tourne = true
	_detour_restant = 0.0
	return (travers * _sens + devant * clampf(distance - RAYON_TOUR, -1.0, 1.0) * 0.6).normalized()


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
	if _tourne:
		_sens = -_sens  # bloqué aussi en tournant : de l'autre côté
		_bloque = 0.0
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
		if _impact_dans < 0.0:
			coup_donne.emit()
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


func _tirer_et_garder_ses_distances(delta: float, vers_joueur: Vector3, a_portee: bool) -> void:
	_regarder(vers_joueur)
	if _impact_dans >= 0.0:
		_impact_dans -= delta
		if _impact_dans < 0.0 and _voit_joueur():
			coup_donne.emit()
			_tirer()
	elif not a_portee:
		# Trop loin, ou un mur gêne : il cesse de tirer et se replace.
		_changer_etat(Etat.POURSUITE)
	elif _recharge <= 0.0:
		_recharge = cadence_attaque
		_impact_dans = delai_impact
		_jouer(anim_attaque, true)
	elif _recharge < cadence_attaque - delai_impact - 0.4 \
			and Vector2(vers_joueur.x, vers_joueur.z).length() < distance_min:
		# Recule entre deux tirs, moins vite que le joueur : on le rattrape.
		var recul := -Vector3(vers_joueur.x, 0.0, vers_joueur.z).normalized()
		velocity.x = recul.x * vitesse * 0.6
		velocity.z = recul.z * vitesse * 0.6
		_jouer(donnees["animations"]["recul"])
	elif not lecteur.is_playing() or lecteur.current_animation.ends_with(donnees["animations"]["recul"]):
		_jouer(anim_repos)


func _voit_joueur() -> bool:
	var requete := PhysicsRayQueryParameters3D.create(global_position + HAUTEUR_TIR,
		_joueur.global_position + HAUTEUR_TIR, Projectile.MASQUE_ENNEMI)
	var touche := get_world_3d().direct_space_state.intersect_ray(requete)
	return touche.is_empty() or touche.collider == _joueur


## Vise là où se trouve le joueur à cet instant : en bougeant, il esquive.
func _tirer() -> void:
	var depart := global_position + HAUTEUR_TIR
	var projectile := Projectile.new()
	projectile.direction = (_joueur.global_position + HAUTEUR_TIR - depart).normalized()
	projectile.vitesse = attaque["vitesse_projectile"]
	projectile.portee = attaque["portee"]
	projectile.degats = degats
	projectile.chemin_modele = attaque.get("modele", "")
	projectile.chemin_effet = attaque.get("effet_visuel", "")
	projectile.masque = Projectile.MASQUE_ENNEMI
	projectile.tireur = get_rid()
	projectile.add_to_group("projectiles_ennemis")
	var monde := get_tree().current_scene if get_tree().current_scene != null else owner
	if monde == null:
		monde = get_tree().root
	projectile.position = depart
	monde.add_child(projectile)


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
	_laisser_butin()
	mort.emit()
	# Un poste de la bulle (bulle_ennemis.gd) gère lui-même le retour.
	if reapparition > 0.0 and not has_meta("poste_bulle"):
		Reapparition.prevoir(self, _depart)


# Avant mort.emit() : la durée du corps est lue par ceux qui le retirent.
func _laisser_butin() -> void:
	butin = Butin.butin_de(donnees, tirage)
	if butin.is_empty():
		return
	var reglages := Catalogue.reglages_butin()
	duree_cadavre = float(reglages["duree_cadavre_butin"])
	var signe := Label3D.new()
	signe.name = "SigneButin"
	signe.text = "✦"
	signe.font_size = 64
	signe.pixel_size = 0.006
	signe.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	signe.modulate = Color(Catalogue.obtenir_rarete(butin["rarete"])["couleur"]).lerp(Color(1.0, 0.85, 0.3), 0.4)
	signe.position = Vector3(0.0, 0.9, 0.0)
	add_child(signe)


## Vide le corps : il disparaît ensuite sans tarder.
func prendre_butin() -> void:
	if butin.is_empty():
		return
	butin = {}
	duree_cadavre = float(Catalogue.reglages_butin()["duree_cadavre_fouille"])
	var signe := get_node_or_null("SigneButin")
	if signe != null:
		signe.queue_free()
	butin_pris.emit()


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
