extends "res://scripts/maison.gd"
## etage_de_maison.gd — Un étage au-dessus d'un autre (grande_maison.gd) : une maison dont
## le plancher manque dans la trémie de l'escalier. Le toit, lui, la couvre.

var tremie: Array = []  # cases sans plancher


func redessiner() -> void:
	super()
	for case: Vector2i in tremie:
		var ou := Plan.sol(case)
		if _corps.has(ou):
			_corps[ou].free()
			_corps.erase(ou)
		var trou := Plan.centre(ou)
		for dessin: MultiMeshInstance3D in _dessins.values():
			var paquet := dessin.multimesh
			for i in paquet.instance_count:
				var ici := paquet.get_instance_transform(i).origin
				if Vector2(ici.x - trou.x, ici.z - trou.z).length() < 0.2:
					# Un paquet ne perd pas une copie : on la réduit à rien.
					paquet.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), ici + Vector3.DOWN))
