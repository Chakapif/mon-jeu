extends Node
## =============================================================================
## pique_de_l_elfe.gd — Le piqué : plonger sur la foule, y planter son arme, rebondir
## =============================================================================
## Posé par pouvoirs.gd. Tous les nombres sont dans capacites.json (« pique »).
##
## Il monte d'abord s'il est à moins de « elan_m » du sol : le piqué sert donc aussi depuis
## la terre ferme. Puis il fond en ligne droite, à travers la foule, et le choc blesse tous
## ceux qui l'entourent. La hauteur tombée fait la force : « degats » et « rayon » tombé de
## « elan_m », « degats_max » et « rayon_max » de « hauteur_pleine_m » et plus. Allumé
## (quatre_coups.gd), il frappe comme tombé de « comme_de_m » au moins, même parti du sol.
##
## Il blesse « touches_max » ennemis au plus, les plus proches d'abord.
##
## Même geste, même choc et mêmes dégâts avec toutes les armes : seule leur couleur compte
## (Styles.force_de_la_couleur). Rien ne le protège, ni en l'air ni à l'arrivée.
##
## Le choc le renvoie aussitôt en l'air, à « rebond_m » : c'est un saut ordinaire, que les
## touches de déplacement dirigent (Pouvoirs.rebondir()).
##
## Allumé, avec la carte « Trois plongeons » : au sommet de ce rebond il replonge tout seul, et
## encore une fois après (« plongeons »), sauf au-dessus du vide. Ce qui arrête le piqué arrête
## aussi la suite.
##
## Il ressemble au plongeon de la carte d'essai (plongeon.gd), sans vol plané, sans chute à
## payer, et sans rester planté dans le sol.

## [param force] : de 0 (tombé de bas) à 1.
signal choc(point: Vector3, force: float)

const Explosion := preload("res://scripts/explosion.gd")
const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Projectile := preload("res://scripts/projectile.gd")
const ViseeDeZone := preload("res://scripts/visee_de_zone.gd")
const CHOC := preload("res://scenes/effets/choc_de_terre.tscn")
const GESTE := "2H_Melee_Attack_Chop"
## Part du geste où la lame s'abat.
const LAME_EN_BAS := 0.62
## Il tombe devant l'ennemi qu'il vise, pas dedans : mètres jusqu'au bord de son corps.
const DEVANT_LUI_M := 0.5
## Au-delà, en une image, il a été emmené ailleurs (mort, retour au départ).
const SAUT_DE_POSITION := 3.0
## Sans rien toucher, il s'arrête là.
const DUREE_MAX_S := 4.0
## Le rebond part à l'image suivante : avant ce délai, il n'est pas encore au sommet.
const REMONTE_AU_MOINS_S := 0.1

## REMONTE : en plein rebond, avant un autre plongeon. C'est le joueur qui le dirige.
enum Etat { REPOS, MONTE, FOND, REMONTE }

var etat := Etat.REPOS

var _pouvoirs: Node
var _combat: Node
var _joueur: CharacterBody3D
var _fiche := {}
var _temps := 0.0          # dans l'étape en cours
var _elan_s := 0.0         # ce que dure sa montée, 0 s'il est déjà assez haut
var _allure := Vector3.ZERO
var _haut := 0.0           # le plus haut où il soit monté
var _avant := Vector3.ZERO
var _encore := 0           # plongeons à faire après celui-ci


func _ready() -> void:
	_pouvoirs = get_parent()
	_combat = _pouvoirs.get_parent()
	_joueur = _combat.get_parent()
	set_physics_process(false)


func en_cours() -> bool:
	return etat in [Etat.MONTE, Etat.FOND]


func partir(fiche: Dictionary) -> void:
	_encore = int(fiche.get("plongeons", 1)) - 1
	_plonger(fiche)


