extends Node3D
## =============================================================================
## circuit.gd — Prendre une charge à un pylône, la poser sur une entrée
## =============================================================================
## Commun aux portes (porte.gd) et au grand assemblage (assemblage.gd). Tout se fait au
## contact, sans touche : le joueur passe près d'un pylône, puis marche sur une entrée.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const Pylone := preload("res://scripts/boss_final/foudre/pylone.gd")
const Prise := preload("res://scripts/boss_final/foudre/prise.gd")

var joueurs: Array = []
## joueur -> aimant, tenu par la plateforme.
var aimants := {}
## Vrai : les entrées ne prennent plus rien (porte ouverte, pas encore l'heure).
var fige := false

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


func _poser_une_prise(place: Vector3, valeur := Formes.RIEN) -> void:
	var prise := Prise.new()
	prise.position = place
	prise.valeur = valeur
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


## Une entrée vient de changer : à compléter.
func _sur_changement() -> void:
	pass
