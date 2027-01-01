extends Node3D
## =============================================================================
## allie_d_essai.gd — Un allié qui ne fait rien : il se laisse viser et il attire
## =============================================================================
## Réservé aux essais (test_cibles_des_ennemis.gd, outils/mesurer_cibles.gd) : aucune carte ne
## le pose. Il montre aussi le moins qu'un allié doit faire pour se déclarer.
##     var allie := AllieDEssai.poser(carte, Vector3(7, 0, 8), {"solidite": 50.0})
##     allie.moi.attirer("essai")

const AllieVise := preload("res://scripts/allie_vise.gd")
const POINTS := 1000

var moi: Node   ## allie_vise.gd


static func poser(carte: Node, ou: Vector3, a_lui := {}) -> Node3D:
	var allie: Node3D = (load("res://scripts/allie_d_essai.gd") as GDScript).new()
	allie.name = "AllieDEssai"
	carte.add_child(allie)
	allie.global_position = ou
	allie.moi = AllieVise.declarer(allie, "l'allié d'essai", POINTS, a_lui)
	return allie


func perdu() -> int:
	return moi.vie.pv_max - moi.vie.pv
