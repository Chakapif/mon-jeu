extends RefCounted
## =============================================================================
## partie_de_main.gd — Pour un test : tout ce qu'une partie enregistrée doit garder
## =============================================================================
## Sert des deux côtés : le jeu d'avant les caractéristiques décrit la partie qu'il vient
## d'écrire (outils/ecrire_parties_de_main.gd), et test_partie_de_main.gd la compare à ce
## que le jeu d'aujourd'hui en relit. N'utilise donc que ce qui existe des deux côtés.

const Butin := preload("res://scripts/butin.gd")

const DOSSIER := "res://scripts/parties_d_essai/"
const VERSION_DE_MAIN := "779f12996"
const HEROS := ["debutant", "bretteur", "guetteur", "archer"]


static func fichier(nom: String) -> String:
	return "%smain_%s_%s.json" % [DOSSIER, VERSION_DE_MAIN, nom]


## Ce que [param joueur] a en mémoire, comme le jeu s'en sert. Les mêmes types qu'une fois
## relu d'un fichier, pour pouvoir comparer.
static func etat(joueur: Node, sauvegarde: Node) -> Dictionary:
	var perso: Personnage = joueur.personnage
	return JSON.parse_string(JSON.stringify({
		"nom": perso.obtenir_nom(), "niveau": perso.obtenir_niveau(), "experience": perso.obtenir_experience(),
		"equipement": perso.equipement.vers_dictionnaire(), "arme_rangee": perso.arme_rangee,
		"sorts": perso.sorts.vers_dictionnaire(),
		"sac": joueur.inventaire.cases(), "quantites": joueur.inventaire.vers_dictionnaire(),
		"proteges": joueur.inventaire.proteges, "barre_objets": joueur.barre_objets, "argent": joueur.inventaire.pieces,
		"coffre": sauvegarde.coffre.cases(), "au_sol": sauvegarde.au_sol, "compte": sauvegarde.compte,
		"chateau": sauvegarde.chateau, "lieux": sauvegarde.lieux,
		"talents": joueur.talents.vers_dictionnaire(), "points_mis": joueur.talents.points_mis(),
		"points_restants": joueur.talents.points_restants(), "arbres": joueur.talents.arbres_a_ecrire(),
		"quetes": joueur.quetes.vers_dictionnaire(),
		"maelle_attend": joueur.quetes.donneur_attend("pnj_villageoise"),
		"marchand": joueur.marchand.vers_dictionnaire(), "vague": joueur.vague,
		"cadeaux": joueur.cadeaux, "ameliorations": joueur.ameliorations.vers_dictionnaire(),
		"vie_du_niveau": perso.pv_max_sans_equipement(), "mana_du_niveau": perso.mana_max_sans_equipement(),
	}))


## La vie et la mana, à part : les caractéristiques changent ce que donnent les objets.
static func barres(joueur: Node) -> Dictionary:
	var perso: Personnage = joueur.personnage
	return {"vie": perso.obtenir_pv(), "vie_max": perso.obtenir_pv_max(),
		"mana": perso.obtenir_mana(), "mana_max": perso.obtenir_mana_max()}


## Copie de [param valeur] où chaque objet a perdu sa tendance : sa clé d'avant.
static func sans_tendance(valeur):
	if valeur is String:
		var m: PackedStringArray = valeur.split(":")
		if m.size() == 4:
			return Butin.cle(m[0], m[1], m[2].to_int())
		if m.size() == 5:
			return Butin.cle(m[0], m[1], m[2].to_int(), "", m[4])
		return valeur
	if valeur is Array:
		return valeur.map(sans_tendance)
	if not valeur is Dictionary:
		return valeur
	var copie := {}
	for cle in valeur:
		var voulue = sans_tendance(cle)
		# Deux objets devenus le même : on veut le voir, pas l'additionner.
		copie[voulue if not copie.has(voulue) else "%s (en double)" % cle] = sans_tendance(valeur[cle])
	return copie


