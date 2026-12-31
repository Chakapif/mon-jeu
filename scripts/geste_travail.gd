extends RefCounted
## =============================================================================
## geste_travail.gd — Un travail qui se fait tout seul : tant de coups, tant de secondes
## =============================================================================
## Rien à viser ni à saisir au bon moment : commencé, il va au bout, sauf si le héros bouge
## ou est touché. Ni affichage ni touche ici : un panneau le dessine, le métier s'en sert.
## Réglages : data/metiers.json, « travail » de chaque métier.

const FRAPPE := 0.45  # part de chaque coup où l'outil part ; après, il a le temps de toucher

## L'outil se lève pour un nouveau coup, puis tombe. [param numero] : à partir de 0.
signal leve(numero: int)
signal frappe(numero: int)

var coups := 1
var duree := 1.0
## Coups déjà portés.
var faits := 0

var _temps := 0.0
var _leves := 0


func _init(reglages: Dictionary) -> void:
	coups = int(reglages["coups"])
	duree = float(reglages["duree_s"])


func avancer(delta: float) -> void:
	_temps = minf(_temps + delta, duree)
	var ou := part() * coups
	while _leves < coups and ou >= _leves:
		_leves += 1
		leve.emit(_leves - 1)
	while faits < coups and ou >= faits + FRAPPE:
		faits += 1
		frappe.emit(faits - 1)


func fini() -> bool:
	return _temps >= duree


## Ce qui est fait du travail entier, de 0 à 1.
func part() -> float:
	return _temps / duree


## Où en est le coup en cours, de 0 à 1.
func part_du_coup() -> float:
	return 1.0 if fini() else fposmod(part() * coups, 1.0)


## De 0 (noir) à 1 (blanc) : le fer chauffe jusqu'au coup, puis perd un peu.
func chaleur() -> float:
	var ou := part_du_coup()
	return lerpf(0.35, 0.74, ou / FRAPPE) if ou < FRAPPE else lerpf(0.74, 0.35, (ou - FRAPPE) / (1.0 - FRAPPE))
