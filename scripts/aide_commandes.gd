extends RefCounted
## =============================================================================
## aide_commandes.gd — /aide : cinq familles, puis les commandes de l'une d'elles
## =============================================================================
## Système « chat_lisible ». Familles, exemples et conditions : data/chat_lisible.json.
## Les phrases restent celles données à Commandes.ajouter(). Chaque ligne « /quelque
## chose : phrase » se clique dans le chat (terminal_test.gd). Une commande éteinte sur
## cette carte n'est pas montrée.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const SYSTEME := "chat_lisible"
const CHEMIN := "res://scripts/bdd/data/chat_lisible.json"
const AUTRES := "autres"
## Leur fonction est vide : le terminal les traite lui-même.
const SANS_FONCTION := ["print", "p"]

static var _donnees := {}


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _donnees


## Vrai si cette ligne du chat demande l'aide.
static func est_aide(ligne: String) -> bool:
	return ligne.strip_edges().get_slice(" ", 0).to_lower() == "/aide"


## Réponse à /aide [famille].
static func repondre(mots: PackedStringArray) -> String:
	if mots.is_empty():
		return _les_familles("Clique sur une famille, puis Entrée :")
	var voulue := _sans_accents(mots[-1])  # « déplacer », « se déplacer »
	for famille: Dictionary in _familles():
		if famille["id"].begins_with(voulue):
			return "\n".join(commandes_de(famille["id"]).map(func(nom: String) -> String:
				return "%s : %s" % [_fiche(nom).get("exemple", "/" + nom), Commandes.description(nom)]))
	return _les_familles("Pas de famille « %s ». Il y a :" % " ".join(mots))


static func _les_familles(titre: String) -> String:
	var lignes := [titre]
	for famille: Dictionary in _familles():
		lignes.append("/aide %s : %s" % [famille["id"], famille["nom"]])
	return "\n".join(lignes)


# Celles qui ont au moins une commande allumée.
static func _familles() -> Array:
	return (donnees()["familles"] + [{"id": AUTRES, "nom": "le reste"}]).filter(
		func(famille: Dictionary) -> bool: return not commandes_de(famille["id"]).is_empty())


## Les commandes allumées d'une famille, dans l'ordre du fichier.
static func commandes_de(famille: String) -> Array:
	var noms := Commandes.commencant_par("").filter(func(nom: String) -> bool:
		return nom != "aide" and allumee(nom) and _fiche(nom).get("famille", AUTRES) == famille)
	var ordre: Array = donnees()["commandes"].keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return ordre.find(a) < ordre.find(b))
	return noms


## Faux si la carte ouverte refuserait cette commande.
static func allumee(nom: String) -> bool:
	var fiche := _fiche(nom)
	if fiche.has("systeme") and not Catalogue.systeme_actif(fiche["systeme"]) \
			or fiche.has("reglage") and Catalogue.reglage(fiche["reglage"]) <= 0.0:
		return false
	return nom in SANS_FONCTION or Commandes.a_une_fonction(nom)


static func _fiche(nom: String) -> Dictionary:
	return donnees()["commandes"].get(nom, {})


static func _sans_accents(mot: String) -> String:
	mot = mot.to_lower()
	for paire in ["ée", "èe", "êe", "àa", "ôo", "îi"]:
		mot = mot.replace(paire[0], paire[1])
	return mot
