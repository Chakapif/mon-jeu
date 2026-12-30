extends RefCounted
## =============================================================================
## chateau_frappe.gd — Ce qu'un événement du monde casse au château
## =============================================================================
## Une porte d'abord, la plus proche de là où ils arrivent, puis les murs. Les dégâts sont
## ceux de chateau_cassable.gd : ils restent dans la partie et se réparent comme les autres,
## avec du bois et de la pierre. Sans château cassable sur la carte, rien ne se passe.

const RECUL_M := 2.6  # où l'on se tient pour frapper, devant la pierre


## Ce qu'on frappe en venant de [param depuis] : {"piece", "nom", "point", "devant"} ; {} si
## tout est déjà par terre. [param murs_seuls] : pas les portes.
static func cible(arbre: SceneTree, depuis: Vector3, murs_seuls := false) -> Dictionary:
	var chateau := arbre.get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return {}
	var choix: Array = []
	if not murs_seuls:
		for porte: Node3D in chateau.portes.values():
			if not porte.est_perce() and not porte.ouverte:
				choix.append({"piece": porte, "nom": porte.reglages["nom"], "point": porte.global_position,
					"devant": porte.global_position + porte.global_basis.z.normalized() * RECUL_M})
	if choix.is_empty():
		var centre := Vector3(chateau.reglages["centre"][0], 0.0, chateau.reglages["centre"][1])
		for nom: String in chateau.murs:
			var mur: Node = chateau.murs[nom]
			for cote: int in [-1, 1]:
				var point: Vector3 = mur.milieu(cote)
				if not mur.casse_ici(point) or mur.etat()[0 if cote < 0 else 1] >= int(mur.reglages["coups"]):
					continue
				# Devant, c'est du côté qui s'éloigne de la cour.
				var dehors: Vector3 = mur.pan.global_basis.z.normalized()
				if dehors.dot(point - centre) < 0.0:
					dehors = -dehors
				choix.append({"piece": mur, "nom": nom, "point": point, "devant": point + dehors * RECUL_M})
	var plus_pres := {}
	for un: Dictionary in choix:
		if plus_pres.is_empty() or depuis.distance_squared_to(un["point"]) < depuis.distance_squared_to(plus_pres["point"]):
			plus_pres = un
	return plus_pres


## Donne [param coups] coups. Renvoie ce qui a été touché, "" s'il n'y a plus rien à casser.
static func frapper(arbre: SceneTree, depuis: Vector3, coups := 1, murs_seuls := false) -> String:
	var une := cible(arbre, depuis, murs_seuls)
	if une.is_empty():
		return ""
	une["piece"].encaisser(coups, une["point"], une["point"] - une["devant"])
	return une["nom"]


## Combien de passages sont ouverts, sur combien : [portes, portes en tout, moitiés de mur, en tout].
static func bilan(arbre: SceneTree) -> Array[int]:
	var compte: Array[int] = [0, 0, 0, 0]
	var chateau := arbre.get_first_node_in_group("chateau_cassable")
	if chateau == null:
		return compte
	for porte: Node in chateau.portes.values():
		compte[0] += int(porte.est_perce())
		compte[1] += 1
	for mur: Node in chateau.murs.values():
		for cote: int in [-1, 1]:
			if mur.casse_ici(mur.milieu(cote)):
				compte[2] += int(mur.etat()[0 if cote < 0 else 1] >= int(mur.reglages["coups"]))
				compte[3] += 1
	return compte
