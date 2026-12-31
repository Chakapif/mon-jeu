extends Node
## =============================================================================
## effort.gd — Un travail qui prend du temps : renverser une échelle, poser un étai…
## =============================================================================
##     effort.commencer("renverser l'échelle", 1.2, tient, fait)
## Un clic droit le commence, il finit seul. Le héros doit rester sur place : s'il s'éloigne, s'il
## reçoit un coup ou si [param tient] devient faux, tout est à refaire. Une barre ; un coup ou un pas
## qui l'interrompt est dit en une ligne courte (butin_joueur.gd, message).

const Barre := preload("res://scripts/barre_incantation.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const BOUGE := 1.3  # m

var quoi := ""

var _duree := 0.0
var _reste := 0.0
var _depuis := Vector3.ZERO
var _tient := Callable()
var _fait := Callable()
var _pv := 0
var _barre := Barre.new()


func _init() -> void:
	name = "Effort"


func _ready() -> void:
	add_child(_barre)
	get_node("/root/Joueur").personnage.pv_change.connect(_sur_pv)


func occupe() -> bool:
	return _reste > 0.0


func commencer(nom: String, duree: float, tient: Callable, fait: Callable) -> bool:
	var heros := _heros()
	if occupe() or heros == null or not get_node("/root/Joueur").personnage.est_vivant() or not tient.call():
		return false
	quoi = nom
	_duree = duree
	_reste = duree
	_depuis = heros.global_position
	_tient = tient
	_fait = fait
	_pv = get_node("/root/Joueur").personnage.obtenir_pv()
	get_node("/root/Debug").noter("siege", "le héros commence : %s (%.1f s)" % [nom, duree])
	return true


func couper(pourquoi: String) -> void:
	if not occupe():
		return
	_reste = 0.0
	_barre.montrer(-1.0)
	get_node("/root/Debug").noter("siege", "interrompu, %s : %s" % [quoi, pourquoi])
	# Un coup ou un pas : le joueur le voit, en une ligne courte.
	var dit: String = {"il a reçu un coup": "Interrompu : tu as été touché", "il a bougé": "Interrompu : tu as bougé"}.get(pourquoi, "")
	var butin := ToucheFouiller.butin_joueur(self)
	if dit != "" and butin != null:
		butin.message(dit)


func _physics_process(delta: float) -> void:
	if not occupe():
		return
	var heros := _heros()
	if heros == null or heros.global_position.distance_to(_depuis) > BOUGE:
		couper("il a bougé")
	elif not _tient.call():
		couper("ce n'est plus possible")
	else:
		_reste -= delta
		_barre.montrer(1.0 - _reste / _duree)
		if _reste <= 0.0:
			_barre.montrer(-1.0)
			get_node("/root/Debug").noter("siege", "fait : %s" % quoi)
			_fait.call()


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv < _pv:
		couper("il a reçu un coup")
	_pv = pv


func _heros() -> Node3D:
	return get_tree().get_first_node_in_group("joueur") as Node3D