func _plonger(fiche: Dictionary) -> void:
	_fiche = fiche
	_temps = 0.0
	_haut = _joueur.global_position.y
	_avant = _joueur.global_position
	etat = Etat.MONTE
	_pouvoirs.finir_le_bond()
	_pouvoirs._traverser_la_foule()  # sinon il se planterait sur une tête
	_joueur.s_elancer(0.0)          # un bond pas encore parti ne repartira pas après
	_joueur.set_physics_process(false)  # ni marche ni gravité : c'est ici qu'il avance
	var manque := maxf(float(fiche["elan_m"]) - _hauteur(), 0.0)
	_elan_s = float(fiche["elan_s"]) * manque / float(fiche["elan_m"])
	if _elan_s > 0.0:
		var course := _vers_le_but(_joueur.vitesse * _elan_s)
		_tourner(course)
		_allure = (course + Vector3.UP * manque) / _elan_s
	var chute := (_hauteur() + manque) / sin(_pente())
	_combat._jouer(GESTE, (_elan_s + chute / float(fiche["vitesse_m_s"])) / LAME_EN_BAS)
	set_physics_process(true)


## Fini, étourdi, mort ou emmené ailleurs : il retombe comme tout le monde.
func arreter() -> void:
	var plongeait := en_cours()
	etat = Etat.REPOS
	_encore = 0
	set_physics_process(false)
	if not plongeait:
		return
	_joueur.velocity = Vector3.ZERO
	_joueur.set_physics_process(true)
	_joueur.reprendre_animation()
	_combat._occupe = 0.0
	_pouvoirs._ne_plus_traverser()


func _physics_process(delta: float) -> void:
	_temps += delta
	if _joueur.global_position.distance_to(_avant) > SAUT_DE_POSITION or _temps > DUREE_MAX_S \
			or _joueur.get_node("VolPlane").actif():
		arreter()
		return
	if etat == Etat.REMONTE:
		_avant = _joueur.global_position
		# Un coup déjà payé porte d'abord.
		if _temps > REMONTE_AU_MOINS_S and _joueur.velocity.y <= 0.0 and _combat._effet_dans < 0.0:
			if _pouvoirs._hauteur_sous_les_pieds() == INF:  # le vide : il garde la main pour revenir
				arreter()
			else:
				_plonger(_fiche)
		return
	_combat._occupe = maxf(_combat._occupe, 2.0 * delta)  # aucun autre geste d'ici là
	_pouvoirs._traverser_la_foule()  # ceux qui arrivent en route aussi
	match etat:
		Etat.MONTE:
			if _temps > _elan_s:
				_fondre()
			_avancer()
		Etat.FOND:
			_avancer()
			if _joueur.is_on_floor() or _contre_un_colosse():
				_rebondir(_planter())
	_avant = _joueur.global_position


func _avancer() -> void:
	_joueur.velocity = _allure
	_joueur.move_and_slide()
	_haut = maxf(_haut, _joueur.global_position.y)


func _fondre() -> void:
	etat = Etat.FOND
	_temps = 0.0
	var plat := _vers_le_but(_hauteur() / tan(_pente()))
	_tourner(plat)
	_allure = (plat + Vector3.DOWN * _hauteur()).normalized() * float(_fiche["vitesse_m_s"])


func _pente() -> float:
	return deg_to_rad(float(_fiche["pente_degres"]))


# Au-dessus du sol ; au-dessus d'un vide, il n'y en a pas.
func _hauteur() -> float:
	return clampf(_pouvoirs._hauteur_sous_les_pieds(), 0.5, 60.0)


func _tourner(plat: Vector3) -> void:
	if plat.length() > 0.1:
		_combat.regarder(plat.normalized())


# Où il va, à plat depuis lui et à [param portee] mètres au plus : là où il court, sinon sur
# l'ennemi le plus proche, sinon là où regarde la caméra.
func _vers_le_but(portee: float) -> Vector3:
	var demandee: Vector3 = _joueur.direction_demandee()
	if demandee != Vector3.ZERO:
		return demandee * portee
	var plus_proche := portee + float(_fiche["rayon"])
	var vers := Vector3.INF
	for ennemi: Node3D in _pouvoirs.ennemis_atteignables():
		var ecart := (ennemi.global_position - _joueur.global_position) * Vector3(1.0, 0.0, 1.0)
		var au_bord := Explosion.distance_au_corps(ennemi.global_position - ecart + Explosion.HAUTEUR_CORPS, ennemi)
		if au_bord <= plus_proche:
			plus_proche = au_bord
			vers = ecart
	if vers != Vector3.INF:
		return vers.limit_length(clampf(plus_proche - DEVANT_LUI_M, 0.0, portee))
	return ViseeDeZone.direction_de_la_camera(_joueur) * portee


