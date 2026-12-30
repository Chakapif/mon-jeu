extends Node
## =============================================================================
## accompagnement.gd — Un PNJ rejoint le joueur pour sa quête, puis rentre
## =============================================================================
## Créé par pnj_amical.gd quand l'entrée du PNJ a un bloc "rejoint" (pnjs.json).
## Tant que GestionnaireQuetes.donneur_attend() est vrai, le PNJ court vers le
## joueur par la carte des chemins des ennemis (navigation_ennemis.gd), s'arrête
## près de lui et le suit ; ensuite il rentre à sa place. Rien n'est sauvegardé
## ici : tout se déduit des quêtes.
##
## Il ne gêne pas : en route, son corps n'arrête ni personnage ni tir ; pendant un
## combat il reste à l'écart et les clics le traversent. Avec le système
## "clic_ce_qui_est_vise", ils ne le traversent plus s'il est assez près pour parler : le
## combat dure encore 5 s après le dernier coup, et le joueur qui vient à lui clique
## dans le vide. Un ennemi juste derrière lui se clique quand même.
##
## Bloc "rejoint" : "vitesse" (m/s), "arret" et "reprise" (m : il s'arrête à la
## première distance et repart à la seconde), "distance_combat" (m), "trop_loin"
## (m : au-delà il réapparaît), "apparition" (m : à cette distance du joueur, hors
## de vue), "bloque_s" (s sans avancer avant de réapparaître).

const Navigation := preload("res://scripts/navigation_ennemis.gd")
const Calques := preload("res://scripts/calques.gd")
const Dialogue := preload("res://scripts/dialogue.gd")
const PassageLibre := preload("res://scripts/passage_libre.gd")
const AreteCachee := preload("res://scripts/arete_cachee.gd")

enum Etat { A_SA_PLACE, REJOINT, RENTRE }

const RECALCUL_CHEMIN := 0.25   # secondes entre deux recherches de chemin
const ATTENTE_ESSAI := 0.5      # secondes entre deux essais de réapparition
const GRAVITE := 18.0
const ECART_HAUTEUR := 3.0      # m : au-delà, le joueur est perché (toit, île, vol)

var etat := Etat.A_SA_PLACE

var _pnj: CharacterBody3D
var _reglages: Dictionary
var _navigation: Node
var _place: Transform3D
var _regard: Vector3
var _calque: int
var _masque: int
var _chemin := PackedVector3Array()
var _point := 0
var _chemin_perime_dans := 0.0
var _bloque := 0.0
var _attente := 0.0
var _marche := false
var _recul := Vector3.ZERO     # pour se dégager d'une arête
var _recul_restant := 0.0
var _cherche_a_avancer := false
var _au_chargement := true  # partie reprise : il doit déjà être là
var _sans_course := false  # en rentrant : il attend de n'être plus vu


func _init(pnj: CharacterBody3D = null) -> void:
	name = "Accompagnement"
	_pnj = pnj


func _ready() -> void:
	_reglages = _pnj.donnees["rejoint"]
	_navigation = Navigation.pour(_pnj)
	_place = _pnj.global_transform
	_regard = _pnj.modele_racine.rotation
	_calque = _pnj.collision_layer
	_masque = _pnj.collision_mask
	_quetes().change.connect(_actualiser)
	# Une image plus tard : le joueur a retrouvé sa position enregistrée.
	set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_actualiser()
	_au_chargement = etat == Etat.REJOINT


func _actualiser() -> void:
	if not is_inside_tree():
		return
	var attend := _quetes().donneur_attend(_pnj.id_pnj)
	if attend and etat != Etat.REJOINT:
		_changer(Etat.REJOINT)
	elif not attend and etat == Etat.REJOINT:
		_changer(Etat.RENTRE)


func _changer(nouvel_etat: Etat) -> void:
	etat = nouvel_etat
	_chemin.clear()
	_chemin_perime_dans = 0.0
	_bloque = 0.0
	_attente = 0.0
	_sans_course = false
	var en_route := etat != Etat.A_SA_PLACE
	_pnj.collision_layer = 0 if en_route else _calque
	_pnj.collision_mask = Calques.OBSTACLES if en_route else _masque
	_laisser_passer_les_clics(false)
	_pnj.laisse_viser_derriere = false
	# Le joueur est sur le calque du décor : sans cela, il l'arrêterait.
	var joueur := _joueur()
	if joueur != null:
		if en_route:
			_pnj.add_collision_exception_with(joueur)
		elif not PassageLibre.ouvert():
			_pnj.remove_collision_exception_with(joueur)
	set_physics_process(en_route)


