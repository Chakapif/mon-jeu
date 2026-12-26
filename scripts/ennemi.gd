extends CharacterBody3D
## =========================================================================
## ennemi.gd — Ennemi de corps à corps (étape 2.5)
## =========================================================================
## Machine à états, un seul état à la fois :
##
##   REPOS      immobile, attend que le joueur approche
##      | joueur à moins de "distance_detection"
##      v
##   POURSUITE  court vers le joueur <---------------.
##      | joueur à moins de "portee_attaque"         | joueur trop loin
##      v                                            |
##   ATTAQUE    frappe toutes les "cadence_attaque" -'
##
##   TOUCHE     courte réaction quand il est frappé, puis POURSUITE
##   MORT       à 0 point de vie : tombe, reste au sol, ne bloque plus
##
## Les points de vie viennent du modèle commun personnage.gd (voir
## scripts/README_donnees.md). Pour contourner murs et arbres, l'ennemi suit le
## chemin donné par navigation_ennemis.gd. Sans chemin, il va tout droit ; et
## s'il bute quand même sur un obstacle, il le longe un instant.

enum Etat { REPOS, POURSUITE, ATTAQUE, TOUCHE, MORT }

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const RECALCUL_CHEMIN := 0.25  # secondes entre deux recherches de chemin

# --- Apparence (changer ces valeurs suffit pour mettre un autre monstre) ---
@export_file("*.glb", "*.gltf", "*.tscn") var chemin_modele: String = \
	"res://assets/kaykit/skeletons/Characters/gltf/Skeleton_Warrior.glb"
## Rotation en radians si le modèle regarde du mauvais côté (PI = demi-tour).
@export var decalage_orientation: float = 0.0
@export var anim_repos: String = "Idle"
@export var anim_poursuite: String = "Running_A"
@export var anim_attaque: String = "1H_Melee_Attack_Chop"
@export var anim_touche: String = "Hit_B"
@export var anim_mort: String = "Death_A"

# --- Réglages de jeu (provisoires, à ajuster en jouant) ----------------------
@export var pv_max: int = 75
@export var degats: int = 6                   # PV retirés au joueur par coup
@export var cadence_attaque: float = 1.6      # secondes entre deux coups
@export var delai_impact: float = 0.6         # la lame du clip arrive à 0,6 s
@export var portee_attaque: float = 1.6       # mètres, de centre à centre
@export var distance_detection: float = 15.0  # mètres
@export var vitesse: float = 3.5              # m/s (le joueur fait 5 : on peut fuir)
@export var duree_reaction: float = 0.25      # immobilisation quand il est touché
@export var gravite: float = 18.0

var personnage: Personnage
var etat: Etat = Etat.REPOS

var _joueur: Node3D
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

@onready var modele_racine: Node3D = $Modele
@onready var lecteur: AnimationPlayer = $AnimationPlayer
@onready var collision: CollisionShape3D = $Collision


func _ready() -> void:
	add_to_group("ennemis")
	personnage = Personnage.new("Squelette", 1, pv_max, 0)
	_installer_modele()
	_jouer(anim_repos)
	_navigation = Navigation.pour(self)


