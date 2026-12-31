extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## en_chemin_du_retour.gd — Quête 15, « sorcier » : le voir passer sur la route, sans pouvoir le suivre
## =============================================================================
## Le lieu est celui du jeu (lieux/retour_du_sorcier.gd) : tant que l'histoire dure, son portail se
## referme derrière lui. Sous « en_chemin », dans 15_celle_qui_attendait.json :
##   "reveille": id   le lieu vivant ; il dort : le héros à moins de « reveille_m » de lui, il vient
##                    (passer_a(« signe »)), autant de fois qu'il le faut ;
##   "voit_m"         faite quand il est reparti et que le héros était là pour le voir.

const DORT := ["bientot", "absent", "ferme"]
const PASSE := ["vient", "ouvre", "s_en_va"]

var _vu := false


func _suivre() -> void:
	var nom := str(_regle["reveille"])
	var vivant := lieu_vivant(nom)
	if vivant == null:
		return
	var loin := distance_a(vivant.global_position)
	var pres := loin <= float(_regle.get("voit_m", 45.0))
	if str(vivant.etape) in PASSE:
		_vu = pres
	elif _vu and pres:
		finir("%s, vu passer à %.0f m" % [nom, loin])
	elif str(vivant.etape) in DORT and loin <= float(_regle.get("reveille_m", 80.0)):
		_vu = false
		noter("étape %s : le héros approche, %s s'éveille (il était « %s »)" % [id_etape, nom, vivant.etape])
		vivant.passer_a("signe")