# Un dragon ou un gardien ne se traverse pas : l'arme se plante dedans.
func _contre_un_colosse() -> bool:
	for i in _joueur.get_slide_collision_count():
		var touche := _joueur.get_slide_collision(i).get_collider() as Node
		if touche != null and touche.is_in_group("ennemis"):
			return true
	return false


# [param tombe] : la hauteur qui a fait la force de ce choc, la même pour les suivants.
func _rebondir(tombe: float) -> void:
	var encore := _encore
	_pouvoirs.rebondir(float(_fiche["rebond_m"]))
	arreter()
	if encore <= 0:
		return
	_encore = encore - 1
	_fiche = _fiche.merged({"comme_de_m": tombe, "fois": float(_fiche["fois"]) * float(_fiche["part_des_suivants"]), "part_des_suivants": 1.0}, true)
	_temps = 0.0
	etat = Etat.REMONTE
	set_physics_process(true)


# Renvoie la hauteur qui a fait sa force.
func _planter() -> float:
	var tombe := maxf(_haut - _joueur.global_position.y, float(_fiche.get("comme_de_m", 0.0)))
	var force := clampf(inverse_lerp(float(_fiche["elan_m"]), float(_fiche["hauteur_pleine_m"]), tombe), 0.0, 1.0)
	var rayon := lerpf(_fiche["rayon"], _fiche["rayon_max"], force)
	var coup: int = _pouvoirs.degats(roundi(lerpf(_fiche["degats"], _fiche["degats_max"], force)), _fiche)
	var centre := _joueur.global_position + Explosion.HAUTEUR_CORPS
	var ecarts := {}
	for ennemi: Node3D in _pouvoirs.ennemis_atteignables():
		var ecart := Explosion.distance_au_corps(centre, ennemi)
		if ecart <= rayon and _pouvoirs._expose(ennemi):
			ecarts[ennemi] = ecart
	var touches := ecarts.keys()
	touches.sort_custom(func(a: Node3D, b: Node3D) -> bool: return ecarts[a] < ecarts[b])
	touches = touches.slice(0, int(_fiche["touches_max"]))
	# Avant les blessures : leurs bruits prendraient toute la place (« sons_par_image »).
	get_node("/root/Sons").jouer("choc", _joueur.global_position)
	for ennemi: Node3D in touches:
		_pouvoirs._toucher(ennemi, _fiche, coup, _pouvoirs._depuis_le_heros(ennemi, _joueur.devant()))
	Projectile.journaliser(get_tree(), _fiche["id"], null, touches.map(func(e: Node3D) -> Array: return [e, coup, ecarts[e]]))
	get_node("/root/Debug").noter("combat", "piqué : tombé de %.1f m, %d touché(s) à %.1f m" % [tombe, touches.size(), rayon])
	_montrer_le_choc(force, rayon)
	choc.emit(_joueur.global_position, force)
	return tombe


# --- Ce qu'on voit --------------------------------------------------------------------

# La terre vole, et la poussière s'étend jusqu'où le choc a blessé.
func _montrer_le_choc(force: float, rayon: float) -> void:
	_joueur.get_node("Impact").secouer(lerpf(0.1, 0.3, force))
	var terre: Node3D = CHOC.instantiate()
	terre.position = _joueur.global_position
	terre.scale = Vector3.ONE * lerpf(0.6, 1.3, force)
	terre.get_node("Eclats").free()  # des pierres : il n'en sort pas de la terre
	_joueur.get_parent().add_child(terre)
	for gerbe: CPUParticles3D in terre.get_children():
		gerbe.emitting = true
	terre.create_tween().tween_callback(terre.queue_free).set_delay(2.5)
	EffetsDanger.poussiere_ronde(_joueur, 0.5, rayon, lerpf(0.8, 1.4, force))
