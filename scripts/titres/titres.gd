extends RefCounted
## =============================================================================
## titres.gd — Les titres du joueur : gagnés une fois, portés pour toujours
## =============================================================================
## Un titre appartient au joueur, pas au héros : il est rangé dans le « compte » de la
## sauvegarde (sauvegarde.gd), comme le coffre. La mort ne le prend pas, et chaque héros
## suivant le porte. Le joueur ne choisit rien : il porte toujours le plus haut qu'il a
## gagné. Les titres sont dans bdd/data/titres.json ; ce qui les donne est dans
## temoin_du_combat.gd ; la statue du vainqueur, dans statue_du_vainqueur.gd.
##
##   Titres.porte(compte)          {} ou la fiche du plus haut gagné : {id, nom, rang, couleur…}
##   Titres.du_joueur(noeud)       la même chose, pour la partie ouverte
##   Titres.gagner(compte, id)     vrai s'il est nouveau ; à l'appelant de demander la sauvegarde
##   Titres.statue(compte)         {} ou le vainqueur figé dans la pierre : {nom, equipement}
##
## Dans le compte : « titres » (liste d'identifiants) et « statue ». Une partie d'avant ne les
## a pas : rien n'y manque, il n'y a juste aucun titre. Un identifiant que les données ne
## connaissent plus est gardé tel quel, mais ne se porte pas.

const CHEMIN := "res://scripts/bdd/data/titres.json"
const CLE := "titres"
const CLE_STATUE := "statue"
const NOM_MAX := 40  # signes gravés au plus

static var _donnees := {}


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		_donnees = lu if lu is Dictionary else {"titres": [], "raretes_interdites": []}
	return _donnees


## La fiche d'un titre, {} s'il n'existe pas.
static func fiche(id: String) -> Dictionary:
	for titre: Dictionary in donnees()["titres"]:
		if titre["id"] == id:
			return titre
	return {}


## Les titres que donne « quand », du plus bas au plus haut.
static func donnes_par(quand: String) -> Array[String]:
	var ids: Array[String] = []
	for titre: Dictionary in donnees()["titres"]:
		if titre["quand"] == quand:
			ids.append(titre["id"])
	return ids


## Les identifiants gagnés, tels qu'écrits (ce qui n'est pas un texte est sauté).
static func gagnes(compte: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	var lus = compte.get(CLE)
	for id in lus if lus is Array else []:
		if id is String and id not in ids:
			ids.append(id)
	return ids


## Vrai s'il ne l'avait pas encore.
static func gagner(compte: Dictionary, id: String) -> bool:
	var ids := gagnes(compte)
	if fiche(id).is_empty() or id in ids:
		return false
	ids.append(id)
	compte[CLE] = ids
	return true


## Le titre porté : le plus haut rang gagné, {} sans titre.
static func porte(compte: Dictionary) -> Dictionary:
	var meilleur := {}
	for id in gagnes(compte):
		var titre := fiche(id)
		if not titre.is_empty() and (meilleur.is_empty() or float(titre["rang"]) > float(meilleur["rang"])):
			meilleur = titre
	return meilleur


static func du_joueur(noeud: Node) -> Dictionary:
	var sauvegarde := noeud.get_node_or_null("/root/Sauvegarde") if noeud.is_inside_tree() else null
	return {} if sauvegarde == null else porte(sauvegarde.compte)


static func couleur(titre: Dictionary) -> Color:
	return Color(str(titre.get("couleur", "ffffff")))


## Vrai si l'objet [param cle] est d'une rareté qui retire le plus haut titre.
static func interdit(cle: String) -> bool:
	var objet := Catalogue.obtenir_objet(cle)
	return not objet.is_empty() and str(objet.get("rarete", "")) in donnees()["raretes_interdites"]


## Les objets interdits de [param portes] (emplacement -> clé). Un outil à part (la
## longue-vue) n'est pas une pièce d'équipement : il ne compte pas.
static func interdits(portes: Dictionary) -> Array[String]:
	var trouves: Array[String] = []
	for emplacement: String in portes:
		if emplacement != "longue_vue" and not Equipement.a_part(emplacement) and interdit(str(portes[emplacement])):
			trouves.append(str(portes[emplacement]))
	return trouves


# --- La statue --------------------------------------------------------------------

## Le vainqueur figé dans la pierre, {} s'il n'y en a pas ou si c'est illisible.
static func statue(compte: Dictionary) -> Dictionary:
	var lue = compte.get(CLE_STATUE)
	if not lue is Dictionary or not lue.get("nom") is String or not lue.get("equipement") is Dictionary:
		return {}
	var equipement := {}
	for emplacement in lue["equipement"]:
		if emplacement is String and lue["equipement"][emplacement] is String:
			equipement[emplacement] = lue["equipement"][emplacement]
	return {"nom": str(lue["nom"]).left(NOM_MAX), "equipement": equipement,
		"titre": str(lue.get("titre", "")) if lue.get("titre") is String else ""}


## Garde le héros du jour de la victoire. La première statue reste : faux s'il y en a déjà
## une, sauf [param remplacer] (commande d'essai).
static func dresser(compte: Dictionary, nom: String, portes: Dictionary, titre: String, remplacer := false) -> bool:
	if not statue(compte).is_empty() and not remplacer:
		return false
	var equipement := portes.duplicate()
	equipement.erase("longue_vue")  # un outil, rangé : on ne le sculpte pas
	compte[CLE_STATUE] = {"nom": nom.strip_edges().left(NOM_MAX), "equipement": equipement, "titre": titre}
	return true