func _installer_modele() -> void:
	var scene := load(chemin_modele) as PackedScene
	if scene == null:
		push_warning("ennemi.gd : modèle introuvable : " + chemin_modele)
		return
	var modele := scene.instantiate()
	modele_racine.add_child(modele)
	var noms := [anim_repos, anim_poursuite, anim_attaque, anim_touche, anim_mort]

	# Un modèle qui apporte ses propres animations garde les siennes.
	for autre: AnimationPlayer in modele.find_children("*", "AnimationPlayer", true, false):
		if autre.has_animation(anim_repos):
			lecteur.root_node = lecteur.get_path_to(autre.get_node(autre.root_node))
			var bibliotheque := AnimationLibrary.new()
			for nom in noms:
				if autre.has_animation(nom) and not bibliotheque.has_animation(nom):
					# Copie : l'import ne met aucune boucle, on la règle ici.
					var anim := autre.get_animation(nom).duplicate() as Animation
					var boucle: bool = nom == anim_repos or nom == anim_poursuite
					anim.loop_mode = Animation.LOOP_LINEAR if boucle else Animation.LOOP_NONE
					bibliotheque.add_animation(nom, anim)
			lecteur.add_animation_library("ennemi", bibliotheque)
			return

	lecteur.root_node = lecteur.get_path_to(modele)
	AnimationsKayKit.charger(lecteur, modele, "ennemi", noms, [anim_repos, anim_poursuite])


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

	if _joueur == null or not _joueur_vivant():
		_changer_etat(Etat.REPOS)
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
					var direction := _vers_prochain_point(delta, vers_joueur)
					if _detour_restant > 0.0:
						_detour_restant -= delta
						direction = _detour
					velocity.x = direction.x * vitesse
					velocity.z = direction.z * vitesse
					_regarder(direction)
			Etat.ATTAQUE:
				_attaquer(delta, vers_joueur, a_portee)
			Etat.TOUCHE:
				_reaction -= delta
				if _reaction <= 0.0:
					_changer_etat(Etat.POURSUITE)

	move_and_slide()
	if etat == Etat.POURSUITE:
		_contourner(delta)


## Direction à suivre : le prochain point du chemin, sinon tout droit.
func _vers_prochain_point(delta: float, vers_joueur: Vector3) -> Vector3:
	_chemin_perime_dans -= delta
	if _chemin_perime_dans <= 0.0:
		# Un peu de hasard : les ennemis ne cherchent pas tous à la même image.
		_chemin_perime_dans = RECALCUL_CHEMIN + randf() * 0.1
		_chemin = _navigation.chemin(global_position, _joueur.global_position)
		_point = 0
	while _point < _chemin.size():
		var ecart := _chemin[_point] - global_position
		ecart.y = 0.0
		if ecart.length() > 0.3:
			return ecart.normalized()
		_point += 1
	return Vector3(vers_joueur.x, 0.0, vers_joueur.z).normalized()


## Si un obstacle le freine, repart un court instant le long de celui-ci.
func _contourner(delta: float) -> void:
	var reelle := get_real_velocity()
	if Vector2(reelle.x, reelle.z).length() > vitesse * 0.5:
		_bloque = 0.0
		return
	_bloque += delta
	if _bloque < 0.2:
		return
	for i in get_slide_collision_count():
		var normale := get_slide_collision(i).get_normal()
		if absf(normale.y) > 0.7:
			continue  # c'est le sol
		var longer := Vector3(-normale.z, 0.0, normale.x).normalized()
		var vers := _joueur.global_position - global_position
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
	_changer_etat(Etat.TOUCHE)
	_reaction = duree_reaction
	_jouer(anim_touche, true)


## Appelé à la mort du joueur : retour au repos, sur place.
func oublier_joueur() -> void:
	if etat != Etat.MORT:
		_changer_etat(Etat.REPOS)


func est_vivant() -> bool:
	return etat != Etat.MORT


func _mourir() -> void:
	_changer_etat(Etat.MORT)
	_jouer(anim_mort, true)
	velocity = Vector3.ZERO
	# Plus de physique, plus de collision : le corps reste là sans bloquer.
	set_physics_process(false)
	collision.set_deferred("disabled", true)


func _changer_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat == etat:
		return
	etat = nouvel_etat
	_impact_dans = -1.0  # changer d'état annule le coup en cours
	_chemin_perime_dans = 0.0
	match etat:
		Etat.REPOS:
			_jouer(anim_repos)
		Etat.POURSUITE:
			_jouer(anim_poursuite)


func _joueur_vivant() -> bool:
	var combat := _joueur.get_node_or_null("CombatJoueur")
	return combat == null or combat.est_vivant()


func _regarder(direction: Vector3) -> void:
	modele_racine.global_rotation.y = atan2(direction.x, direction.z) + decalage_orientation


func _jouer(nom: String, depuis_le_debut := false) -> void:
	var complet := "ennemi/" + nom
	if not lecteur.has_animation(complet):
		return
	if depuis_le_debut:
		lecteur.stop()
	lecteur.play(complet)
