extends "res://outils/pilote_alpha.gd"
## essai_toit.gd — Sonde : le plan du toit du donjon, hauteur du sol et place pour le héros, tous les 50 cm,
## dans le repère du donjon. Ne joue rien. ESSAI CIBLÉ, NE PROUVE PAS UNE QUÊTE.


func _jouer_l_histoire() -> void:
	await _attendre(1.0)
	var choses = _choses()
	var donjon: Node3D = choses._batiment_pres_de(Vector3(105.0, 13.0, 3.0))
	var b: Node3D = donjon._batiment
	var espace := _joueur.get_world_3d().direct_space_state
	var souffle: Node3D = donjon.find_child("Tremplin", true, false)
	print("TOIT | souffle, repère du donjon : %s" % b.to_local(souffle.global_position).snappedf(0.01))
	var forme := CapsuleShape3D.new()
	forme.radius = 0.4
	forme.height = 1.7
	for zi in range(-13, 14):
		var ligne := "TOIT | z %5.1f |" % (zi * 0.5)
		for xi in range(-13, 14):
			var haut := b.to_global(Vector3(xi * 0.5, 16.5, zi * 0.5))
			var sol := espace.intersect_ray(PhysicsRayQueryParameters3D.create(haut, haut + Vector3.DOWN * 9.0, _joueur.collision_mask, [_joueur.get_rid()]))
			if sol.is_empty():
				ligne += "  .  "
				continue
			var y: float = sol["position"].y
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = forme
			q.transform = Transform3D(Basis(), Vector3(haut.x, y + 1.25, haut.z))
			q.collision_mask = _joueur.collision_mask
			q.exclude = [_joueur.get_rid()]
			ligne += "%4.1f%s" % [y, " " if espace.intersect_shape(q, 1).is_empty() else "x"]
		print(ligne)
	quit(0)
