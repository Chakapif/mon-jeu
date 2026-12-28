extends Node3D
## =============================================================================
## prise.gd — Une entrée au sol : le joueur y pose la charge qu'il porte
## =============================================================================
## Vide, c'est un socle sombre. Pleine, le signe de la charge flotte au-dessus, et le
## fil qui en part s'allume si c'est un 1.

signal changee

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")

var valeur := Formes.RIEN

var _r: Dictionary = Formes.reglages()["prises"]
var _signe: MeshInstance3D
var _rond: StandardMaterial3D


func _ready() -> void:
	var rayon := float(_r["rayon_m"])
	var socle := Formes.cylindre(rayon, rayon * 1.12, 0.12, Formes.metal(0.09))
	socle.position.y = 0.04
	add_child(socle)
	_rond = Formes.lumineuse(Color(Formes.couleur("case"), 0.55))
	var bord := Formes.anneau(rayon, 0.12, _rond)
	bord.position.y = 0.11
	add_child(bord)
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
	var teinte := Formes.teinte(valeur)
	_rond.albedo_color = Color(teinte, 0.55 if valeur == Formes.RIEN else 1.0)
