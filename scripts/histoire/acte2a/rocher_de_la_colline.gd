extends "res://scripts/histoire/en_chemin.gd"
## =============================================================================
## rocher_de_la_colline.gd — Quête 9 : le rocher est toujours en haut, à pousser
## =============================================================================
## Le rocher est celui du jeu (rochers_roulants.gd). Déjà parti avant l'étape : il est remis en haut, le
## héros loin de lui (« revient_loin_m »), sans attendre son retour habituel.

func _suivre() -> void:
	var rocher := _le_rocher()
	if rocher == null:
		return
	if not rocher.a_sa_place() and not rocher.roule:
		var loin := float(_regle.get("revient_loin_m", 15.0))
		if distance_a(rocher.maison()) > loin and distance_a(rocher.global_position) > loin:
			rocher.revenir()
			noter("étape %s : le rocher était parti, il est remis en haut" % id_etape)
	montrer(rocher.global_position)


func _le_rocher() -> Node3D:
	var ici := vecteur(etape["lieu"])
	var choisi: Node3D = null
	var systeme := get_tree().get_first_node_in_group("systeme_rochers_roulants")
	for rocher: Node3D in systeme.rochers if systeme != null else []:
		if choisi == null or rocher.maison().distance_to(ici) < choisi.maison().distance_to(ici):
			choisi = rocher
	return choisi
