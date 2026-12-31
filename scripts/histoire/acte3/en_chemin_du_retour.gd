extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## en_chemin_du_retour.gd — Quête 15, « sorcier » : le voir revenir sur la route et ouvrir sa porte
## =============================================================================
## Le lieu est celui du jeu (lieux/retour_du_sorcier.gd), son déroulement ne change pas. Sous
## « en_chemin », dans 15_celle_qui_attendait.json :
##   "reveille": id   le lieu vivant ; il dort, ou s'est refermé : le héros à moins de « reveille_m »
##                    de lui, il revient (passer_a(« signe »)), autant de fois qu'il le faut ;
##   "voit_m"         faite quand sa porte est ouverte et que le héros est là pour la voir. Ouverte
##                    au loin, elle ne compte pas.

const DORT := ["bientot", "absent", "ferme"]


func _suivre() -> void:
	var nom := str(_regle["reveille"])
	var vivant := lieu_vivant(nom)
	if vivant == null:
		return
	var loin := distance_a(vivant.global_position)
	if str(vivant.etape) == "ouvert" and loin <= float(_regle.get("voit_m", 45.0)):
		finir("%s, sa porte ouverte vue à %.0f m" % [nom, loin])
	elif str(vivant.etape) in DORT and loin <= float(_regle.get("reveille_m", 80.0)):
		noter("étape %s : le héros approche, %s s'éveille (il était « %s »)" % [id_etape, nom, vivant.etape])
		vivant.passer_a("signe")
