extends Node3D
## =============================================================================
## circuit.gd — Prendre une charge à un pylône, la poser sur une entrée
## =============================================================================
## Commun aux portes (porte.gd) et au grand assemblage (assemblage.gd). Tout se fait au
## contact, sans touche : le joueur passe près d'un pylône, puis marche sur une entrée.
##
## On voit ce qu'on a posé, et rien d'autre : le circuit ne répond que lorsque toutes les
## entrées sont pleines.
##   juste : il s'ouvre (signal reussie) ;
##   faux  : les entrées se vident, et une décharge s'annonce (signal ratee).

signal reussie
## Le milieu des entrées : l'éclair va frapper là.
signal ratee(point: Vector3)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Pylone := preload("res://scripts/boss_final/foudre/pylone.gd")
const Prise := preload("res://scripts/boss_final/foudre/prise.gd")

var joueurs: Array = []
## joueur -> aimant, tenu par la plateforme.
var aimants := {}
## Vrai : les entrées ne prennent plus rien (porte ouverte, pas encore l'heure).
var fige := false
var ouverte := false

var pylones: Array[Node3D] = []
var prises: Array[Node3D] = []


## Ce que contiennent les entrées, de gauche à droite.
func charges() -> Array:
	return prises.map(func(prise: Node3D) -> int: return prise.valeur)


## Le pylône qui donne [param charge].
func pylone_de(charge: int) -> Node3D:
	for pylone in pylones:
		if pylone.charge == charge:
			return pylone
	return null


func _poser_un_pylone(charge: int, place: Vector3) -> void:
	var pylone := Pylone.new(charge)
	pylone.position = place
	add_child(pylone)
	pylones.append(pylone)


func _poser_une_prise(place: Vector3) -> void:
	var prise := Prise.new()
	prise.position = place
	add_child(prise)
	prise.changee.connect(_sur_changement)
	prises.append(prise)


func _physics_process(_delta: float) -> void:
	if fige:
		return
	for joueur: Node3D in joueurs:
		if not Conduite.vivant(joueur) or not aimants.has(joueur) or aimants[joueur].intouchable():
			continue
		for pylone in pylones:
			if pylone.touche(joueur) and aimants[joueur].prendre(pylone.charge):
				Formes.eclair(self, pylone.global_position + Vector3.UP * pylone.hauteur(), joueur.global_position + Vector3.UP)
		var charge: int = aimants[joueur].charge
		if charge == Formes.RIEN:
			continue
		for prise in prises:
			if prise.sous(joueur) and prise.poser(charge):
				# Elle a changé de place : il n'a plus rien.
				if aimants.has(joueur):
					aimants[joueur].prendre(Formes.RIEN)
				Formes.son(self, "pose", prise.global_position)
				break


## À compléter : vrai si ces charges (0 ou 1), de gauche à droite, l'ouvrent.
func ouvre(_entrees: Array) -> bool:
	return false


## Le milieu des entrées, dans le monde.
func devant_les_entrees() -> Vector3:
	var total := Vector3.ZERO
	for prise in prises:
		total += prise.global_position
	return total / prises.size()


## À compléter : il montre les charges posées.
func _montrer() -> void:
	pass


## À compléter : ce qui se voit quand il s'ouvre.
func _s_ouvrir() -> void:
	pass


func _sur_changement() -> void:
	_montrer()
	if ouverte or charges().has(Formes.RIEN):
		return
	if ouvre(charges()):
		ouverte = true
		fige = true
		Formes.son(self, "juste", global_position)
		_s_ouvrir()
		reussie.emit()
		return
	# On recommence aussitôt : seules les entrées sont vides, la place est à quitter.
	for prise in prises:
		prise.vider()
	_montrer()
	Formes.son(self, "faux", global_position)
	ratee.emit(devant_les_entrees())
