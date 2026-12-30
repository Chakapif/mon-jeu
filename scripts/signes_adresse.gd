extends Node
## =============================================================================
## signes_adresse.gd — Ce qu'on voit d'une esquive parfaite et d'une mise à mort
## =============================================================================
## Posé par main.gd dès que l'un des deux systèmes est allumé. Affichage seulement : les
## règles sont dans esquive_parfaite.gd et mise_a_mort.gd, dont il suit les signaux.
##   Esquive parfaite : un reflet d'acier au moment du choc, de fins filets clairs qui
##   suivent les mains tant que le sort est offert, et les cases concernées cernées
##   d'acier.
##   Mise à mort : un ennemi à bout s'effrite, la touche 1 se cerne d'acier ; achevé,
##   un filet de vie et un filet de mana remontent jusqu'au héros.
## Acier et os seulement. L'or est à la parade, le violet et le noir au dernier boss.
## Dessins : data/effets_heros.json. Réglages : data/coups_d_adresse.json, « signes ».

const EffetsHeros := preload("res://scripts/effets_heros/effets_heros.gd")
const HerosVisible := preload("res://scripts/heros_visible.gd")
const MAINS := ["handslot.r", "handslot.l"]
const IMMEDIAT := "immediat"
const A_BOUT := "a_bout"

var _hud: CanvasLayer
var _combat: Node
var _joueur: CharacterBody3D
var _parfaite: Node
var _mise_a_mort: Node
var _reglages: Dictionary
var _acier: Color
var _squelette: Skeleton3D
var _mains: Array[Node3D] = []  # suivies par les filets, tant que le sort est offert
var _prete := false             # la touche 1 est cernée
var _avant_eclat := 0.0
var _avant_debris := 0.0


func _init(hud: CanvasLayer, combat: Node) -> void:
	name = "SignesAdresse"
	_hud = hud
	_combat = combat


func _ready() -> void:
	_joueur = _combat.get_parent()
	_reglages = Catalogue.reglages_adresse()["signes"]
	_acier = Color(str(_reglages["lisere"]))
	_parfaite = _combat.get_node_or_null("EsquiveParfaite")
	_mise_a_mort = _combat.get_node_or_null("MiseAMort")
	var squelettes := _joueur.get_node("Knight").find_children("*", "Skeleton3D", true, false)
	if not squelettes.is_empty():
		_squelette = squelettes[0]
	if _parfaite != null:
		_parfaite.offerte.connect(_sur_offerte)
		_parfaite.rendue.connect(_reflet)
		_parfaite.finie.connect(func(_utilisee: bool) -> void: _eteindre_les_mains())
	if _mise_a_mort != null:
		_mise_a_mort.reussie.connect(_sur_mise_a_mort)


func _process(delta: float) -> void:
	if _parfaite != null and _parfaite.reste > 0.0:
		_suivre_les_mains(delta)
	if _mise_a_mort != null:
		var prete: bool = _mise_a_mort.prete()
		if prete != _prete:
			_prete = prete
			_hud.faire_briller(_mise_a_mort.case(), prete, A_BOUT, _acier)
		_effriter(delta)


# --- Esquive parfaite ----------------------------------------------------------

func _sur_offerte(_duree: float) -> void:
	_reflet()
	for case: int in _parfaite.cases_a_incantation():
		_hud.faire_briller(case, true, IMMEDIAT, _acier)
	if _mains.is_empty() and EffetsHeros.actifs() and _squelette != null:
		for os in MAINS:
			var main := Node3D.new()
			_joueur.get_parent().add_child(main)
			main.global_position = _ou_est(os)
			main.reset_physics_interpolation()
			_mains.append(main)
			EffetsHeros.suivre(_joueur.get_parent(), main, "sort_immediat")


func _reflet() -> void:
	if EffetsHeros.actifs():
		EffetsHeros.jouer(_joueur.get_parent(), "esquive_parfaite", _joueur.global_position + Vector3.UP * 1.1,
			_joueur.devant(), _joueur.global_position.y)


func _suivre_les_mains(delta: float) -> void:
	_avant_eclat -= delta
	for i in _mains.size():
		_mains[i].global_position = _ou_est(MAINS[i])
	if _avant_eclat <= 0.0 and not _mains.is_empty():
		_avant_eclat = float(_reglages["mains_s"])
		EffetsHeros.jouer(_joueur.get_parent(), "main_vive", _mains.pick_random().global_position,
			Vector3.UP, _joueur.global_position.y)


func _ou_est(os: String) -> Vector3:
	return (_squelette.global_transform * HerosVisible.pose(_squelette, os)).origin


func _eteindre_les_mains() -> void:
	for case in get_node("/root/Joueur").personnage.sorts.obtenir_barre().size():
		_hud.faire_briller(case, false, IMMEDIAT)
	for main in _mains:
		main.queue_free()  # son filet s'efface tout seul
	_mains.clear()


# --- Mise à mort ---------------------------------------------------------------

# Les plus proches seulement : les effets à la fois sont comptés (effets_heros.json).
func _effriter(delta: float) -> void:
	_avant_debris -= delta
	if _avant_debris > 0.0 or not EffetsHeros.actifs():
		return
	_avant_debris = float(_reglages["effrite_s"])
	var ici := _joueur.global_position
	var a_bout := get_tree().get_nodes_in_group("ennemis").filter(func(e: Node3D) -> bool:
		return e.global_position.distance_to(ici) <= float(_reglages["effrite_portee_m"]) and _mise_a_mort.a_bout(e))
	a_bout.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_to(ici) < b.global_position.distance_to(ici))
	for ennemi: Node3D in a_bout.slice(0, int(_reglages["effrite_nombre"])):
		var ou := ennemi.global_position + Vector3(randf_range(-0.2, 0.2), randf_range(0.7, 1.4), randf_range(-0.2, 0.2))
		EffetsHeros.jouer(_joueur.get_parent(), "a_bout_" + EffetsHeros.matiere(ennemi), ou, Vector3.DOWN,
			ennemi.global_position.y)


func _sur_mise_a_mort(proie: Node3D, vie: int, mana: int) -> void:
	if not EffetsHeros.actifs():
		return
	var depart := proie.global_position + Vector3.UP
	EffetsHeros.jouer(_joueur.get_parent(), "mise_a_mort", depart, _joueur.devant(), proie.global_position.y)
	if vie > 0:
		_remonter(depart, "vie_reprise", 0.5)
	if mana > 0:
		_remonter(depart, "mana_repris", -0.5)


# Un filet part du corps et rejoint la poitrine du héros, en s'écartant de [param cote] mètres.
func _remonter(depart: Vector3, filet: String, cote: float) -> void:
	var grain := Node3D.new()
	_joueur.get_parent().add_child(grain)
	grain.global_position = depart
	grain.reset_physics_interpolation()
	EffetsHeros.suivre(_joueur.get_parent(), grain, filet)
	var avancer := func(part: float) -> void:
		var but := _joueur.global_position + Vector3.UP * 1.1
		var travers := (but - depart).cross(Vector3.UP).normalized() * cote + Vector3.UP * 0.6
		grain.global_position = depart.lerp(but, part) + travers * sin(part * PI)
	var geste := grain.create_tween()
	geste.tween_method(avancer, 0.0, 1.0, float(_reglages["reprise_s"])).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	geste.tween_callback(grain.queue_free)
