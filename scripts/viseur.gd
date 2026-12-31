extends Node
## =============================================================================
## viseur.gd — Un sort qui part là où regarde la caméra, et le rond qui le montre
## =============================================================================
## Pour les sorts dont "visee" vaut "camera" (la boule de feu de Jeanzantest). Créé par
## pouvoirs.gd. combat_joueur.gd lui demande la direction au départ du sort. Pendant la
## préparation, un rond orange au sol montre où il éclatera : même calcul, donc jamais
## l'un sans l'autre. Tant qu'une touche gardée la relance, il reste là entre deux boules.
##
## Un ennemi cliqué, à portée et en vue, passe avant le regard : le sort le suit, et le
## rond est sur lui. Mort ou parti trop loin, il ne compte plus.
##
## Le regard ne donne que le côté. La hauteur se règle seule, sur le premier ennemi de la
## ligne ; sans ennemi, le sort descend jusqu'au sol, au bout de sa portée.

const EffetsDanger := preload("res://scripts/effets_danger.gd")
const Explosion := preload("res://scripts/explosion.gd")
const VISEE := "camera"
const MARGE := 0.4         # mètres entre la ligne et le bord d'un corps, pour le toucher
const RAYON_ORDINAIRE := 0.4  # d'un squelette
const ORANGE := Color(1.0, 0.5, 0.1)
const FOND := 0.04         # presque transparent : de près, le rond couvre tout le sol
const TRAIT := 0.6
const TRAIT_PAR_M := 0.004 # le bord garde la même finesse à l'écran, de près ou de loin
const TRAIT_MIN := 0.04
const TRAIT_MAX := 0.12
const REDESSIN_S := 0.05
const SOL_M := 8.0         # hauteur où chercher le sol, au-dessus et au-dessous
const ROCHER := "rocher"   # l'effet qui tombe du ciel (rocher_de_feu.gd)
const EN_L_AIR_M := 3.0    # plus haut au-dessus du sol, celui qu'on vise vole
const DEVANT_LE_MUR_M := 0.8  # il tombe au pied du mur, pas dedans

var _combat: Node
var _pouvoirs: Node
var _joueur: CharacterBody3D
var _ancre: Node3D
var _depuis_dessin := 0.0
var _de_dos := false
var _retenu: Node3D  # l'ennemi cliqué que suit la préparation en cours
var _derniere := {}  # la fiche dont on montre le rond


func _ready() -> void:
	name = "Viseur"
	_pouvoirs = get_parent()
	_combat = _pouvoirs.get_parent()
	_joueur = _combat.get_parent()


func _exit_tree() -> void:
	_effacer()


## Où part [param capacite] : {"direction": Vector3, "point": où elle éclate, Vector3.INF
## si c'est nulle part, "cible": l'ennemi cliqué qu'elle suit, ou null}. Pour un rocher, le
## point est toujours quelque part, et "en_l_air" dit s'il éclate sur quelqu'un qui vole.
func viser(capacite: Dictionary) -> Dictionary:
	var vise := _viser_tout_droit(capacite)
	return _du_ciel(vise, capacite) if capacite.get("effet", "") == ROCHER else vise


func _viser_tout_droit(capacite: Dictionary) -> Dictionary:
	var depart: Vector3 = _joueur.global_position + _combat.HAUTEUR_TIR
	var clique := _clique(capacite)
	if clique != null:
		var corps := clique.global_position + Explosion.HAUTEUR_CORPS
		return {"direction": depart.direction_to(corps), "point": corps, "cible": clique}
	var portee := float(capacite["portee"])
	var regard := _regard()
	var but := _premier_ennemi(depart, regard, portee)
	if but != Vector3.INF:
		return {"direction": depart.direction_to(but), "point": but, "cible": null}
	but = depart + regard * portee
	if not _combat._en_vol_de_combat():
		var sol := Explosion.obstacle(_monde(), but + Vector3.UP * SOL_M, but + Vector3.DOWN * SOL_M)
		if not sol.is_empty():
			but = sol.position
	var direction := depart.direction_to(but)
	var mur := Explosion.obstacle(_monde(), depart, but + direction)
	return {"direction": direction, "point": Vector3.INF if mur.is_empty() else mur.position, "cible": null, "decor": true}


# Un rocher tombe au sol, sous ce qu'on vise, et jamais plus loin que sa portée. Un dragon en
# plein vol le prend sur le dos.
func _du_ciel(vise: Dictionary, capacite: Dictionary) -> Dictionary:
	var pieds := _joueur.global_position
	var portee := float(capacite["portee"])
	var point: Vector3 = vise["point"] if vise["point"] != Vector3.INF else pieds + Vector3(vise["direction"]) * portee
	var ecart := point - pieds
	var loin := Vector2(ecart.x, ecart.z).length()
	if vise.has("decor"):
		loin = maxf(loin - DEVANT_LE_MUR_M, 0.0)
	var a_plat := Vector3(ecart.x, 0.0, ecart.z).normalized() * minf(loin, portee)
	point = Vector3(pieds.x + a_plat.x, point.y, pieds.z + a_plat.z)
	var sol := Explosion.obstacle(_monde(), point + Vector3.UP, point + Vector3.DOWN * SOL_M)
	var en_l_air: bool = sol.is_empty() or point.y - sol.position.y > EN_L_AIR_M
	return vise.merged({"point": point if en_l_air else sol.position, "en_l_air": en_l_air}, true)


