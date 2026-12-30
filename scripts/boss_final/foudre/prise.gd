extends Node3D
## =============================================================================
## prise.gd — Une entrée au sol : le joueur y pose la charge qu'il porte
## =============================================================================
## Vide, c'est un socle sombre. Pleine, le signe de la charge flotte au-dessus, et le fil
## qui en part prend sa couleur : cela ne dit pas si elle est bonne.

signal changee

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")

var valeur := Formes.RIEN

var _r: Dictionary = Formes.reglages()["prises"]
var _signe: MeshInstance3D
var _rond: MeshInstance3D


func _ready() -> void:
	var rayon := float(_r["rayon_m"])
	add_child(Formes.modele("Socle", Formes.pierre(Formes.couleur("case"))))
	_rond = Formes.sillon([Formes.rond(rayon - 0.24)], 0.13, Formes.couleur("case"))
	_rond.position.y = 0.1
	add_child(_rond)
	_signe = Formes.symbole(valeur, 0.55, true)
	_signe.position.y = 1.5
	add_child(_signe)
	_montrer()


func sous(joueur: Node3D) -> bool:
	return Formes.a_plat(joueur.global_position, global_position) <= float(_r["rayon_m"]) \
		and absf(joueur.global_position.y - global_position.y) < 1.2


## Faux si elle contenait déjà cette charge.
func poser(charge: int) -> bool:
	if charge == valeur:
		return false
	valeur = charge
	_montrer()
	changee.emit()
	return true


## Sans rien signaler : c'est la porte qui décide de tout vider.
func vider() -> void:
	valeur = Formes.RIEN
	_montrer()


func _montrer() -> void:
	if _signe == null:
		return
	Formes.regler_symbole(_signe, valeur)
	Formes.charger(_rond, valeur, 0.4)