## Depuis que la longue-vue a sa place, une partie où elle tenait celle de l'arme se relit
## l'arme en main, sortie du sac où elle attendait. Fait ce déplacement, et lui seul, dans ce
## qu'on attend. Rend la longue-vue à poser ; "" : il n'y avait rien à déplacer.
static func reprendre_l_arme(perso: Dictionary, quantites: Dictionary, cases: Array) -> String:
	var tenue := str(perso["equipement"].get("arme", ""))
	if Catalogue.obtenir_objet(tenue).get("type", "") != "outil":
		return ""
	var arme: String = perso["arme_rangee"]
	perso["equipement"]["arme"] = arme
	perso["arme_rangee"] = ""
	quantites[arme] -= 1.0
	if quantites[arme] == 0.0:
		quantites.erase(arme)
	for i in cases.size():
		if cases[i].get("cle", "") == arme:
			cases[i]["quantite"] -= 1.0
			if cases[i]["quantite"] == 0.0:
				cases[i] = {}
			break
	return tenue


## Ce qui tient à l'arbre de talents, dans etat() et dans le fichier. Il a changé de version :
## ses points sont rendus, à replacer. arbre_rendu() dit si rien ne s'est perdu.
const DE_L_ARBRE := ["/sorts", "/talents", "/points_mis", "/points_restants", "/arbres", "/compte/talents",
	"/partie/joueur/talents", "/partie/joueur/personnage/sorts"]


## [param lignes] d'ecarts(), sans ce qui tient à l'arbre de talents.
static func sans_l_arbre(lignes: Array) -> Array:
	return lignes.filter(func(ligne: String) -> bool:
		var ou := ligne.get_slice(" : ", 0)
		return not DE_L_ARBRE.any(func(debut: String) -> bool: return ou == debut or ou.begins_with(debut + "/")))


## Ce qui manque à [param joueur], relu d'une partie d'avant cet arbre décrite par
## [param voulu] : chaque point rendu, chaque sort encore su ou à reprendre, chaque case retenue.
static func arbre_rendu(joueur: Node, voulu: Dictionary) -> Array:
	var talents: RefCounted = joueur.talents
	var sorts: CarnetSorts = joueur.personnage.sorts
	var manque := []
	if talents.points_mis() != 0 or talents.points_restants() != talents.points_gagnes():
		manque.append("points : %d mis, %d à placer sur %d" % [talents.points_mis(), talents.points_restants(), talents.points_gagnes()])
	var a_reprendre: Array = talents.talents_perdus().map(func(t: Dictionary) -> String: return t["debloque"])
	for id: String in voulu["sorts"]["connus"]:
		if not sorts.a_appris(id) and not id in a_reprendre:
			manque.append("sort perdu : " + id)
	var barre: Array = voulu["sorts"]["barre"]
	for i in barre.size():
		if barre[i] != "" and sorts.barre_a_lui()[i] != barre[i] and int(talents._places.get(barre[i], -1)) != i:
			manque.append("case %d perdue : %s" % [i + 1, barre[i]])
	var arbres = voulu["arbres"].get("arbres", [])
	if not arbres.is_empty() and not ecarts(arbres, JSON.parse_string(JSON.stringify(talents.arbres_a_ecrire()))["anciens"]["arbres"]).is_empty():
		manque.append("ses anciens arbres ne sont plus écrits")
	return manque


## Ce qui diffère entre deux valeurs, une ligne chacun.
static func ecarts(avant, apres, ou := "") -> Array:
	if avant is Dictionary and apres is Dictionary:
		var liste := []
		for cle in avant:
			liste += ecarts(avant[cle], apres[cle], "%s/%s" % [ou, cle]) if apres.has(cle) else ["%s/%s : perdu" % [ou, cle]]
		for cle in apres:
			if not avant.has(cle):
				liste.append("%s/%s : en trop" % [ou, cle])
		return liste
	if avant is Array and apres is Array and avant.size() == apres.size():
		var liste := []
		for i in avant.size():
			liste += ecarts(avant[i], apres[i], "%s/%d" % [ou, i])
		return liste
	return [] if typeof(avant) == typeof(apres) and avant == apres else ["%s : %s devient %s" % [ou, avant, apres]]
