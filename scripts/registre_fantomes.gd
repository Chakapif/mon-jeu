extends RefCounted
## =============================================================================
## registre_fantomes.gd — Les héros tombés, gardés dans la sauvegarde
## =============================================================================
## Système « ton_fantome ». À la mort qui fait tout perdre, sauvegarde.gd appelle
## retenir() juste avant d'écrire la partie neuve : le héros mort entre dans le
## « compte », que la mort n'efface pas. Il y reste jusqu'à ce qu'on l'ait battu et
## repris un de ses objets. Le reste (où il attend, comment il se bat) est dans
## fantomes_de_la_carte.gd. Réglages : data/fantomes.json.
##
## Un fantôme : {"id", "lieu": [x, y, z], "niveau", "equipement": {emplacement: clé},
## "sorts": [ids], "vaincu", "annonce", "monde"}. Un champ abîmé n'efface que ce fantôme.
## « monde » : celui de mondes.json où il est mort, "" sur la carte. Ce monde-là n'est plus sur
## la carte : « lieu » est alors l'endroit d'où il y était parti.

const SYSTEME := "ton_fantome"
const CLE := "fantomes"
const CHEMIN := "res://scripts/bdd/data/fantomes.json"
const RARETES := ["commun", "peu_commun", "rare", "epique", "legendaire"]

static var _reglages := {}


## Seulement là où la mort fait tout perdre : ailleurs, le héros se relève avec ses affaires, et aucun
## ancien fantôme n'a plus rien à rendre. Ceux d'une partie d'avant restent dans le compte, sans se montrer.
static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif("tout_perdu_a_la_mort")


static func reglages() -> Dictionary:
	if _reglages.is_empty():
		_reglages = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _reglages


## Ajoute à [param compte] le fantôme du héros qui vient de mourir en [param lieu].
## {} si rien n'est retenu : système éteint, ou un héros qui ne portait rien (il n'y
## aurait rien à reprendre). [param joueur] : l'autoload Joueur, encore intact.
## [param monde] : l'autre monde où il est mort, "" sur la carte.
static func retenir(compte: Dictionary, joueur: Node, lieu: Vector3, monde := "") -> Dictionary:
	if not actif():
		return {}
	var portes: Dictionary = joueur.personnage.equipement.vers_dictionnaire().duplicate()
	portes.erase("longue_vue")  # un outil : ni force, ni rien à reprendre
	for emplacement: String in portes.keys():
		if Catalogue.obtenir_objet(str(portes[emplacement])).is_empty():
			portes.erase(emplacement)
	if portes.is_empty() or not lieu.is_finite():
		_noter(joueur, "aucun fantôme : %s" % ("le héros ne portait rien" if portes.is_empty() else "lieu inconnu"))
		return {}
	var tous := lire(compte)
	var numero := 1
	for autre in tous:
		numero = maxi(numero, autre["id"] + 1)
	var fantome := {
		"id": numero,
		"lieu": [lieu.x, lieu.y, lieu.z],
		"niveau": joueur.personnage.obtenir_niveau(),
		"equipement": portes,
		"sorts": Array(joueur.personnage.sorts.barre_a_lui()).filter(func(id) -> bool: return str(id) != ""),
		"vaincu": false,
		"annonce": false,
		"monde": monde,
	}
	tous.append(fantome)
	_noter(joueur, "n° %d retenu : niveau %d, %d objet(s), sorts %s, en %s%s" % [numero, fantome["niveau"],
		portes.size(), ", ".join(fantome["sorts"]), lieu.snappedf(0.1), ", mort dans « %s »" % monde if monde != "" else ""])
	while tous.size() > int(reglages()["combien_max"]):
		var faible := tous[0]
		for autre in tous:
			if puissance(autre) < puissance(faible):
				faible = autre
		tous.erase(faible)
		_noter(joueur, "n° %d, niveau %d, s'efface : il y en a trop" % [faible["id"], faible["niveau"]])
	compte[CLE] = tous
	return fantome


