extends Node
## =============================================================================
## coup_evite.gd — Un coup annoncé, évité de justesse par une esquive
## =============================================================================
## Le seul endroit qui le reconnaît : tout ce qui récompense une belle esquive
## (talent, esquive parfaite) écoute le même signal.
##     const CoupEvite := preload("res://scripts/coup_evite.gd")
##     CoupEvite.de(joueur).evite.connect(...)
##
## De justesse : l'esquive est partie moins de « fenetre_s » avant le choc, d'un
## endroit que ce coup touchait. Sans elle, il portait ; partie plus tôt, ou
## d'ailleurs, elle ne compte pas.
##
## Chaque coup ANNONCÉ pose la question à l'instant du choc, après avoir blessé :
##     CoupEvite.juger(get_tree(), touche, self, "gros coup")
## « touche » est la fonction qui a décidé qui est blessé. Un coup simple ou un tir ne
## la pose pas. Une attaque qui dure (souffle, charge) la pose à chaque image.
## Là où l'esquive passe À TRAVERS le coup, elle compte même sans en sortir :
##     CoupEvite.juger(get_tree(), touche, self, "jet", gestes.esquive)
## Et quand « d'où elle est partie » n'a pas de sens (tout bouge), l'attaque le dit :
##     CoupEvite.traverser(joueur, self, "balayage")
##
## Ici, ce qui décide ; rien ne se montre. Réglages : data/coups_d_adresse.json. Posé
## par combat_joueur.gd. Code maison : Godot n'a rien de tel.

## Dans l'image du choc. [param par] : qui frappait ; [param sort] : l'esquive
## (« dash », « roulade »...). Une fois par esquive au plus.
signal evite(par: Node, attaque: String, sort: String)

const NOM := "CoupEvite"
## Partie trop tôt, mais de peu : écrit au journal, pour régler la fenêtre.
const PRESQUE_S := 0.8

var _combat: Node           # combat_joueur.gd
var _joueur: Node3D
var _fenetre := 0.0
var _depart := Vector3.ZERO  # d'où la dernière esquive est partie
var _depuis := INF           # secondes depuis ce départ
var _sort := ""
var _compte := false         # elle a déjà évité un coup


## Vrai si quelque chose, sur cette carte, récompense une belle esquive.
static func voulu() -> bool:
	return Catalogue.systeme_actif("arbre_talents") or Catalogue.systeme_actif("esquive_parfaite")


## Celui de [param joueur], ou null.
static func de(joueur: Node) -> Node:
	return joueur.get_node_or_null("CombatJoueur/" + NOM)


## [param touche] : func(point: Vector3) -> bool, vrai là où ce coup blesse.
## [param a_travers] : func(joueur) -> bool, vrai si son esquive le protège dans le coup.
static func juger(arbre: SceneTree, touche: Callable, par: Node, attaque: String, a_travers := Callable()) -> void:
	for joueur: Node3D in arbre.get_nodes_in_group("joueur"):
		var ici := de(joueur)
		if ici != null:
			ici._juger(touche, par, attaque, a_travers)


## [param joueur] était dans le coup, mais son esquive l'a traversé.
static func traverser(joueur: Node3D, par: Node, attaque: String) -> void:
	var ici := de(joueur)
	if ici != null:
		ici._evaluer(par, attaque)


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()
	_fenetre = float(Catalogue.reglages_adresse()["coup_evite"]["fenetre_s"])
	_combat.capacite_appliquee.connect(_sur_capacite)


func _sur_capacite(capacite: Dictionary) -> void:
	if capacite.get("effet", "") == "dash":
		_depart = _joueur.global_position
		_depuis = 0.0
		_sort = capacite["id"]
		_compte = false


func _physics_process(delta: float) -> void:
	_depuis += delta


func _juger(touche: Callable, par: Node, attaque: String, a_travers: Callable) -> void:
	if _compte or _depuis > PRESQUE_S or not touche.call(_depart):
		return
	# Encore dans le coup, il n'a rien évité (blessé, ou à l'abri de son bouclier), sauf si
	# l'esquive passe à travers.
	if not touche.call(_joueur.global_position) or a_travers.is_valid() and a_travers.call(_joueur):
		_evaluer(par, attaque)


func _evaluer(par: Node, attaque: String) -> void:
	if _compte or _depuis > PRESQUE_S or not _combat.est_vivant():
		return
	_compte = true
	var de_justesse := _depuis <= _fenetre
	var debug := get_node("/root/Debug")
	debug.noter("combat", "%s : %s de %s, %s parti %.2f s avant" % [
		"évité de justesse" if de_justesse else "évité trop tôt", attaque, debug.id_de(par), _sort, _depuis])
	if de_justesse:
		evite.emit(par, attaque, _sort)
