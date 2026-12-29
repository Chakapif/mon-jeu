extends RefCounted
## =============================================================================
## roues_et_bielles.gd — Les roues d'une voiture tournent, ses bielles suivent
## =============================================================================
## Commun à tous les trains (train.gd). Aucun réglage par train : le modèle dit tout,
## par le nom de ses pièces et par leur point zéro. G : à gauche, D : à droite.
##   Roue*              tourne sur son axe. Son rayon est la moitié de sa hauteur.
##   Bielle_1_G         la bielle motrice ; son point zéro est sur le maneton de la roue.
##   Crosse_1_G         ce qu'elle pousse (crosse et tige du piston) ; son point zéro est
##                      l'autre bout de la bielle. Elle glisse droit, dans le sens du train.
##   Accouplement*_G    relie les roues motrices : garde sa direction, et tourne en rond
##                      avec le maneton de la bielle 1 du même côté.
## Une deuxième bielle (Bielle_2_G et Crosse_2_G : la distribution) marche pareil. Une
## voiture sans bielles n'a que des roues. Tout se calcule depuis la distance parcourue :
## rien ne glisse et rien ne se décale avec le temps.
##
## Godot n'a rien pour cela : une animation toute faite ne suivrait pas la vitesse exacte
## du train, et ses contraintes physiques (HingeJoint3D) coûteraient cher pour un décor.

var _roues: Array[Dictionary] = []  # {noeud, parent, repos, centre, rayon}
var _bielles: Array[Dictionary] = []
var _accouplements: Array[Dictionary] = []
var _avant := Vector3.FORWARD  # l'avant de la voiture, dans le repère du modèle
var _axe := Vector3.LEFT       # l'essieu : en tournant autour, le haut de la roue va vers l'avant


## [param modele] : déjà tourné, l'avant de la voiture vers le -Z de son parent.
## [param noms] : le nom des roues, pour un modèle qui ne suit pas la règle ci-dessus.
func _init(modele: Node3D, noms := "Roue*") -> void:
	_avant = (modele.transform.basis.inverse() * Vector3.FORWARD).normalized()
	_axe = Vector3.UP.cross(_avant)
	for piece: MeshInstance3D in modele.find_children(noms, "MeshInstance3D", true, false):
		var roue := _piece(piece, modele)
		var ici: AABB = roue["repos"] * piece.get_aabb()  # son point zéro n'est pas toujours son axe
		roue["centre"] = ici.get_center()
		roue["rayon"] = ici.size.y / 2.0
		_roues.append(roue)
	for noeud: Node3D in modele.find_children("Bielle_*", "Node3D", true, false):
		_ajouter_une_bielle(noeud, modele)
	for noeud: Node3D in modele.find_children("Accouplement*", "Node3D", true, false):
		var cote := String(noeud.name).right(2)
		for bielle in _bielles:
			if bielle["nom"] == "Bielle_1" + cote:
				var accouplement := _piece(noeud, modele)
				accouplement["bielle"] = bielle
				_accouplements.append(accouplement)


func _ajouter_une_bielle(noeud: Node3D, modele: Node3D) -> void:
	var crosse := modele.find_child(String(noeud.name).replace("Bielle", "Crosse"), true, false) as Node3D
	if crosse == null or _roues.is_empty():
		push_warning("roues_et_bielles.gd : « %s » n'a pas sa crosse ou sa roue, elle ne bougera pas" % noeud.name)
		return
	var bielle := _piece(noeud, modele)
	var maneton: Vector3 = bielle["repos"].origin
	var proche: Dictionary = _roues[0]  # la roue qui porte ce maneton : celle dont l'axe est le plus près
	for roue in _roues:
		if roue["centre"].distance_to(maneton) < proche["centre"].distance_to(maneton):
			proche = roue
	bielle["nom"] = String(noeud.name)
	bielle["roue"] = proche
	bielle["manivelle"] = _a_plat(maneton - proche["centre"])
	bielle["crosse"] = _piece(crosse, modele)
	bielle["bras"] = _a_plat(bielle["crosse"]["repos"].origin - maneton)
	_bielles.append(bielle)


func _piece(noeud: Node3D, modele: Node3D) -> Dictionary:
	var parent := Transform3D.IDENTITY
	var au_dessus := noeud.get_parent()
	while au_dessus != modele:
		if au_dessus is Node3D:
			parent = (au_dessus as Node3D).transform * parent
		au_dessus = au_dessus.get_parent()
	return {"noeud": noeud, "parent": parent, "repos": parent * noeud.transform}


# Sans ce qui dépasse le long de l'essieu : tout se joue dans le plan de la roue.
func _a_plat(v: Vector3) -> Vector3:
	return v - _axe * v.dot(_axe)


func est_vide() -> bool:
	return _roues.is_empty()


func resume() -> String:
	return "%d roues, %d bielles" % [_roues.size(), _bielles.size()]


## Met chaque pièce à sa place quand la voiture a fait [param metres] vers l'avant depuis
## la pose du modèle (en unités du modèle : la distance divisée par son échelle).
func placer(metres: float) -> void:
	for roue in _roues:
		_poser(roue, _autour(roue["centre"], Basis(_axe, metres / float(roue["rayon"]))))
	for bielle in _bielles:
		var manivelle: Vector3 = bielle["manivelle"]
		var pas := Basis(_axe, metres / float(bielle["roue"]["rayon"])) * manivelle - manivelle  # le chemin du maneton
		bielle["pas"] = pas
		# La crosse glisse de t vers l'avant : la bielle garde sa longueur.
		var bras: Vector3 = bielle["bras"]
		var reste := bras - pas
		var long := reste.dot(_avant)
		var t := -long + signf(bras.dot(_avant)) * sqrt(maxf(long * long - reste.length_squared() + bras.length_squared(), 0.0))
		var penche := Basis(_axe, bras.signed_angle_to(reste + _avant * t, _axe))
		_poser(bielle, Transform3D(Basis.IDENTITY, pas) * _autour(bielle["repos"].origin, penche))
		_poser(bielle["crosse"], Transform3D(Basis.IDENTITY, _avant * t))
	for accouplement in _accouplements:
		_poser(accouplement, Transform3D(Basis.IDENTITY, accouplement["bielle"]["pas"]))


static func _autour(point: Vector3, tour: Basis) -> Transform3D:
	return Transform3D(tour, point - tour * point)


static func _poser(piece: Dictionary, mouvement: Transform3D) -> void:
	piece["noeud"].transform = piece["parent"].affine_inverse() * mouvement * piece["repos"]