## Les fantômes de [param compte], copiés et vérifiés. Ce qui est illisible est sauté.
static func lire(compte: Dictionary) -> Array[Dictionary]:
	var bons: Array[Dictionary] = []
	var lus = compte.get(CLE)
	for lu in lus if lus is Array else []:
		if not lu is Dictionary or not lu.get("equipement") is Dictionary or not _est_un_lieu(lu.get("lieu")) \
				or not _est_un_nombre(lu.get("niveau")):
			continue
		var sorts = lu.get("sorts")
		bons.append({
			"id": int(lu["id"]) if _est_un_nombre(lu.get("id")) else bons.size() + 1,
			"lieu": lu["lieu"].duplicate(),
			"niveau": clampi(int(lu["niveau"]), 1, Catalogue.niveau_max()),
			"equipement": lu["equipement"].duplicate(),
			"sorts": sorts.filter(func(id) -> bool: return id is String) if sorts is Array else [],
			"vaincu": lu.get("vaincu") is bool and lu["vaincu"],
			"annonce": lu.get("annonce") is bool and lu["annonce"],
			"monde": lu["monde"] if lu.get("monde") is String else "",
		})
	return bons


static func _est_un_nombre(lu) -> bool:
	return lu is int or lu is float and is_finite(lu)


static func _est_un_lieu(lu) -> bool:
	return lu is Array and lu.size() == 3 and lu.all(func(v) -> bool: return _est_un_nombre(v) and absf(v) < 10000.0)


## Change un champ d'un fantôme. À l'appelant de demander la sauvegarde.
static func noter_champ(compte: Dictionary, id: int, champ: String, valeur: Variant) -> void:
	var tous := lire(compte)
	for fantome in tous:
		if fantome["id"] == id:
			fantome[champ] = valeur
	compte[CLE] = tous


## Le fantôme part pour de bon. Après le dernier, le compte redevient ce qu'il était.
static func retirer(compte: Dictionary, id: int) -> void:
	var reste := lire(compte).filter(func(f: Dictionary) -> bool: return f["id"] != id)
	if reste.is_empty():
		compte.erase(CLE)
	else:
		compte[CLE] = reste


## Ce qu'on dit au joueur quand il revient.
static func ou_il_attend(fantome: Dictionary) -> String:
	return "Ton fantôme attend là où tu es tombé." if fantome["monde"] == "" \
		else "Ton fantôme t'attend sur la carte, là d'où tu étais parti vers l'autre monde."


static func lieu(fantome: Dictionary) -> Vector3:
	return Vector3(fantome["lieu"][0], fantome["lieu"][1], fantome["lieu"][2])


## Les objets qu'il porte et que le jeu connaît encore, dans l'ordre des emplacements.
static func objets(fantome: Dictionary) -> Array[String]:
	var cles: Array[String] = []
	for emplacement in Catalogue.lister_emplacements():
		var cle := str(fantome["equipement"].get(emplacement["id"], ""))
		if not Catalogue.obtenir_objet(cle).is_empty():
			cles.append(cle)
	return cles


## Ce qu'on lui voit en main ([param emplacement] : "arme" ou "bouclier"), {} si rien :
## l'objet que le héros portait. Mort sans arme, il a celle de « allure / sans_arme » ;
## elle ne se reprend pas et ne change rien à ses coups.
static func en_main(fantome: Dictionary, emplacement: String) -> Dictionary:
	var portes: Dictionary = fantome["equipement"]
	var objet := Catalogue.obtenir_objet(str(portes.get(emplacement, "")))
	if objet.is_empty() and Catalogue.obtenir_objet(str(portes.get("arme", ""))).is_empty():
		objet = Catalogue.obtenir_objet(str(reglages()["allure"]["sans_arme"][emplacement]))
	return en_vrai(objet)


## [param fiche], un objet ou une capacité, avec son modèle réaliste s'il en a un.
static func en_vrai(fiche: Dictionary) -> Dictionary:
	return fiche if str(fiche.get("modele_realiste", "")) == "" else fiche.merged({"modele": fiche["modele_realiste"]}, true)


## Sa qualité : la moyenne de ce qu'il porte, une rareté de raretes.json.
static func rarete(fantome: Dictionary) -> String:
	var portes := objets(fantome)
	if portes.is_empty():
		return RARETES[0]
	var total := 0
	for cle in portes:
		total += maxi(RARETES.find(str(Catalogue.obtenir_objet(cle).get("rarete", RARETES[0]))), 0)
	return RARETES[roundi(float(total) / portes.size())]


## Pour savoir lequel s'efface : le niveau d'abord, la qualité ensuite.
static func puissance(fantome: Dictionary) -> float:
	return fantome["niveau"] + 0.1 * RARETES.find(rarete(fantome)) + 0.001 * objets(fantome).size()


static func _noter(joueur: Node, message: String) -> void:
	if joueur.is_inside_tree():
		joueur.get_node("/root/Debug").noter("fantome", message)
