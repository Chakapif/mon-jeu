extends Node
## =============================================================================
## vol_vorndrak.gd — Le duel en vol : Vorndrak seul, jusqu'à sa mort en l'air
## =============================================================================
## Trois temps, selon la vie qui lui reste (« duel_en_vol » de duel_dragons.json) :
##   FACE     morsure et crachat, comme avant (dragon_combat.gd) ;
##   CHARGE   en plus, il recule et fonce : on s'écarte de côté, puis on le frappe quand il
##            se retourne ;
##   BLESSÉ   il brûle, vole plus bas que le joueur, et crache plusieurs boules de suite. Il
##            charge plus souvent, et ses écailles se referment : elles n'arrêtent pas les
##            coups, elles en retiennent une part, sauf quelques secondes après une charge
##            esquivée. Même arrivé blessé, il faut donc aller chercher sa mort.
## Un vol fini sans l'avoir tué : sa vie reste où elle en est, et un tremplin s'allume au
## bord du lac pour repartir.

enum Pas { RIEN, RECULE, ANNONCE, FONCE }

const FEU := preload("res://scenes/effets/feu.tscn")
const TREMPLIN := preload("res://scenes/tremplin_combat.tscn")
const Coulisses := preload("res://scripts/coulisses.gd")
const ATTAQUE := "charge en vol"

var duel: Node                # duel_dragons.gd
var pas := Pas.RIEN
var tirage := RandomNumberGenerator.new()
var _temps := 0.0
var _avant_charge := 0.0
var _depart := Vector3.ZERO     # d'où il part
var _sens := Vector3.FORWARD    # où il fonce
var _longueur := 0.0
var _fait := 0.0
var _touche := false
var _pose_avant := Transform3D.IDENTITY
var _braises: Array[Node3D] = []
var _boules := 0                # déjà crachées dans la salve en cours
var _plaie: Node3D
var _tremplin: Node3D
var _vivait := false
var _ouvert := 0.0              # secondes où ses écailles sont ouvertes


func _ready() -> void:
	name = "Vol"
	tirage.randomize()


func reglage(nom: String) -> float:
	return float(duel.reglages["duel_en_vol"][nom])


func _part() -> float:
	var vie: Personnage = duel.combat.cible.personnage
	return float(vie.obtenir_pv()) / maxf(vie.obtenir_pv_max(), 1.0)


func blesse() -> bool:
	return is_instance_valid(duel.combat.cible) and _part() <= reglage("blesse_part")


func occupe() -> bool:
	return pas != Pas.RIEN


## La zone de la charge annoncée : une bande droite, d'où il est jusqu'au bout.
func dans_le_couloir(point: Vector3, marge := 0.0) -> bool:
	var vers := point + Vector3.UP - _depart
	var long := clampf(vers.dot(_sens), 0.0, _longueur)
	return pas in [Pas.ANNONCE, Pas.FONCE] and vers.distance_to(_sens * long) < reglage("rayon_m") + marge


## Secondes avant qu'il arrive sur [param point].
func dans_combien(point: Vector3) -> float:
	var loin := (point - _depart).dot(_sens) - _fait
	return maxf(loin, 0.0) / reglage("vitesse_m_s") + (reglage("annonce_s") - _temps if pas == Pas.ANNONCE else 0.0)


## Appelé à chaque image par dragon_combat.gd quand il est face au joueur en vol. Vrai :
## il charge, sa pose est donnée ici.
func mener(delta: float) -> bool:
	var combat: Node = duel.combat
	var vol: Node = combat._vol()
	if vol == null or not vol.en_vol_de_combat():
		arreter()
		return false
	_saigner()
	_ouvert = maxf(_ouvert - delta, 0.0)
	if pas == Pas.RIEN:
		if _part() > reglage("charge_part"):
			return false
		_avant_charge -= delta
		if _avant_charge > 0.0 or combat._geste != "" or _boules > 0:
			return false
		_reculer()
	_temps += delta
	var joueur: CharacterBody3D = duel.joueur
	match pas:
		Pas.RECULE:
			var part := smoothstep(0.0, 1.0, _temps / reglage("recule_s"))
			var face := _face(joueur.global_position - _depart)
			combat._pose = Transform3D(_pose_avant.basis.slerp(face, part),
					_pose_avant.origin.lerp(_depart - face * combat._tete_locale, part))
			if _temps >= reglage("recule_s"):
				_annoncer()
		Pas.ANNONCE:
			_allumer(_temps / reglage("annonce_s"))
			if _temps >= reglage("annonce_s"):
				pas = Pas.FONCE
				_temps = 0.0
				duel.attaques._jouer_son("rugissement", _depart)
		Pas.FONCE:
			var avant := _fait
			_fait = minf(_fait + reglage("vitesse_m_s") * delta, _longueur)
			combat._pose.origin = _depart + _sens * _fait - combat._pose.basis * combat._tete_locale
			_frapper(avant)
			if _fait >= _longueur:
				_finir()
	combat._tete = combat._pose * combat._tete_locale
	combat._cap = atan2(combat._pose.basis.z.x, combat._pose.basis.z.z)
	return true


