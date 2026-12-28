extends RefCounted
## =============================================================================
## labyrinthe.gd — Quels courants mènent où, dans le noir
## =============================================================================
## Dans l'encre, quelques courants sont tirés au sort et partent hors de la boule
## pour toute la phase : c'est ce qu'il faut retenir pendant les 5 s de lumière.
## Il reste toujours un chemin sûr de chaque carrefour jusqu'à la gueule, et la
## boucle du milieu, où roulent les oursins, ne trahit jamais.


## Les branches qui trahissent, tirées au sort : jamais deux au même carrefour.
static func tirer(reseau: Node3D, nombre: int, hasard: RandomNumberGenerator, sauf: int) -> Array:
	var pieges: Array = []
	var permises := range(reseau.branches.size()).filter(func(i: int) -> bool:
		return i != sauf and reseau.branches[i].sorte == "courant" and not _dans_la_boucle(reseau, i) \
			and _voisines(reseau, reseau.branches[i].de).size() > 1)
	while pieges.size() < nombre and not permises.is_empty():
		var choisi: int = permises.pop_at(hasard.randi() % permises.size())
		var de: int = reseau.branches[choisi].de
		if pieges.any(func(i: int) -> bool: return reseau.branches[i].de == de):
			continue
		if tout_mene_au_but(reseau, pieges + [choisi]):
			pieges.append(choisi)
	return pieges


## Les courants au bout desquels un oursin poussé peut partir dans la gueule.
static func vers_la_gueule(reseau: Node3D) -> Array:
	return range(reseau.branches.size()).filter(func(i: int) -> bool:
		return reseau.branches[i].sorte != "but" and _touche_la_gueule(reseau, reseau.branches[i].vers))


static func _dans_la_boucle(reseau: Node3D, branche: int) -> bool:
	var b = reseau.branches[branche]
	return _touche_la_gueule(reseau, b.de) and _touche_la_gueule(reseau, b.vers)


static func _touche_la_gueule(reseau: Node3D, carrefour: int) -> bool:
	return reseau.sorties[carrefour].any(func(i: int) -> bool: return reseau.branches[i].sorte == "but")


# Les courants ordinaires qui partent d'un carrefour.
static func _voisines(reseau: Node3D, carrefour: int) -> Array:
	return reseau.sorties[carrefour].filter(func(i: int) -> bool:
		return reseau.branches[i].sorte != "but")


static func tout_mene_au_but(reseau: Node3D, pieges: Array) -> bool:
	for i in reseau.branches.size():
		if reseau.branches[i].sorte != "but" and not i in pieges \
				and chemin(reseau, i, pieges).is_empty():
			return false
	return true


## Le plus court chemin de [param depuis] (une branche) à une branche « but »,
## les deux comprises ; vide s'il n'y en a pas.
static func chemin(reseau: Node3D, depuis: int, pieges: Array) -> Array:
	var venue := {depuis: -1}
	var file: Array = [depuis]
	while not file.is_empty():
		var ici: int = file.pop_front()
		if reseau.branches[ici].sorte == "but":
			var route: Array = []
			while ici >= 0:
				route.push_front(ici)
				ici = venue[ici]
			return route
		for i in reseau.suivantes(ici):
			if not venue.has(i) and not i in pieges:
				venue[i] = ici
				file.append(i)
	return []
