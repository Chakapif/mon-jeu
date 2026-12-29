extends RefCounted
## =============================================================================
## effets_fin.gd — Ce qu'on voit quand les cinq esprits font exploser le Sorcier
## =============================================================================
## Des dessins seulement, aucune règle : pour les refaire, changer ce seul fichier.
## mort_du_sorcier.gd dit quand les montrer, et combien de temps.

const Dalle := preload("res://scripts/boss_final/ossature/dalle_neant.gd")
const ECLATS := 40


## Le rayon d'un esprit : il part de lui et atteint le Sorcier en [param duree] secondes.
static func rayon(parent: Node3D, depart: Vector3, arrivee: Vector3, couleur: Color, duree: float) -> void:
	var trait_de_lumiere := Node3D.new()
	parent.add_child(trait_de_lumiere)
	var vers := arrivee - depart
	trait_de_lumiere.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, vers.normalized())), depart)
	for couche: Array in [[0.14, Color.WHITE.lerp(couleur, 0.4), 1.0], [0.4, couleur, 0.4]]:  # le cœur, puis le halo
		var tube := CylinderMesh.new()
		tube.top_radius = couche[0]
		tube.bottom_radius = couche[0]
		tube.height = vers.length()
		tube.material = Dalle._lueur(couche[1], couche[2])
		Dalle._maille(trait_de_lumiere, tube, Vector3.UP * vers.length() / 2.0)
	trait_de_lumiere.scale.y = 0.01
	trait_de_lumiere.create_tween().tween_property(trait_de_lumiere, "scale:y", 1.0, duree)
	var tremble := trait_de_lumiere.create_tween().set_loops()
	for epaisseur: float in [1.5, 0.8]:
		tremble.tween_property(trait_de_lumiere, "scale:x", epaisseur, 0.07)
		tremble.parallel().tween_property(trait_de_lumiere, "scale:z", epaisseur, 0.07)


## La lumière qui sort de lui : la faire grandir avec [method grandir].
static func lumiere(parent: Node3D, centre: Vector3) -> Node3D:
	var coeur := Node3D.new()
	parent.add_child(coeur)
	coeur.global_position = centre
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	boule.material = Dalle._lueur(Color.WHITE, 0.55)
	Dalle._maille(coeur, boule, Vector3.ZERO).name = "Boule"
	var lampe := OmniLight3D.new()
	lampe.name = "Lampe"
	lampe.omni_range = 60.0
	coeur.add_child(lampe)
	grandir(coeur, 0.0, 1.0)
	return coeur


## [param avance] de 0 à 1, sur un corps de [param taille] mètres.
static func grandir(coeur: Node3D, avance: float, taille: float) -> void:
	(coeur.get_node("Boule") as Node3D).scale = Vector3.ONE * maxf(avance * avance * taille * 0.6, 0.01)
	(coeur.get_node("Lampe") as OmniLight3D).light_energy = 12.0 * avance


## Il éclate : une boule blanche, des morceaux noirs et une onde qui balaie tout jusqu'à
## [param portee] mètres. Blanc et sans danger : l'explosion qui tue, elle, est rouge.
static func eclat(parent: Node3D, centre: Vector3, taille: float, portee: float, couleurs: Array, duree: float) -> void:
	var racine := Node3D.new()
	parent.add_child(racine)
	racine.global_position = centre
	var vie := racine.create_tween().set_parallel()
	var boule := SphereMesh.new()
	boule.radius = 1.0
	boule.height = 2.0
	var blanc := Dalle._lueur(Color.WHITE, 0.95)
	boule.material = blanc
	var flash := Dalle._maille(racine, boule, Vector3.ZERO)
	vie.tween_property(flash, "scale", Vector3.ONE * taille * 1.6, duree * 0.25).from(Vector3.ONE * taille * 0.4) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	vie.tween_property(blanc, "albedo_color:a", 0.0, duree * 0.5).set_delay(duree * 0.2)
	for i in couleurs.size():  # une onde par esprit, l'une derrière l'autre
		var tore := TorusMesh.new()
		tore.inner_radius = 0.93
		tore.outer_radius = 1.0
		var teinte := Dalle._lueur(couleurs[i], 0.8)
		tore.material = teinte
		var onde := Dalle._maille(racine, tore, Vector3.ZERO)
		var retard := duree * 0.06 * i
		onde.scale = Vector3.ONE * 0.01
		vie.tween_property(onde, "scale", Vector3(portee, 6.0, portee), duree - retard).set_delay(retard)
		vie.tween_property(teinte, "albedo_color:a", 0.0, duree * 0.4).set_delay(duree * 0.6)
	var morceau := BoxMesh.new()
	morceau.size = Vector3.ONE * taille * 0.09
	morceau.material = Dalle._lueur(Color(0.03, 0.0, 0.06), 1.0)
	for i in ECLATS:
		var bout := Dalle._maille(racine, morceau, Vector3.ZERO)
		var vers := Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)).normalized()
		bout.scale = Vector3(randf_range(0.4, 1.6), randf_range(0.4, 2.2), randf_range(0.4, 1.6))
		vie.tween_property(bout, "position", vers * randf_range(0.5, 1.0) * portee, duree) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		vie.tween_property(bout, "rotation", Vector3(randf(), randf(), randf()) * 12.0, duree)
