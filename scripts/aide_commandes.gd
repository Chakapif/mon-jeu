extends RefCounted
## =============================================================================
## aide_commandes.gd — /aide par familles, et quoi faire d'une commande qui ne répond pas
## =============================================================================
## Système « chat_lisible ». Familles, exemples et conditions : data/chat_lisible.json.
## Les phrases restent celles données à Commandes.ajouter(). Chaque ligne « /quelque
## chose : phrase » se clique dans le chat (terminal_test.gd). Une commande éteinte sur
## cette carte est montrée si la taper suffit à l'allumer (terminal_test.gd recharge la
## carte, puis la lance). Pour les autres, expliquer() dit quoi écrire à la place.

const Commandes := preload("res://scripts/commandes_terminal.gd")
const Cartes := preload("res://scripts/cartes.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const EmmeneMoi := preload("res://scripts/emmene_moi.gd")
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
	var voulue := Mots.simple(mots[-1], true)  # « déplacer », « se déplacer »
	for famille: Dictionary in _familles():
		if famille["id"].begins_with(voulue):
			return "\n".join(commandes_de(famille["id"]).map(func(nom: String) -> String:
				return "%s : %s" % [_fiche(nom).get("exemple", "/" + nom), description(nom)]))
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


## Les commandes d'une famille qui marchent ici, dans l'ordre du fichier.
static func commandes_de(famille: String) -> Array:
	var ordre: Array = donnees()["commandes"].keys()
	var choisies := noms().filter(func(nom: String) -> bool:
		return nom != "aide" and marche_ici(nom) and not cachee(nom) and _fiche(nom).get("famille", AUTRES) == famille)
	choisies.sort_custom(func(a: String, b: String) -> bool: return ordre.find(a) < ordre.find(b))
	return choisies


## Toutes les commandes, celles des systèmes éteints aussi : personne ne les a ajoutées.
static func noms(debut := "") -> Array:
	var tous := Commandes.commencant_par(debut)
	for nom: String in donnees()["commandes"]:
		if nom.begins_with(debut.to_lower()) and nom not in tous:
			tous.append(nom)
	tous.sort()
	return tous


static func description(nom: String) -> String:
	var phrase: String = _fiche(nom).get("phrase", "") if not Commandes.existe(nom) else Commandes.description(nom)
	return phrase + (" (recharge la carte)" if systeme_a_allumer("/" + nom) != "" else "")


## Elle marche, mais ni l'aide ni les propositions ne la montrent (« cachee »). Son bouton
## est sous « Essais » dans F1 > Lancer.
static func cachee(nom: String) -> bool:
	return _fiche(nom).get("cachee", false)


## Vrai si la taper suffit, même s'il faut d'abord allumer son système.
static func marche_ici(nom: String) -> bool:
	if _fiche(nom).has("raccourci"):
		return marche_ici(_nom_de(_fiche(nom)["raccourci"]))
	return allumee(nom) or systeme_a_allumer("/" + nom) != ""


## Faux si la carte ouverte refuserait cette commande telle quelle.
static func allumee(nom: String) -> bool:
	var fiche := _fiche(nom)
	if fiche.has("systeme") and not Catalogue.systeme_actif(fiche["systeme"]) \
			or fiche.has("reglage") and Catalogue.reglage(fiche["reglage"]) <= 0.0:
		return false
	return nom in SANS_FONCTION or Commandes.a_une_fonction(nom)


## Le système éteint que cette ligne demande et qu'on a le droit d'allumer ici, sinon "".
static func systeme_a_allumer(ligne: String) -> String:
	var fiche := _fiche(_nom_de(ligne))
	var systeme: String = fiche.get("systeme", "")
	if systeme == "" or fiche.has("d_abord") or Catalogue.systeme_actif(systeme) or systeme not in Catalogue.lister_systemes():
		return ""
	return systeme


## Vrai si la réponse se lit et se clique : le chat reste ouvert.
static func se_lit(ligne: String) -> bool:
	if not actif():
		return false
	ligne = corriger(ligne.strip_edges())
	if _nom_de(ligne) == "lieu" and marche_ici("lieu"):
		return EmmeneMoi.se_lit(Engine.get_main_loop(), ligne.substr(5))
	if ligne.to_lower() in ["/fenetre", "/fenetre liste"] and marche_ici("fenetre"):
		return true
	return est_aide(ligne) or expliquer(ligne) != ""


## « -aide » vaut « /aide » : au clavier, le tiret est plus facile à taper que la barre. Seulement devant
## un nom exact ; « - on verra » ou « -5 degrés » restent des messages.
static func avec_barre(texte: String) -> String:
	texte = texte.strip_edges()
	if not texte.begins_with("-"):
		return texte
	var ligne := "/" + texte.substr(1)
	var nom := _nom_de(ligne)
	var connue := Commandes.existe(nom) or Commandes.commentaire_de_capture(ligne) != null
	if actif():
		connue = connue or not _fiche(nom).is_empty() or donnees()["raccourcis"].has(nom) \
			or donnees()["groupes"].any(func(g: Dictionary) -> bool: return g["id"] == nom)
	return ligne if nom != "" and connue else texte


## La ligne, sans sa petite faute de frappe : « /platforme feu » -> « /plateforme feu ».
## Une faute plus grosse reste telle quelle : expliquer() propose, sans rien lancer.
static func corriger(ligne: String) -> String:
	var tapee := _nom_de(ligne)
	# Éteinte ici, elle a une sœur qui marche (« ici_sinon ») : « /style mage » -> « /facon mage ».
	var sinon: String = _fiche(tapee).get("ici_sinon", "")
	if sinon != "" and not marche_ici(tapee) and marche_ici(_nom_de(sinon)):
		return sinon + ligne.substr(tapee.length() + 1)
	if _fiche(tapee).has("raccourci"):
		return corriger(_fiche(tapee)["raccourci"])
	if tapee == "lieu":
		var traduite := EmmeneMoi.traduire(Engine.get_main_loop(), ligne.substr(5))
		return traduite if traduite != "" else ligne
	if tapee == "" or _connue(tapee) or Commandes.commentaire_de_capture(ligne) != null:
		return ligne
	var simple := Mots.simple(tapee, true)
	if donnees()["raccourcis"].has(simple):
		return donnees()["raccourcis"][simple]
	var proche := _la_plus_ressemblante(simple)
	return corriger("/" + proche[0] + ligne.substr(tapee.length() + 1)) if proche[1] >= Mots.PRESQUE_PAREIL else ligne


## "" si cette ligne marche ici. Sinon pourquoi, et quoi écrire à la place.
static func expliquer(ligne: String) -> String:
	if not ligne.begins_with("/") or Commandes.commentaire_de_capture(ligne) != null:
		return ""
	var tapee := _nom_de(ligne)
	var suite := ligne.substr(tapee.length() + 1)
	if tapee == "":
		return _les_familles("Il manque la commande après « / ». Clique sur une famille, puis Entrée :")
	if marche_ici(tapee):
		return ""
	if _connue(tapee):
		return _pourquoi_pas(tapee, suite)
	var proche := _un_exemple_avec(Mots.simple(tapee, true))
	if proche == "":
		var ressemblante := _la_plus_ressemblante(Mots.simple(tapee, true))
		if ressemblante[1] < Mots.RESSEMBLANCE_MIN:
			return _les_familles("La commande /%s n'existe pas. Cherche dans une famille :" % tapee)
		proche = "/" + ressemblante[0] + suite
	var nom := _nom_de(proche)
	var dit := "La commande /%s n'existe pas. La plus proche :" % tapee
	if marche_ici(nom):
		return "%s\n%s : %s" % [dit, proche, description(nom)]
	return "%s /%s.\n%s" % [dit, nom, _pourquoi_pas(nom, proche.substr(nom.length() + 1))]


# « /Plateforme feu » -> « plateforme ». "" si ce n'est pas une commande.
static func _nom_de(ligne: String) -> String:
	return ligne.get_slice(" ", 0).substr(1).to_lower() if ligne.begins_with("/") else ""


static func _connue(nom: String) -> bool:
	return Commandes.existe(nom) or not _fiche(nom).is_empty()


static func _pourquoi_pas(nom: String, suite: String) -> String:
	var fiche := _fiche(nom)
	if fiche.has("systeme") and not Catalogue.systeme_actif(fiche["systeme"]):
		if fiche["systeme"] not in Catalogue.lister_systemes():
			return _ailleurs(nom, suite, Catalogue.cartes_du_systeme(fiche["systeme"]))
		return "La commande /%s sert une fois le combat commencé. D'abord :\n%s : %s" \
			% [nom, fiche["d_abord"], description(_nom_de(fiche["d_abord"]))]
	if fiche.has("reglage") and Catalogue.reglage(fiche["reglage"]) <= 0.0:
		return "La commande /%s est éteinte ici. Pour l'allumer, clique puis Entrée :\n/reglage %s oui : la carte se recharge, ta partie est gardée" \
			% [nom, fiche["reglage"]]
	return "La commande /%s ne répond pas ici : ce qu'elle commande n'est pas sur cette carte." % nom


static func _ailleurs(nom: String, suite: String, cartes: Array) -> String:
	var noms := cartes.filter(func(carte: String) -> bool: return Cartes.CARTES.has(carte)).map(
		func(carte: String) -> String: return Cartes.CARTES[carte]["nom"])
	var dit := "La commande /%s ne marche que sur : %s." % [nom, ", ".join(noms)]
	var fiche := _fiche(nom)
	if not fiche.has("a_la_place"):
		return dit
	var mot := suite.strip_edges().get_slice(" ", 0)
	var autre: String = fiche["a_la_place"].replace("{mot}", mot if mot != "" else fiche["exemple"].get_slice(" ", 1))
	return "%s\nIci, la même chose s'écrit :\n%s : %s" % [dit, autre, description(_nom_de(autre))]


# Le nom le plus proche du mot tapé, et de combien (0 à 1).
static func _la_plus_ressemblante(mot: String) -> Array:
	var trouve := ["", 0.0]
	for nom: String in noms():
		var ressemble := Mots.ressemblance(nom, mot)
		if ressemble > trouve[1]:
			trouve = [nom, ressemble]
	return trouve


# « /lac » n'est pas une commande, mais « /teleporter lac » en est une.
static func _un_exemple_avec(mot: String) -> String:
	for fiche: Dictionary in donnees()["commandes"].values():
		if mot in fiche["exemple"].split(" "):
			return fiche["exemple"]
	return ""


## Ce que chat_lisible.json dit de la commande de cette ligne.
static func fiche_de(ligne: String) -> Dictionary:
	return _fiche(_nom_de(ligne))


static func _fiche(nom: String) -> Dictionary:
	return donnees()["commandes"].get(nom, {})
