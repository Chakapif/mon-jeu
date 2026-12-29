extends RefCounted
## =============================================================================
## aide_commandes.gd — /aide par familles, et quoi faire d'une commande qui ne répond pas
## =============================================================================
## Système « chat_lisible ». Familles, exemples et conditions : data/chat_lisible.json.
## Les phrases restent celles données à Commandes.ajouter(). Chaque ligne « /quelque
## chose : phrase » se clique dans le chat (terminal_test.gd). Une commande éteinte sur
## cette carte n'est pas montrée ; tapée quand même, expliquer() dit comment l'allumer.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Cartes := preload("res://scripts/cartes.gd")
const SYSTEME := "chat_lisible"
const CHEMIN := "res://scripts/bdd/data/chat_lisible.json"
const AUTRES := "autres"
## Leur fonction est vide : le terminal les traite lui-même.
const SANS_FONCTION := ["print", "p"]
const RESSEMBLANCE_MIN := 0.5  # String.similarity() : de 0 à 1
const PRESQUE_PAREIL := 0.8    # une faute de frappe, sans aucun doute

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


## Vrai si la réponse se lit et se clique : le chat reste ouvert.
static func se_lit(ligne: String) -> bool:
	return actif() and (est_aide(ligne) or expliquer(ligne.strip_edges()) != "")


## "" si cette ligne marche ici. Sinon pourquoi, et quoi écrire à la place.
static func expliquer(ligne: String) -> String:
	if not ligne.begins_with("/") or Commandes.commentaire_de_capture(ligne) != null:
		return ""
	var tapee := ligne.get_slice(" ", 0).substr(1).to_lower()
	var suite := ligne.substr(tapee.length() + 1)
	if tapee == "":
		return _les_familles("Il manque la commande après « / ». Clique sur une famille, puis Entrée :")
	if allumee(tapee):
		return ""
	if not _fiche(tapee).is_empty():
		return _comment_l_avoir(tapee, suite)
	var proche := _la_plus_proche(_sans_accents(tapee), suite)
	if proche == "":
		return _les_familles("La commande /%s n'existe pas. Cherche dans une famille :" % tapee)
	var dit := "La commande /%s n'existe pas. La plus proche :" % tapee
	var nom := proche.get_slice(" ", 0).substr(1)
	if allumee(nom):
		return "%s\n%s : %s" % [dit, proche, Commandes.description(nom)]
	return "%s /%s.\n%s" % [dit, nom, _comment_l_avoir(nom, proche.substr(nom.length() + 1))]


static func _comment_l_avoir(nom: String, suite: String) -> String:
	var fiche := _fiche(nom)
	var systeme: String = fiche.get("systeme", "")
	var ligne := "/" + nom + suite
	var allumer := ""
	if systeme != "" and not Catalogue.systeme_actif(systeme):
		if systeme in Catalogue.lister_systemes():
			allumer = "/systeme %s oui" % systeme
		else:
			return _ailleurs(nom, suite, Catalogue.cartes_du_systeme(systeme))
	elif fiche.has("reglage") and Catalogue.reglage(fiche["reglage"]) <= 0.0:
		allumer = "/reglage %s oui" % fiche["reglage"]
	if allumer == "":
		return "La commande /%s ne répond pas ici : ce qu'elle commande n'est pas sur cette carte." % nom
	return "La commande /%s est éteinte ici. Pour l'allumer, clique puis Entrée :\n%s : la carte se recharge, ta partie est gardée\nEnsuite :\n%s : ta commande marchera" \
		% [nom, allumer, ligne]


static func _ailleurs(nom: String, suite: String, cartes: Array) -> String:
	var noms := cartes.filter(func(carte: String) -> bool: return Cartes.CARTES.has(carte)).map(
		func(carte: String) -> String: return Cartes.CARTES[carte]["nom"])
	var dit := "La commande /%s ne marche que sur : %s." % [nom, ", ".join(noms)]
	var fiche := _fiche(nom)
	if not fiche.has("a_la_place"):
		return dit
	var mot := suite.strip_edges().get_slice(" ", 0)
	var autre: String = fiche["a_la_place"].replace("{mot}", mot if mot != "" else fiche["exemple"].get_slice(" ", 1))
	return "%s\nIci, la même chose s'écrit :\n%s : %s" % [dit, autre, Commandes.description(autre.get_slice(" ", 0).substr(1))]


# La ligne qu'on voulait sans doute écrire : une faute de frappe (« /platforme foudre »),
# un mot d'un exemple (« /sorcier » : « /lieu sorcier »), sinon le nom le plus ressemblant.
static func _la_plus_proche(mot: String, suite: String) -> String:
	var fiches: Dictionary = donnees()["commandes"]
	var noms := fiches.keys() + Commandes.commencant_par("").filter(func(nom: String) -> bool: return not fiches.has(nom))
	var trouve := ""
	var mieux := RESSEMBLANCE_MIN
	for nom: String in noms:
		# Deux lettres inversées (« /utli ») : similarity(), qui compare des paires, n'y voit rien.
		var ressemble := 1.0 if _lettres(nom) == _lettres(mot) else nom.similarity(mot)
		if ressemble >= mieux:
			trouve = "/" + nom + suite
			mieux = ressemble
	if mieux < PRESQUE_PAREIL:
		for fiche: Dictionary in fiches.values():
			if mot in fiche["exemple"].split(" "):
				return fiche["exemple"]
	return trouve


static func _lettres(mot: String) -> Array:
	var lettres := Array(mot.split(""))
	lettres.sort()
	return lettres


static func _fiche(nom: String) -> Dictionary:
	return donnees()["commandes"].get(nom, {})


static func _sans_accents(mot: String) -> String:
	mot = mot.to_lower()
	for paire in ["ée", "èe", "êe", "àa", "ôo", "îi"]:
		mot = mot.replace(paire[0], paire[1])
	return mot
