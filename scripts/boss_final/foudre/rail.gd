extends Node3D
## =============================================================================
## rail.gd — Conduire sur un rail de foudre (version courte des courants)
## =============================================================================
## On y entre en marchant dessus : il emporte le joueur, qui ne dirige que d'un
## côté à l'autre, pour passer à côté des éclairs du ciel. Fermé, il est caché et
## ne prend personne. À partager plus tard avec les courants du Kraken.

signal parti(joueur: Node3D)
signal au_bout(joueur: Node3D)

const Formes := preload("res://scripts/boss_final/foudre/formes.gd")
const Conduite := preload("res://scripts/boss_final/foudre/conduite.gd")
const TOLERANCE := 0.35  # largeur du joueur

var ouvert := false:
	set(valeur):
		ouvert = valeur
		visible = valeur
var courbe := Curve3D.new()  # en coordonnées de l'arène, comme ce nœud

var _r: Dictionary = Formes.reglages()["phase_circuit"]["rail"]
var _voyageurs := {}  # joueur -> {"metres", "cote"}


func _ready() -> void:
	var places: Array = _r["points_m"]
	var points: Array[Vector3] = []
	for place: Array in places:
		points.append(Vector3(place[0], place[2], place[1]))
	for i in points.size():
		var avant := points[maxi(i - 1, 0)]
		var apres := points[mini(i + 1, points.size() - 1)]
		var tangente := (apres - avant) / 6.0
		courbe.add_point(points[i], -tangente, tangente)
	_dessiner()
	ouvert = false


func depart() -> Vector3:
	return to_global(courbe.sample_baked(0.0))


func fin() -> Vector3:
	return to_global(courbe.sample_baked(courbe.get_baked_length()))


func porte(joueur: Node3D) -> bool:
	return _voyageurs.has(joueur)


func part(joueur: Node3D) -> float:
	return _voyageurs[joueur]["metres"] / courbe.get_baked_length() if porte(joueur) else 0.0


func cote(joueur: Node3D) -> float:
	return _voyageurs[joueur]["cote"] if porte(joueur) else 0.0


## Où sera [param joueur] dans [param secondes], s'il ne change pas de côté : le
## repère du rail à cet endroit (X à droite) et son côté. {} : il sera arrivé.
func prevoir(joueur: Node3D, secondes: float) -> Dictionary:
	if not porte(joueur):
		return {}
	var metres: float = _voyageurs[joueur]["metres"] + float(_r["vitesse_ms"]) * secondes
	if metres >= courbe.get_baked_length():
		return {}
	return {"repere": _repere(metres), "cote": cote(joueur)}


func monter(joueur: CharacterBody3D) -> bool:
	if not ouvert or porte(joueur) or not Conduite.prendre(joueur):
		return false
	_voyageurs[joueur] = {"metres": 0.0, "cote": 0.0}
	Formes.son(self, "attire", joueur.global_position)
	parti.emit(joueur)
	return true


func descendre(joueur: CharacterBody3D, elan := Vector3.ZERO) -> void:
	if _voyageurs.erase(joueur):
		Conduite.rendre(joueur, elan)


func _exit_tree() -> void:
	for joueur in _voyageurs.keys():
		descendre(joueur)


func _physics_process(delta: float) -> void:
	for joueur in _voyageurs.keys():
		if not is_instance_valid(joueur):
			_voyageurs.erase(joueur)
		elif not Conduite.vivant(joueur):
			descendre(joueur)
		else:
			_porter(joueur, _voyageurs[joueur], delta)


func _porter(joueur: CharacterBody3D, voyage: Dictionary, delta: float) -> void:
	var vitesse := float(_r["vitesse_ms"])
	voyage["metres"] = minf(voyage["metres"] + vitesse * delta, courbe.get_baked_length())
	var ici := _repere(voyage["metres"])
	var devant := -ici.basis.z
	var droite := ici.basis.x
	# Les pas de côté, et A / D qui d'habitude tournent le héros.
	var pousse: float = joueur.direction_demandee().dot(droite) \
		+ Input.get_axis("pivoter_gauche", "pivoter_droite")
	var limite := float(_r["demi_largeur_m"]) - TOLERANCE
	voyage["cote"] = clampf(voyage["cote"] + clampf(pousse, -1.0, 1.0) * float(_r["cote_ms"]) * delta, -limite, limite)
	joueur.global_position = ici.origin + droite * voyage["cote"] + Vector3.UP * 0.1
	joueur.velocity = devant * vitesse
	joueur.en_deplacement = true  # la caméra revient derrière lui
	joueur.cap = lerp_angle(joueur.cap, atan2(devant.x, devant.z), minf(delta * 6.0, 1.0))
	joueur.knight.rotation.y = joueur.cap + joueur.decalage_orientation
	if voyage["metres"] >= courbe.get_baked_length():
		descendre(joueur, devant * joueur.vitesse)
		au_bout.emit(joueur)


# Le repère du rail à tant de mètres : -Z devant, X à droite, dans le monde.
func _repere(metres: float) -> Transform3D:
	var long := courbe.get_baked_length()
	var ici := to_global(courbe.sample_baked(metres))
	var a := to_global(courbe.sample_baked(maxf(metres - 0.5, 0.0)))
	var b := to_global(courbe.sample_baked(minf(metres + 0.5, long)))
	return Transform3D(Basis.looking_at(b - a, Vector3.UP), ici)


func _dessiner() -> void:
	var demi := float(_r["demi_largeur_m"])
	for bande: Array in [[0.0, demi, 0.18], [-demi, 0.12, 0.95], [demi, 0.12, 0.95]]:
		var dessin := ImmediateMesh.new()
		var points := PackedVector3Array()
		for i in 61:
			var ici := _repere(courbe.get_baked_length() * i / 60.0)
			points.append(ici.origin + ici.basis.x * float(bande[0]))
		Formes.ruban(dessin, points, bande[1])
		var voie := Formes.maille(dessin, Formes.lumineuse(Color(Formes.couleur("case"), bande[2])))
		voie.top_level = true
		add_child(voie)