func _physics_process(delta: float) -> void:
	var joueur := _joueur()
	if joueur == null:
		return
	_attente -= delta
	_pnj.velocity = Vector3(0.0, 0.0 if _pnj.is_on_floor() else _pnj.velocity.y - GRAVITE * delta, 0.0)
	var voulue := Vector3.ZERO
	_cherche_a_avancer = false
	if _pnj.en_dialogue:
		_se_tourner(joueur.global_position - _pnj.global_position, delta)
	elif etat == Etat.REJOINT:
		voulue = _rejoindre(joueur, delta)
	else:
		voulue = _rentrer(joueur, delta)
	if etat == Etat.A_SA_PLACE:
		return
	if _recul_restant > 0.0 and voulue != Vector3.ZERO:
		_recul_restant -= delta
		voulue = _recul
	_pnj.velocity += voulue * float(_reglages["vitesse"])
	_pnj.move_and_slide()
	if _recul_restant <= 0.0 and AreteCachee.retient(_pnj):
		_recul = AreteCachee.degagement(_pnj.velocity)
		_recul_restant = AreteCachee.RECUL_S
	var reelle := _pnj.get_real_velocity()
	var avance := Vector2(reelle.x, reelle.z).length() > float(_reglages["vitesse"]) * 0.3
	# Sans chemin, ou au bout d'un chemin qui n'arrive pas, il est bloqué aussi.
	_bloque = 0.0 if avance or not _cherche_a_avancer else _bloque + delta
	if voulue != Vector3.ZERO:
		_se_tourner(voulue, delta)
	_pnj.courir(voulue != Vector3.ZERO, float(_reglages["vitesse"]))


func _rejoindre(joueur: CharacterBody3D, delta: float) -> Vector3:
	# Une partie reprise commence par 5 s comptées comme un combat.
	var en_combat: bool = joueur.get_node("Regeneration").en_combat() and not _au_chargement
	var ecart := _a_plat(joueur.global_position - _pnj.global_position)
	var distance := ecart.length()
	var pour_parler := distance <= Dialogue.PORTEE and Catalogue.systeme_actif("clic_ce_qui_est_vise")
	_laisser_passer_les_clics(en_combat and not pour_parler)
	_pnj.laisse_viser_derriere = en_combat and pour_parler
	if not en_combat and (distance > float(_reglages["trop_loin"]) or _bloque > float(_reglages["bloque_s"])):
		_reapparaitre(joueur)
		return Vector3.ZERO
	var arret := float(_reglages["distance_combat" if en_combat else "arret"])
	if distance <= (arret if _marche else maxf(arret, float(_reglages["reprise"]))):
		_marche = false
		_au_chargement = false
		_se_tourner(ecart, delta)
		return Vector3.ZERO
	_marche = true
	var direction := _vers(joueur.global_position, delta)
	# Le joueur est hors des chemins (rocher, buisson) : assez près pour se parler,
	# il n'ira pas plus loin et il n'est pas bloqué.
	if direction == Vector3.ZERO and not _chemin.is_empty() and distance < Dialogue.PORTEE:
		_cherche_a_avancer = false
		_au_chargement = false
		_se_tourner(ecart, delta)
	return direction


func _rentrer(joueur: CharacterBody3D, delta: float) -> Vector3:
	var reste := _a_plat(_place.origin - _pnj.global_position).length()
	var joueur_a_la_place := _a_plat(_place.origin - joueur.global_position).length()
	# Loin des yeux, inutile de finir la course ; bloqué, il attend de l'être.
	var trop_loin := float(_reglages["trop_loin"])
	var du_joueur := _a_plat(joueur.global_position - _pnj.global_position).length()
	var loin := du_joueur > trop_loin
	var bloque := _bloque > float(_reglages["bloque_s"])
	var sans_temoin := not _en_vue(_pnj.global_position) \
		and (not _en_vue(_place.origin) or joueur_a_la_place > trop_loin)
	# Sa place est loin, ou le chemin le bloque : il s'éloigne un peu du joueur,
	# s'arrête, et n'y reparaît que hors de vue, plutôt que de courir 200 m.
	if bloque or (reste > trop_loin and du_joueur > float(_reglages["apparition"])):
		_sans_course = true
	if reste > 0.4 and _sans_course and not sans_temoin:
		return Vector3.ZERO
	if reste > 0.4 and not _sans_course and not (sans_temoin and loin):
		return _vers(_place.origin, delta)
	if joueur_a_la_place < 1.0:
		return Vector3.ZERO  # le joueur est dessus : il attend pour reprendre corps
	_pnj.velocity = Vector3.ZERO
	_pnj.global_transform = _place
	_pnj.modele_racine.rotation = _regard
	_pnj.reset_physics_interpolation()
	_pnj.courir(false)
	_changer(Etat.A_SA_PLACE)
	return Vector3.ZERO


