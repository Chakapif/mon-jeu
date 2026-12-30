extends RefCounted
## =============================================================================
## commandes_groupees.gd — Douze commandes au chat, au lieu d'une cinquantaine
## =============================================================================
## Système « commandes_groupees » (carte d'essai). Il ne lance rien : il traduit la ligne
## TAPÉE au chat en lignes d'avant (« /boss sauron 3 » -> « /phase 3 »), et le terminal les
## exécute comme toujours. Le registre (commandes_terminal.gd), la porte de l'assistant et
## les boutons ne passent pas par ici : leurs noms et leurs réponses ne changent pas.
##
## Tout est dans data/chat_lisible.json : « groupes », les douze ; et, sur la ligne d'une
## commande, « groupe » et « mots », pour qu'un essai se range sans toucher à ce script.
## Les anciens noms marchent toujours ; /aide ne les montre plus.
## Dans le doute, on propose et on n'exécute pas. Une faute ne lance jamais PRUDENCE.

const Aide := preload("res://scripts/aide_commandes.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const Mots := preload("res://scripts/mots_proches.gd")
const SYSTEME := "commandes_groupees"
const TECHNIQUE := "technique"
const PRUDENCE := ["kill", "stop", "sorts"]
const CARACTERES := ["niveau", "vie", "mana", "pieces", "reputation"]

static var _trou := RegEx.create_from_string("\\{suite(\\|([^}]*))?\\}")


static func actif() -> bool:
	return Aide.actif() and Catalogue.systeme_actif(SYSTEME)


static func groupes() -> Array:
	return Aide.donnees()["groupes"]


static func groupe(id: String) -> Dictionary:
	for g: Dictionary in groupes():
		if g["id"] == id:
			return g
	return {}


## Ce que [param texte], tapé au chat, veut dire : {"lignes": [...]} à exécuter,
## {"dit": "..."} à lire, ou {} : la ligne n'est pas d'ici.
## Ne change rien à la partie : on peut l'appeler deux fois.
static func traduire(arbre: SceneTree, texte: String) -> Dictionary:
	texte = texte.strip_edges()
	if not texte.begins_with("/"):
		return {}
	var nom := Mots.simple(texte.get_slice(" ", 0).substr(1), true)
	var suite := texte.substr(texte.get_slice(" ", 0).length()).strip_edges()
	if nom == "aide":
		return _aide(arbre, suite)
	if not groupe(nom).is_empty():
		return _du_groupe(arbre, groupe(nom), suite)
	if _connue(nom):
		# « /reglage ennemi vie 2 » : un essai rangé sous une commande qui n'est pas des douze.
		var trouve := _par_les_mots(_mots_ajoutes(nom), suite, false)
		return trouve if not trouve.is_empty() else {}
	if Commandes.commentaire_de_capture(texte) != null:
		return {}
	return _deviner(arbre, nom, suite)


## Vrai si la réponse se lit et se clique : le chat reste ouvert.
static func se_lit(arbre: SceneTree, texte: String) -> bool:
	var compris := traduire(arbre, texte)
	if compris.is_empty():
		return Aide.se_lit(texte)
	return compris.has("dit") or compris.get("lignes", []).any(func(l: String) -> bool: return Aide.se_lit(l))


## Les noms à proposer pendant la frappe.
static func visibles(debut := "") -> Array:
	return groupes().filter(func(g: Dictionary) -> bool: return _marche(g) and g["id"].begins_with(debut.to_lower())).map(
		func(g: Dictionary) -> String: return g["id"])


static func phrase(id: String) -> String:
	return groupe(id).get("nom", "")


## Le groupe où se range une commande d'avant : un des douze, ou « technique ». "" : personne
## ne l'a dit, test_commandes_groupees.gd la refuse.
static func groupe_de(nom: String) -> String:
	var fiche: Dictionary = Aide.donnees()["commandes"].get(nom, {})
	if fiche.has("groupe"):
		return fiche["groupe"]
	if nom in Aide.donnees()["techniques"]:
		return TECHNIQUE
	for g: Dictionary in groupes():
		if nom == g["id"] or nom in g.get("anciens", []) or nom in _cibles(g):
			return g["id"]
	return ""


static func _cibles(g: Dictionary) -> Array:
	var lignes := [g.get("seul", ""), g.get("libre", "")]
	for valeur: Variant in g.get("mots", {}).values():
		lignes.append(_ligne_de(valeur))
	for liste: Array in g.get("listes", []):
		lignes.append(liste[1])
	var noms := []
	for ligne: String in lignes:
		for morceau in ligne.split(" ; ", false):
			noms.append(_nom_de(morceau))
	return noms


# --- Les douze ----------------------------------------------------------------------

static func _du_groupe(arbre: SceneTree, g: Dictionary, suite: String) -> Dictionary:
	if suite == "":
		return {"lignes": _lancer(g["seul"], "")} if g.has("seul") else {"dit": _choix(arbre, g)}
	if g["id"] == "heros":
		var ligne := _heros(suite)
		if ligne != "":
			return {"lignes": [ligne]}
	var tous: Dictionary = g.get("mots", {}).merged(_mots_ajoutes(g["id"]))
	var trouve := _par_les_mots(tous, suite, false)
	if trouve.is_empty():
		trouve = _par_les_listes(arbre, g, suite)
	if trouve.is_empty():
		trouve = _par_les_mots(tous, suite, true)
	if trouve.is_empty() and g.has("libre") and _existe(g["libre"]):
		trouve = {"lignes": _lancer(g["libre"], suite)}
	return trouve if not trouve.is_empty() else {"dit": "Je ne connais pas « %s ».\n%s" % [suite, _choix(arbre, g)]}


# « sauron 3 » avec {"sauron": "/phase {suite|1}"} -> « /phase 3 ». Le nom le plus long d'abord.
# [param a_peu_pres] : à une petite faute près, si un seul nom ressemble.
static func _par_les_mots(mots: Dictionary, suite: String, a_peu_pres: bool) -> Dictionary:
	var ecrits := suite.split(" ", false)
	var proches := []
	for n in range(mini(ecrits.size(), 3), 0, -1):
		var debut := Mots.simple(" ".join(ecrits.slice(0, n)))
		var reste := " ".join(ecrits.slice(n))
		for mot: String in mots:
			if not _existe(_ligne_de(mots[mot])):
				continue
			if Mots.simple(mot) == debut:
				return {"lignes": _lancer(_ligne_de(mots[mot]), reste)}
			if a_peu_pres and Mots.ressemblance(Mots.simple(mot), debut) >= Mots.PRESQUE_PAREIL:
				proches.append({"lignes": _lancer(_ligne_de(mots[mot]), reste)})
	return proches[0] if proches.size() == 1 else {}


# « squelette golem 3 », « arbaletrier », « arene vide » : les valeurs que la carte connaît.
static func _par_les_listes(arbre: SceneTree, g: Dictionary, suite: String) -> Dictionary:
	var ecrits := suite.split(" ", false)
	var nombre := ""
	if ecrits.size() > 1 and ecrits[-1].is_valid_int():
		nombre = " " + ecrits[-1]
		ecrits.remove_at(ecrits.size() - 1)
	var voulu := Mots.simple(" ".join(ecrits))
	var listes: Array = g.get("listes", []).filter(func(l: Array) -> bool: return _existe(l[1]))
	# Le nom exact d'abord, dans toutes : « arene » est un lieu, « arene_vide » un monde. Un autre
	# nom compte aussi : « cour » est le château, pas la cour de Garm.
	for liste: Array in listes:
		for valeur: Dictionary in _valeurs(arbre, liste[0]):
			if voulu in [Mots.simple(valeur["suite"]), Mots.simple(valeur["nom"])] + valeur.get("autres", []).map(func(nom: String) -> String: return Mots.simple(nom)):
				return {"lignes": ["%s %s%s" % [liste[1], valeur["suite"], nombre]]}
	for liste: Array in listes:
		var trouves := []
		for valeur: Dictionary in _valeurs(arbre, liste[0]):
			var id := Mots.simple(valeur["suite"])
			var nom := Mots.simple(valeur["nom"])
			if voulu.length() > 3 and (voulu in id.split(" ") or voulu in nom.split(" ") \
					or Mots.ressemblance(id, voulu) >= Mots.PRESQUE_PAREIL):
				trouves.append(valeur)
		if trouves.size() == 1:
			return {"lignes": ["%s %s%s" % [liste[1], trouves[0]["suite"], nombre]]}
		if trouves.size() > 1:
			return {"dit": "« %s » : lequel ?\n%s" % [suite, "\n".join(trouves.map(func(v: Dictionary) -> String:
				return "/%s %s%s : %s" % [g["id"], v["suite"], nombre, v["nom"]]))]}
	return {}


# « niveau 60 », « objet epee rare 2 », « retirer potion_vie 5 » : les mots dans le désordre.
# "" : autre chose.
static func _heros(suite: String) -> String:
	var ecrits := Array(suite.split(" ", false))
	var premier := Mots.simple(ecrits[0])
	if premier == "objet" and ecrits.size() > 1:
		return _objet(ecrits.slice(1))
	if premier.get_slice("=", 0) not in CARACTERES:
		return ""
	var paires := []
	while not ecrits.is_empty():
		var mot := Mots.simple(ecrits.pop_front())
		if "=" not in mot and not ecrits.is_empty() and mot in CARACTERES:
			mot += "=" + ecrits.pop_front()
		paires.append(mot)
	return "/heros " + " ".join(paires)


static func _objet(ecrits: Array) -> String:
	var reste := " %s " % Mots.simple(" ".join(ecrits).replace("=", " "))
	var plus := ""
	for rarete: Dictionary in Catalogue.lister_raretes():
		for nom: String in [Mots.simple(rarete["id"]), Mots.simple(rarete["nom"])]:
			if plus == "" and " %s " % nom in reste and (nom != "commun" or not " peu commun " in reste):
				plus = " rarete=" + rarete["id"]
				reste = reste.replace(" %s " % nom, " ")
	reste = reste.replace(" rarete ", " ").replace(" quantite ", " ")
	var niveau := RegEx.create_from_string(" niveau (\\d+) ").search(reste)
	if niveau != null:
		plus += " niveau=" + niveau.get_string(1)
		reste = reste.replace(niveau.get_string(), " ")
	var nombre := RegEx.create_from_string(" (\\d+) ").search(reste)
	if nombre != null:
		plus += " quantite=" + nombre.get_string(1)
		reste = reste.replace(nombre.get_string(), " ")
	var voulu := reste.strip_edges()
	var mieux := ["", 0.0]
	for objet: Dictionary in Catalogue.lister_objets():
		for nom: String in [Mots.simple(objet["id"]), Mots.simple(objet["nom"])]:
			var ressemble := Mots.ressemblance(nom, voulu)
			if ressemble > mieux[1]:
				mieux = [objet["id"], ressemble]
	# Trop loin : la commande d'avant dit elle-même les plus proches.
	return "/objet_donner %s%s" % [mieux[0] if mieux[1] >= Mots.PRESQUE_PAREIL else voulu.replace(" ", "_"), plus]


# --- Ce qu'on lit et clique --------------------------------------------------------------

static func _aide(arbre: SceneTree, suite: String) -> Dictionary:
	if suite == "":
		return {"dit": "\n".join(visibles().map(func(id: String) -> String: return "/%s : %s" % [id, phrase(id)])
			+ ["/aide technique : réglages, journal et outils"])}
	var voulu := Mots.simple(suite)
	if voulu == TECHNIQUE:
		return {"dit": "\n".join(techniques().map(func(nom: String) -> String:
			return "%s : %s" % [Aide.fiche_de("/" + nom).get("exemple", "/" + nom), Aide.description(nom)]))}
	if not groupe(voulu).is_empty() and _marche(groupe(voulu)):
		return {"dit": "%s\n%s" % [phrase(voulu), _choix(arbre, groupe(voulu))]}
	return {}  # « /aide combats » : les familles d'avant


## Les outils : ceux qui se disent « technique », et ceux que personne n'a rangés.
static func techniques() -> Array:
	return Aide.noms().filter(func(nom: String) -> bool:
		return nom != "aide" and Aide.marche_ici(nom) and not Aide.cachee(nom) and groupe_de(nom) in [TECHNIQUE, ""])


# Une ligne à cliquer par choix.
static func _choix(arbre: SceneTree, g: Dictionary) -> String:
	var lignes := []
	var tous: Dictionary = g.get("mots", {}).merged(_mots_ajoutes(g["id"]))
	for mot: String in tous:
		var ligne := _ligne_de(tous[mot])
		if _existe(ligne) and not Aide.cachee(_nom_de(ligne)):
			var dit: String = tous[mot][1] if tous[mot] is Array else Aide.description(_nom_de(ligne))
			lignes.append("/%s %s : %s" % [g["id"], mot, dit])
	for liste: Array in g.get("listes", []):
		if _existe(liste[1]):
			for valeur: Dictionary in _valeurs(arbre, liste[0]):
				if valeur["suite"] != "":
					lignes.append("/%s %s : %s" % [g["id"], valeur["suite"], valeur["nom"]])
	for exemple: Array in g.get("exemples", []):
		lignes.append("/%s %s : %s" % [g["id"], exemple[0], exemple[1]])
	return "\n".join(lignes) if not lignes.is_empty() else "/%s : %s" % [g["id"], g["nom"]]


# Un nom inconnu : l'exécuter s'il n'y a pas de doute, sinon proposer.
static func _deviner(arbre: SceneTree, nom: String, suite: String) -> Dictionary:
	# « /sauron », « /golem » : un mot d'un des douze.
	for g: Dictionary in groupes():
		if _marche(g) and not Mots.simple(nom) in ["", g["id"]]:
			for mot: String in g.get("mots", {}).merged(_mots_ajoutes(g["id"])):
				if Mots.simple(mot) == Mots.simple(nom):
					return _proposer(nom, ["/%s %s" % [g["id"], mot]])
	var notes := []
	for connu: String in visibles() + Aide.noms().filter(func(n: String) -> bool: return Aide.marche_ici(n) and not Aide.cachee(n)):
		notes.append([Mots.ressemblance(connu, nom), connu])
	notes.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if notes.is_empty() or notes[0][0] < Mots.RESSEMBLANCE_MIN:
		return {"dit": "La commande /%s n'existe pas. Il y a :\n%s" % [nom, _aide(arbre, "")["dit"]]}
	var meilleur: String = notes[0][1]
	var seconde: float = notes.filter(func(n: Array) -> bool: return n[1] != meilleur).map(
		func(n: Array) -> float: return n[0]).max() if notes.size() > 1 else 0.0
	if notes[0][0] >= Mots.PRESQUE_PAREIL and notes[0][0] > seconde and meilleur not in PRUDENCE:
		return traduire(arbre, "/%s %s" % [meilleur, suite]) if not groupe(meilleur).is_empty() \
			else {"lignes": [("/%s %s" % [meilleur, suite]).strip_edges()]}
	var proposes := []
	for note: Array in notes:
		var ligne := ("/%s %s" % [note[1], suite]).strip_edges()
		if note[0] >= Mots.RESSEMBLANCE_MIN and proposes.size() < 3 and ligne not in proposes:
			proposes.append(ligne)
	return _proposer(nom, proposes)


static func _proposer(nom: String, lignes: Array) -> Dictionary:
	return {"dit": "La commande /%s n'existe pas. Clique si c'est ce que tu voulais :\n%s" % [nom,
		"\n".join(lignes.map(func(l: String) -> String:
			var id := _nom_de(l)
			return "%s : %s" % [l, phrase(id) if not groupe(id).is_empty() else Aide.description(id)]))]}


# --- Outils -----------------------------------------------------------------------------

# Les « mots » que d'autres commandes ajoutent sous [param id], sur leur propre ligne.
static func _mots_ajoutes(id: String) -> Dictionary:
	var mots := {}
	for fiche: Dictionary in Aide.donnees()["commandes"].values():
		if fiche.get("groupe", "") == id:
			mots.merge(fiche.get("mots", {}))
	return mots


static func _ligne_de(valeur: Variant) -> String:
	return valeur[0] if valeur is Array else valeur


static func _nom_de(ligne: String) -> String:
	return ligne.get_slice(" ", 0).trim_prefix("/")


# Une des commandes de cette ligne marche sur la carte ouverte.
static func _existe(ligne: String) -> bool:
	return Array(ligne.split(" ; ", false)).any(func(l: String) -> bool:
		return _nom_de(l) == "print" or Aide.marche_ici(_nom_de(l)))


static func _lancer(modele: String, suite: String) -> Array:
	var lignes := []
	for morceau in modele.split(" ; ", false):
		if not _existe(morceau):
			continue
		var trou := _trou.search(morceau)
		if trou != null:
			morceau = morceau.replace(trou.get_string(), suite if suite != "" else trou.get_string(2))
		lignes.append(morceau.strip_edges())
	return lignes


static func _marche(g: Dictionary) -> bool:
	return _cibles(g).any(func(nom: String) -> bool: return nom == "print" or nom != "" and Aide.marche_ici(nom)) \
		or _mots_ajoutes(g["id"]).values().any(func(v: Variant) -> bool: return _existe(_ligne_de(v)))


static func _connue(nom: String) -> bool:
	return Commandes.existe(nom) or Aide.donnees()["commandes"].has(nom)


# Les mêmes listes que les boutons de F1.
static func _valeurs(arbre: SceneTree, sorte: String) -> Array:
	return (load("res://scripts/onglet_lancer.gd") as GDScript).valeurs(arbre, sorte)
