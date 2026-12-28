extends Node3D
## =============================================================================
## pylone.gd — Un pylône chargé : le toucher donne sa charge
## =============================================================================
## Positif : une boule pleine, il donne 1. Négatif : un anneau vide, il donne 0.
## Deux par porte, un de chaque ; le labyrinthe en a d'autres, plus petits.

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")

var charge := Formes.UN

var _r: Dictionary = Formes.reglages()["pylones"]
var _petit := false
var _signe: MeshInstance3D
var _temps := 0.0


func _init(la_charge := Formes.UN, petit := false) -> void:
	charge = la_charge
	_petit = petit
	_temps = 0.8 * la_charge  # deux voisins ne flottent pas ensemble


func _ready() -> void:
	var haut := hauteur()
	var teinte := Formes.teinte(charge)
	var rayon := 0.16 if _petit else 0.34
	if not _petit:
		# On bute contre le grand ; le petit, au milieu d'un couloir, laisse passer.
		var forme := CylinderShape3D.new()
		forme.radius = 0.45
		forme.height = haut
		var tronc := Formes.corps(forme, Formes.Calques.ARBRES)
		tronc.position.y = haut / 2.0
		add_child(tronc)
	var mat := Formes.cylindre(rayon * 0.55, rayon * 1.3, haut, Formes.metal(), 6)
	mat.position.y = haut / 2.0
	add_child(mat)
	# Des bagues qui portent sa couleur jusqu'en bas.
	for i in 3:
		var bague := Formes.anneau(rayon * (1.55 - 0.22 * i), 0.06, Formes.lumineuse(teinte))
		bague.position.y = haut * (0.25 + 0.25 * i)
		add_child(bague)
	# Au sol, jusqu'où il donne.
	var rond := Formes.anneau(float(_r["prise_m"]), 0.07, Formes.lumineuse(Color(teinte, 0.8)))
	rond.position.y = 0.05
	add_child(rond)
	_signe = Formes.symbole(charge, 0.42 if _petit else 0.62, true)
	add_child(_signe)
	var lampe := OmniLight3D.new()
	lampe.light_color = teinte
	lampe.omni_range = 4.0 if _petit else 8.0
	lampe.position.y = haut
	add_child(lampe)
	_flotter(0.0)


func hauteur() -> float:
	return float(_r["petit_m" if _petit else "hauteur_m"])


## Vrai si [param joueur] est assez près pour prendre sa charge.
func touche(joueur: Node3D) -> bool:
	return Formes.a_plat(joueur.global_position, global_position) <= float(_r["prise_m"]) \
		and absf(joueur.global_position.y - global_position.y) < 2.5


func _process(delta: float) -> void:
	_flotter(delta)


func _flotter(delta: float) -> void:
	_temps += delta
	_signe.position.y = hauteur() + (0.6 if _petit else 0.95) + sin(_temps * 2.0) * 0.1