# L'ennemi cliqué, si le sort peut l'atteindre. Le dragon vert en vol s'éloigne plus vite
# qu'on ne prépare : sa distance ne se juge qu'au début, comme pour les autres sorts.
func _clique(capacite: Dictionary) -> Node3D:
	var clique: Node3D = _combat._cible_du_clic()
	if clique == null or not clique.est_vivant():
		return null
	var suivi: bool = is_instance_valid(_retenu) and clique == _retenu \
		and clique.has_method("suivi_en_vol") and clique.suivi_en_vol()
	return clique if suivi or _combat._refus_de_visee(clique, capacite) == "" else null


# À plat, sauf en vol de combat.
func _regard() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera != null and _combat._en_vol_de_combat():
		return -camera.global_basis.z
	return _pouvoirs.direction_de_coup()


# Le milieu du premier corps sur la ligne et en vue, Vector3.INF s'il n'y en a pas.
func _premier_ennemi(depart: Vector3, regard: Vector3, portee: float) -> Vector3:
	var sur_la_ligne: Array = []  # [mètres, point, ennemi]
	for ennemi: Node3D in _pouvoirs.ennemis_atteignables():
		var corps: Vector3 = ennemi.global_position + Explosion.HAUTEUR_CORPS
		if ennemi.has_method("axe_visee"):
			var pas := _entree_dans_un_long(depart, regard, portee, ennemi, corps.y)
			if pas >= 0.0:
				var dedans := depart + regard * (pas + 1.0)
				sur_la_ligne.append([pas, Vector3(dedans.x, corps.y, dedans.z), ennemi])
			continue
		var rayon = ennemi.get("rayon_corps")
		var epais := maxf(float(rayon) if rayon != null else 0.0, RAYON_ORDINAIRE)
		var metres := (corps - depart).dot(regard)
		var ecart := corps - depart - regard * metres
		if not _combat._en_vol_de_combat():
			ecart.y = 0.0
		if metres > 0.0 and metres - epais <= portee and ecart.length() <= epais + MARGE:
			sur_la_ligne.append([metres - epais, corps, ennemi])
	sur_la_ligne.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for candidat: Array in sur_la_ligne:
		if Explosion.voit(_monde(), depart, candidat[1], candidat[2]):
			return candidat[1]
	return Vector3.INF


# À combien de mètres la ligne atteint un corps allongé (boss, éléphant), -1 si elle
# passe à côté.
func _entree_dans_un_long(depart: Vector3, regard: Vector3, portee: float, long: Node3D, hauteur: float) -> float:
	for i in int(portee) + 1:
		var point := depart + regard * i
		if not _combat._en_vol_de_combat():
			point.y = hauteur
		if Explosion.distance_au_corps(point, long) <= MARGE:
			return float(i)
	return -1.0


func _monde() -> Node3D:
	return _joueur.get_parent()


# --- Pendant la préparation -------------------------------------------------------

func _prepare() -> bool:
	return _combat.incante() and _combat._incantation.get("visee", "") == VISEE


# Ce qui se prépare, ou ce qu'une touche gardée va relancer dès la fin de sa recharge ; {} : rien.
func _en_vue() -> Dictionary:
	if _prepare():
		_derniere = _combat._incantation
	elif not _derniere.is_empty() and (not _combat._tir_tenu.en_cours() or _combat.recharge_restante(_derniere["id"]) <= 0.0):
		_derniere = {}
	return _derniere


# Il regarde où il va tirer, sauf s'il court dans l'autre sens : il ne se retourne alors que
# le temps de lancer.
func _physics_process(_delta: float) -> void:
	if _en_vue().is_empty():
		_de_dos = false
		_retenu = null
		return
	if not _prepare() and _combat.en_action():
		return
	_retenu = _clique(_derniere)
	var regard := _regard() if _retenu == null else _joueur.global_position.direction_to(_retenu.global_position)
	_de_dos = _joueur.en_deplacement and regard.dot(_joueur.devant()) < (0.0 if _de_dos else -0.3)
	_combat._regard = Vector3.ZERO if _de_dos else regard


func _process(delta: float) -> void:
	if _en_vue().is_empty():
		_effacer()
		return
	_depuis_dessin += delta
	if is_instance_valid(_ancre) and _depuis_dessin < REDESSIN_S:
		return
	var point: Vector3 = viser(_derniere)["point"]
	if point == Vector3.INF:
		_effacer()
	elif not is_instance_valid(_ancre) or _ancre.global_position.distance_to(point) > 0.03:
		_dessiner(point, float(_derniere["rayon_explosion"]))


func _dessiner(point: Vector3, rayon: float) -> void:
	_effacer()
	_depuis_dessin = 0.0
	_ancre = Node3D.new()
	_ancre.name = "RondDeVisee"
	_monde().add_child(_ancre)
	_ancre.global_position = point
	var bord := PackedVector3Array()
	for i in 32:
		bord.append(point + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 32.0) * rayon)
	var trait_m := clampf(_joueur.global_position.distance_to(point) * TRAIT_PAR_M, TRAIT_MIN, TRAIT_MAX)
	for zone in [EffetsDanger.disque(_ancre, rayon, Color(ORANGE, FOND)), EffetsDanger.lisere(_ancre, bord, trait_m, Color(ORANGE, TRAIT))]:
		zone.remove_from_group("annonce_sol")  # pas une menace pour le héros
		zone.material_override.render_priority = -1  # les vraies menaces se voient par-dessus


func _effacer() -> void:
	if is_instance_valid(_ancre):
		_ancre.queue_free()
		_ancre.name = "RondEfface"
	_ancre = null