## Direction du prochain point du chemin ; nulle au bout, ou s'il n'y en a pas.
func _vers(but: Vector3, delta: float) -> Vector3:
	_cherche_a_avancer = true
	_chemin_perime_dans -= delta
	if _chemin_perime_dans <= 0.0:
		_chemin_perime_dans = RECALCUL_CHEMIN
		_chemin = _navigation.chemin(_pnj.global_position, but)
		_point = 1  # le premier est sa propre position
	while _point < _chemin.size():
		var ecart := _a_plat(_chemin[_point] - _pnj.global_position)
		if ecart.length() > 0.3:
			return ecart.normalized()
		_point += 1
	return Vector3.ZERO


## Le pose derrière la caméra, là d'où un chemin mène au joueur. Sans effet si le
## joueur est perché ou en vol : le PNJ attend qu'il redescende.
func _reapparaitre(joueur: CharacterBody3D) -> void:
	if _attente > 0.0 or not joueur.is_on_floor() or not joueur.get_node("CombatJoueur").est_vivant():
		return
	_attente = ATTENTE_ESSAI
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var derriere := _a_plat(camera.global_basis.z).normalized()
	for part: float in [1.0, 0.7, 1.4]:
		for angle in [0, 30, -30, 60, -60, 90, -90, 120, -120]:
			var distance := float(_reglages["apparition"]) * part
			var souhait := joueur.global_position + derriere.rotated(Vector3.UP, deg_to_rad(angle)) * distance
			var lieu = _place_libre(joueur, souhait, distance)
			if lieu != null:
				_pnj.velocity = Vector3.ZERO
				_pnj.global_position = lieu
				_pnj.reset_physics_interpolation()
				_chemin_perime_dans = 0.0
				_bloque = 0.0
				return


# Le sol au bout du chemin qui va du joueur vers [param souhait], ou null.
func _place_libre(joueur: CharacterBody3D, souhait: Vector3, distance: float):
	var trajet: PackedVector3Array = _navigation.chemin(joueur.global_position, souhait)
	if trajet.size() < 2 or absf(trajet[0].y - joueur.global_position.y) > ECART_HAUTEUR \
			or _a_plat(trajet[0] - joueur.global_position).length() > Dialogue.PORTEE:
		return null
	var longueur := 0.0
	for i in trajet.size() - 1:
		longueur += trajet[i].distance_to(trajet[i + 1])
	var fin := trajet[-1]
	if _a_plat(fin - souhait).length() > 2.0 or longueur > distance * 2.0 or _en_vue(fin) \
			or absf(fin.y - joueur.global_position.y) > ECART_HAUTEUR:
		return null
	var rayon := PhysicsRayQueryParameters3D.create(fin + Vector3.UP * 2.0, fin + Vector3.DOWN * 3.0,
		Calques.OBSTACLES, [joueur.get_rid(), _pnj.get_rid()])
	var sol := _pnj.get_world_3d().direct_space_state.intersect_ray(rayon)
	return sol.position + Vector3.UP * 0.05 if not sol.is_empty() and sol.normal.y > 0.7 else null


# Dans le champ de la caméra, caché ou non.
func _en_vue(point: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	return camera != null and (camera.is_position_in_frustum(point + Vector3.UP * 0.2)
		or camera.is_position_in_frustum(point + Vector3.UP * 1.8))


func _laisser_passer_les_clics(oui: bool) -> void:
	_pnj.get_node("ZoneClic").collision_layer = 0 if oui else Calques.CLIC_PNJ


func _se_tourner(vers: Vector3, delta: float) -> void:
	if _a_plat(vers).length() < 0.05:
		return
	var modele: Node3D = _pnj.modele_racine
	modele.global_rotation.y = lerp_angle(modele.global_rotation.y,
		atan2(vers.x, vers.z) + _pnj.decalage_orientation, clampf(10.0 * delta, 0.0, 1.0))


func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _joueur() -> CharacterBody3D:
	return get_tree().get_first_node_in_group("joueur") as CharacterBody3D


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _quetes() -> GestionnaireQuetes:
	return get_node("/root/Joueur").quetes