func _face(vers: Vector3) -> Basis:
	var plat := Vector2(vers.x, vers.z).length()
	return Basis(Vector3.UP, atan2(vers.x, vers.z)) * Basis(Vector3.RIGHT, clampf(-atan2(vers.y, plat), -0.6, 0.6))


# Il prend du champ, de son côté du joueur, jamais tout à fait au même angle.
func _reculer() -> void:
	var combat: Node = duel.combat
	pas = Pas.RECULE
	_temps = 0.0
	_touche = false
	_fait = 0.0
	_pose_avant = combat._pose.orthonormalized()
	var ici: Vector3 = duel.joueur.global_position
	var vers: Vector3 = (combat._tete - ici) * Vector3(1, 0, 1)
	vers = vers.normalized() if vers.length() > 0.5 else Vector3.BACK
	vers = vers.rotated(Vector3.UP, deg_to_rad(tirage.randf_range(-1.0, 1.0) * reglage("angle_deg")))
	_depart = ici + vers * reglage("recule_m") + Vector3.UP * 3.0
	var sol: Vector3 = duel.attaques._sol(_depart)
	_depart.y = maxf(_depart.y, sol.y + 4.0)


# Le trajet est fixé ici : il ne tournera plus. Des braises tombent sur toute sa longueur.
func _annoncer() -> void:
	pas = Pas.ANNONCE
	_temps = 0.0
	var but: Vector3 = duel.joueur.global_position + Vector3.UP
	_sens = (but - _depart).normalized()
	_longueur = _depart.distance_to(but) + reglage("depasse_m")
	duel.combat._pose = Transform3D(_face(_sens), _depart - _face(_sens) * duel.combat._tete_locale)
	for i in ceili(_longueur / 4.0):
		var braise := FEU.instantiate() as Node3D
		braise.scale = Vector3.ONE * 1.6
		braise.visible = false
		braise.top_level = true
		add_child(braise)
		braise.global_position = _depart + _sens * (i + 0.5) * 4.0
		_braises.append(braise)
	duel.noter("Vorndrak : charge en vol, %.0f m" % _longueur)
	duel.attaques._jouer_son("dragon_feu", _depart)
	get_node("/root/Debug").noter_attaque(duel.combat.cible, ATTAQUE,
			reglage("annonce_s") + _longueur / reglage("vitesse_m_s"))


func _allumer(part: float) -> void:
	for i in _braises.size():
		_braises[i].visible = i < part * 1.6 * _braises.size()


func _frapper(avant: float) -> void:
	if _touche:
		return
	var a := _depart + _sens * avant
	var b := _depart + _sens * _fait
	var corps: Vector3 = duel.joueur.global_position + Vector3.UP
	if Geometry3D.get_closest_point_to_segment(corps, a, b).distance_to(corps) <= reglage("rayon_m"):
		_touche = true
		duel.coups.toucher_le_joueur("vorndrak", ATTAQUE)


# Il revient de loin, sans attaquer : c'est là qu'on le frappe.
func _finir() -> void:
	arreter()
	var combat: Node = duel.combat
	combat._depart_transit = combat._pose.orthonormalized()
	combat._transit = 0.0
	combat._attente_geste = reglage("souffle_s")
	_avant_charge = reglage("blesse_tous_les_s" if blesse() else "tous_les_s")
	if not _touche:
		_ouvert = reglage("ouvert_s")
		if blesse():
			duel.noter("Vorndrak : charge esquivée, écailles ouvertes %.1f s" % _ouvert)
			var effets: GDScript = duel.effets_dragons("ouvrir_la_roche")
			if effets != null:
				effets.ouvrir_la_roche(duel.attaques._dragon.corps(), "vorndrak", _ouvert)


