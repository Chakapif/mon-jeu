extends Node3D
## =============================================================================
## aimant.gd — La charge que porte un joueur : 1, 0, ou rien
## =============================================================================
## Un par joueur. Il la prend au contact d'un pylône et la pose sur une entrée
## (circuit.gd). Une parade réussie la change (la plateforme appelle changer()).
##
## Elle se voit au-dessus de sa tête et à ses pieds : boule pleine pour 1, anneau
## vide pour 0. L'Esprit de la foudre peut aussi tirer le joueur jusqu'à un point,
## en éclair et intouchable : tirer_vers().

signal charge_changee(charge: int)
signal accroche

enum Etat { LIBRE, ATTIRE }

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const AU_DESSUS := 2.6
const AU_SOL := 0.09

var joueur: CharacterBody3D
var charge := Formes.RIEN
var etat := Etat.LIBRE

var _r: Dictionary = Formes.reglages()["aimant"]
var _depart := Vector3.ZERO
var _arrivee := Vector3.ZERO
var _part := 0.0
var _duree := 1.0
var _signes: Array[MeshInstance3D] = []
var _lampe: OmniLight3D


func _init(le_joueur: CharacterBody3D = null) -> void:
	joueur = le_joueur
	top_level = true
	process_physics_priority = 10  # après player.gd


func _ready() -> void:
	var haut := Formes.symbole(charge, 0.34, true)
	haut.position.y = AU_DESSUS
	var bas := Formes.symbole(charge, 0.85)
	bas.rotation.x = -PI / 2.0
	bas.position.y = AU_SOL
	for signe: MeshInstance3D in [haut, bas]:
		add_child(signe)
		_signes.append(signe)
	_lampe = OmniLight3D.new()
	_lampe.omni_range = 5.0
	_lampe.light_energy = 1.5
	_lampe.position.y = 1.2
	add_child(_lampe)
	_montrer()


func _exit_tree() -> void:
	lacher()


## Prend cette charge, à la place de celle qu'il portait. Faux si c'est la même.
func prendre(nouvelle: int) -> bool:
	if nouvelle == charge:
		return false
	charge = nouvelle
	_montrer()
	if charge != Formes.RIEN and is_inside_tree():
		Formes.son(self, "change", joueur.global_position)
	charge_changee.emit(charge)
	return true


## L'autre charge ; sans charge, rien ne change.
func changer() -> void:
	prendre(Formes.contraire(charge))


## En éclair, rien ne le touche.
func intouchable() -> bool:
	return etat == Etat.ATTIRE


## Tire le joueur en éclair jusqu'à [param point] (du monde).
func tirer_vers(point: Vector3) -> bool:
	if etat != Etat.LIBRE or not Conduite.prendre(joueur):
		return false
	etat = Etat.ATTIRE
	_depart = joueur.global_position
	_arrivee = point
	_part = 0.0
	_duree = maxf(_depart.distance_to(_arrivee) / float(_r["vitesse_ms"]), 0.05)
	Formes.eclair(self, _depart + Vector3.UP, _arrivee + Vector3.UP)
	Formes.son(self, "attire", _depart)
	return true


## Rend la main au joueur, où qu'il soit.
func lacher() -> void:
	if etat == Etat.LIBRE:
		return
	etat = Etat.LIBRE
	Conduite.rendre(joueur)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(joueur):
		return
	if etat == Etat.ATTIRE:
		if Conduite.vivant(joueur):
			_glisser(delta)
		else:
			lacher()
	global_position = joueur.global_position


# Un arc un peu bombé.
func _glisser(delta: float) -> void:
	_part = minf(_part + delta / _duree, 1.0)
	joueur.global_position = _depart.lerp(_arrivee, _part) \
		+ Vector3.UP * sin(_part * PI) * float(_r["fleche_m"])
	if _part >= 1.0:
		lacher()
		accroche.emit()


func _montrer() -> void:
	if _lampe == null:
		return
	for signe in _signes:
		Formes.regler_symbole(signe, charge)
	_lampe.visible = charge != Formes.RIEN
	_lampe.light_color = Formes.teinte(charge)
