extends "res://outils/pilote_alpha.gd"
## essai_crete.gd — Sonde : le chemin à pied entre le nord et la cour, son relief, et ce que coûtent les
## détours. Ne joue rien, ne bouge pas le héros. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	print("ESSAI CIBLÉ | sonde des chemins | NE PROUVE PAS UNE QUÊTE")
	for i in 900:
		await physics_frame
	var la := _place_sure()
	for de: Vector3 in [Vector3(-67.0, 1.0, -345.0), Vector3(105.0, 0.0, -365.0), Vector3(-72.0, 0.0, -198.0)]:
		for nav: Node in get_nodes_in_group("navigations_ennemis"):
			if nav.name != "NavigationEnnemis":
				continue
			var route: PackedVector3Array = nav.chemin(de, la)
			var dits: PackedStringArray = []
			for point in route:
				var sol := _hauteur_de_la_terre(point)
				dits.append("%s sol %s" % [_arrondi(point), "?" if sol == Vector3.INF else "%.0f" % sol.y])
			print("SONDE | de %s à %s | %d points : %s" % [_arrondi(de), _arrondi(la), route.size(), " ; ".join(dits).left(1500)])
			print("SONDE | prix direct : %s" % [_prix_du_chemin(de, la)])
			var axe := Vector3(la.x - de.x, 0.0, la.z - de.z)
			var travers := axe.normalized().rotated(Vector3.UP, PI / 2.0)
			for part: float in [0.3, 0.5, 0.7]:
				for ecart: float in [-60.0, 60.0, -120.0, 120.0, -180.0, 180.0]:
					var ou := _hauteur_de_la_terre(de + axe * part + travers * ecart)
					if ou == Vector3.INF:
						print("SONDE | %.1f %+d : pas de terre en %s" % [part, ecart, _arrondi(de + axe * part + travers * ecart)])
					else:
						print("SONDE | %.1f %+d par %s : %s puis %s" % [part, ecart, _arrondi(ou), _prix_du_chemin(de, ou), _prix_du_chemin(ou, la)])
	quit(0)
