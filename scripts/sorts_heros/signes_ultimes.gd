extends Node
## =============================================================================
## signes_ultimes.gd — Géant, pluie de flèches et pluie de météores, en réaliste
## =============================================================================
## À la place de signes_ultimes.gd (dossier scripts) quand « beaux_sorts » est allumé. Suit
## les signaux d'ultimes_talents.gd ; les recettes sont dans effets_sorts_heros.gd. La pluie de
## flèches part de son arc : chaque vraie flèche y est dessinée, et quelques-unes en plus
## (flot_de_fleches.gd). La corde de l'arc et la traînée de la main suivent son geste.

const Effets := preload("res://scripts/sorts_heros/effets_sorts_heros.gd")
const Calques := preload("res://scripts/calques.gd")
const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
## Les pas du géant : un tous les tant de mètres.
const PAS_M := 2.6
const MAIN_DE_CORDE := "handslot.r"
const MAIN_DE_L_ARC := "handslot.l"
const CORDE := "Draw"             # la déformation de l'arc qui tend sa corde, s'il en a une
const ENTRE_LES_MAINS := Vector2(0.30, 0.75)  # mètres : la main à la corde, puis la corde tendue

var _ultimes: Node
var _joueur: CharacterBody3D
var _effets: Node:
	get:
		if not is_instance_valid(_effets):
			_effets = Effets.de(self)
		return _effets
var _dernier_pas := Vector3.ZERO
var _flot: Node3D
var _trainee: Node3D
var _corps: Skeleton3D
var _corde: MeshInstance3D  # le maillage de l'arc, si sa corde se tend
var _depuis := INF          # secondes depuis la dernière vraie flèche
var _en_plus: Array = []    # [dans combien de secondes, but] : les flèches seulement visuelles


func _ready() -> void:
	name = "Signes"
	_ultimes = get_parent()
	_joueur = _ultimes.get_parent().get_parent().get_parent()
	_ultimes.commence.connect(_sur_changement.bind(true))
	_ultimes.fini.connect(_sur_changement.bind(false))
	_ultimes.decochee.connect(_sur_fleche)


func _process(delta: float) -> void:
	if is_instance_valid(_flot) and _flot.get_parent() != _joueur.get_parent():  # il a changé de monde en tirant
		_fermer_le_flot()
		_ouvrir_le_flot()
	if is_instance_valid(_flot):
		_depuis += delta
		_tendre_la_corde()
		for une: Array in _en_plus.duplicate():
			une[0] -= delta
			if une[0] <= 0.0:
				_en_plus.erase(une)
				_flot.tirer(_place(MAIN_DE_L_ARC), une[1])
	if _ultimes.en_cours() == _ultimes.GEANT and _joueur.is_on_floor() \
			and _joueur.global_position.distance_to(_dernier_pas) > PAS_M:
		_dernier_pas = _joueur.global_position
		_effets.marcher(_joueur.get_parent(), _dernier_pas)


# --- La pluie de flèches -------------------------------------------------------------------

func _ouvrir_le_flot() -> void:
	_corps = null
	for corps: Skeleton3D in _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false):
		if corps.find_bone(MAIN_DE_CORDE) >= 0:
			_corps = corps
			break
	_corde = null
	for maille: MeshInstance3D in _joueur.get_node("Knight").find_children("*", "MeshInstance3D", true, false):
		if maille.mesh != null and maille.is_visible_in_tree() and maille.find_blend_shape_by_name(CORDE) >= 0:
			_corde = maille
			break
	var fiche: Dictionary = _ultimes._capacite
	_flot = _effets.ouvrir_le_flot(_joueur.get_parent(), fiche["modele"], float(fiche["vitesse_projectile"]))
	_depuis = INF
	_en_plus.clear()
	if EffetsHeros.actifs() and _corps != null:
		_trainee = EffetsHeros.trainee_de_main(_joueur.get_parent(), "corde", func() -> Array:
			return [_place(MAIN_DE_CORDE)] if _depuis < 0.25 else [])
		_trainee.seule = false  # il s'arrête parfois de tirer, sans que ce soit fini


func _fermer_le_flot() -> void:
	if is_instance_valid(_flot):
		_flot.finir()
	_flot = null
	_depuis = INF
	if is_instance_valid(_trainee):
		_trainee.seule = true
	_en_plus.clear()
	if is_instance_valid(_corde):
		_corde.set_blend_shape_value(_corde.find_blend_shape_by_name(CORDE), 0.0)


# La vraie flèche ne se dessine pas elle-même : le flot la montre, de l'arc jusqu'où elle touche.
func _sur_fleche(fleche: Node3D, cible: Node3D) -> void:
	if not is_instance_valid(_flot):
		return
	var r: Dictionary = _effets.sorts["pluie_fleches"]
	var but: Vector3 = fleche.global_position + fleche.direction * float(fleche.portee)
	if cible != null:
		but = cible.global_position + Vector3.UP
	var rang: int = _flot.tirer(_place(MAIN_DE_L_ARC), but)
	var flot := _flot
	fleche.arrive.connect(func(point: Vector3) -> void:
		if is_instance_valid(flot):
			flot.arreter(rang, point))
	# Entre deux vraies flèches, d'autres, vers le même but : le flot reste serré face à un seul.
	var entre: float = _ultimes._entre_deux
	_depuis = 0.0
	if entre > float(r["serre_s"]):
		for i in int(r["de_plus"]):
			_en_plus.append([entre * (i + 1) / (int(r["de_plus"]) + 1), _but_voisin(but, cible != null, float(r["ecart_m"]))])


# Près du même but. Une flèche perdue s'arrête au décor, comme les vraies.
func _but_voisin(but: Vector3, touche: bool, ecart: float) -> Vector3:
	var arc := _place(MAIN_DE_L_ARC)
	but += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 0.6), randf_range(-1.0, 1.0)) * ecart * (1.0 if touche else 2.5)
	if touche:
		return but
	var requete := PhysicsRayQueryParameters3D.create(arc, but, Calques.OBSTACLES, [_joueur.get_rid()])
	return _joueur.get_world_3d().direct_space_state.intersect_ray(requete).get("position", but)


func _place(os: String) -> Vector3:
	if not is_instance_valid(_corps):
		return _joueur.global_position + Vector3.UP * 1.3
	return _corps.global_transform * HerosVisible.pose(_corps, os).origin


func _tendre_la_corde() -> void:
	if is_instance_valid(_corde):
		var ecart := _place(MAIN_DE_CORDE).distance_to(_place(MAIN_DE_L_ARC))
		_corde.set_blend_shape_value(_corde.find_blend_shape_by_name(CORDE),
			clampf(inverse_lerp(ENTRE_LES_MAINS.x, ENTRE_LES_MAINS.y, ecart), 0.0, 1.0))


func _sur_changement(effet: String, commence: bool) -> void:
	if effet == _ultimes.FLECHES:
		if commence:
			_ouvrir_le_flot()
		else:
			_fermer_le_flot()
	if effet != _ultimes.GEANT:
		return
	_dernier_pas = _joueur.global_position
	if commence:
		_effets.peser(_joueur.get_parent(), _dernier_pas)
	else:
		_effets.marcher(_joueur.get_parent(), _dernier_pas, 1.5)
