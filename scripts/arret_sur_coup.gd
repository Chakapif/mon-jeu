extends Node
## =============================================================================
## arret_sur_coup.gd — L'ennemi se fige un instant quand un coup le touche
## =============================================================================
## Un « geste » d'ennemi.gd, comme les contrôles : tant qu'il dure, l'ennemi ne
## décide de rien, puis il reprend exactement là où il en était (un recul de 5 m
## reste de 5 m). Un coup déjà parti ou annoncé n'est jamais retardé : le temps
## pour réagir ne change pas.

const Controles := preload("res://scripts/controles_ennemi.gd")
const NOM := "ArretSurCoup"

var _ennemi: CharacterBody3D
var _reste := 0.0
var _cadence := 1.0
var _retenu := false        # touché à cette image, l'arrêt vient juste après


## Vrai si l'arrêt a pris. Rien sur un boss, un gardien ou un mort.
static func figer(ennemi: Node, secondes: float) -> bool:
	if secondes <= 0.0 or not _possible(ennemi):
		return false
	_sur(ennemi)._figer(secondes)
	return true


## À l'instant du coup, avant même sa réaction : il ne part pas en arrière une image avant
## de se figer.
static func retenir(ennemi: Node) -> void:
	if _possible(ennemi):
		_sur(ennemi)._retenir()


static func _possible(ennemi: Node) -> bool:
	if not "gestes" in ennemi or not ennemi.repoussable() or not ennemi.est_vivant() or ennemi._impact_dans >= 0.0:
		return false
	return not ennemi.gestes.any(func(geste: Node) -> bool: return geste.name != "Controles" and geste.tient())


static func _sur(ennemi: Node) -> Node:
	var arret := ennemi.get_node_or_null(NOM)
	if arret == null:
		arret = (load("res://scripts/arret_sur_coup.gd") as GDScript).new()
		arret.name = NOM
		ennemi.add_child(arret)
	return arret


func _ready() -> void:
	_ennemi = get_parent()
	_ennemi.mort.connect(annuler)


func fige() -> bool:
	return _reste > 0.0


# Devant les contrôles : il part en arrière après l'arrêt, pas pendant. Posés d'abord : au
# premier gros coup, ils se mettraient devant à leur tour.
func _passer_devant() -> void:
	Controles.de(_ennemi)
	_ennemi.gestes.erase(self)
	_ennemi.gestes.push_front(self)


func _retenir() -> void:
	_passer_devant()
	_retenu = true


func _figer(secondes: float) -> void:
	_passer_devant()
	if _reste <= 0.0:
		_cadence = _ennemi.lecteur.speed_scale
		_ennemi.lecteur.speed_scale = 0.0
	_reste = maxf(_reste, secondes)


## Appelé par ennemi.gd au début de chaque image. Vrai : il ne fait rien.
func tenir(delta: float) -> bool:
	if _reste <= 0.0:
		var retenu := _retenu
		_retenu = false
		return retenu
	_retenu = false
	_reste -= delta
	if _reste < 0.0001:
		annuler()
	return true


## Une blessure pendant l'arrêt compte comme une autre.
func tient() -> bool:
	return false


func annuler() -> bool:
	if _ennemi.lecteur.speed_scale == 0.0 and _cadence != 0.0:
		_ennemi.lecteur.speed_scale = _cadence
	_reste = 0.0
	return false