func arreter() -> void:
	pas = Pas.RIEN
	_boules = 0
	for braise in _braises:
		if is_instance_valid(braise):
			braise.queue_free()
	_braises.clear()


# --- Blessé ----------------------------------------------------------------------

## Il vient de cracher : secondes avant la boule suivante de la salve, ou -1.
func encore_une_boule() -> float:
	if not blesse():
		_boules = 0
		return -1.0
	_boules += 1
	if _boules >= int(reglage("salve")):
		_boules = 0
		return -1.0
	return reglage("entre_boules_s")


## Vrai : au milieu d'une salve, il crache même de près.
func crache_encore() -> bool:
	return _boules > 0


## Mètres sous le joueur où il tient sa tête : blessé, il perd de la hauteur.
func plus_bas() -> float:
	return reglage("blesse_bas_m") if blesse() else 0.0


## Ce qui passe d'un coup du joueur. Au sol et tant qu'il n'est pas blessé : tout.
func a_travers_les_ecailles(degats: int) -> int:
	if not blesse() or _ouvert > 0.0 or not duel.combat.en_vol_de_combat():
		return degats
	return roundi(degats * reglage("ecailles_part"))


func _saigner() -> void:
	if not blesse():
		return
	if _plaie == null:
		_plaie = FEU.instantiate() as Node3D
		_plaie.scale = Vector3.ONE * 6.0
		_plaie.top_level = true
		add_child(_plaie)
		duel.noter("Vorndrak brûle : il perd de la hauteur")
	_plaie.global_position = duel.attaques._dragon.corps().global_position
	_plaie.scale = Vector3.ONE * (9.0 if _ouvert > 0.0 else 4.0)  # ouvertes, le feu en sort


# --- Repartir -----------------------------------------------------------------------

## Retombé sans l'avoir tué (evenement_manche.gd) : un tremplin s'allume au bord du lac.
func apres_un_vol(repere: Vector3) -> void:
	var vie: Personnage = duel.combat.cible.personnage
	duel.noter("vol fini, Vorndrak a encore %d %% de sa vie" % roundi(100.0 * vie.obtenir_pv() / vie.obtenir_pv_max()))
	if is_instance_valid(_tremplin):
		return
	_tremplin = TREMPLIN.instantiate()
	_tremplin.nom = "bord du lac"
	_tremplin.reglages_propres = reglages_du_vol()
	_tremplin.top_level = true
	add_child(_tremplin)
	_tremplin.global_position = duel.attaques._sol(repere + Vector3.UP * 3.0)
	duel.noter("un tremplin s'allume au bord du lac")


## Ce que ce duel change au vol d'un tremplin (tremplin.gd, « reglages_propres »).
func reglages_du_vol() -> Dictionary:
	return { "duree_combat": reglage("duree_s"), "hauteur_saut": reglage("hauteur_saut_m") }


# Vorndrak mort, ou l'évènement oublié : plus de tremplin au bord du lac, plus de plaie.
func _physics_process(_delta: float) -> void:
	var cible: Variant = duel.combat.cible
	var vif: bool = duel.combat.situation == duel.combat.Situation.VIVANT and is_instance_valid(cible) \
			and not Coulisses.y_est(duel.combat)
	if _vivait and duel.combat.situation == duel.combat.Situation.CHUTE:
		var en_vol: Node = duel.combat._vol()
		if en_vol != null and en_vol.en_vol_de_combat():  # c'est fini : on redescend le voir
			en_vol._restant = minf(en_vol._restant, reglage("apres_sa_mort_s"))
			duel.noter("Vorndrak est mort en l'air")
	_vivait = vif
	if not vif and occupe():
		arreter()  # tué en pleine charge
	if _plaie != null and (not vif or not blesse()):
		_plaie.queue_free()
		_plaie = null
	if is_instance_valid(_tremplin):
		var evenement := get_tree().get_first_node_in_group("evenement_manche")
		if not vif or evenement == null or not evenement._cycle_ouvert():
			_tremplin.queue_free()
			_tremplin = null
