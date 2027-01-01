extends RefCounted
## La liste fermée des commandes d'essai : celles qu'on tape dans le terminal, et
## celles que l'assistant demande par la porte (porte_mcp.gd). Chaque système ajoute
## la sienne avec ajouter(), sans toucher ni au terminal ni à la porte.
##
## Sans [param fiche], la fonction reçoit les mots tapés (PackedStringArray) et
## renvoie la phrase à afficher.
## Avec une fiche, elle reçoit un Dictionary déjà vérifié et renvoie reponse().
##   "parametres" : {nom: {"type", "description", "min", "max", "parmi", "defaut"}}
##                  type : "entier", "nombre", "texte" ou "booleen" ; sans "defaut",
##                  le paramètre est obligatoire ; "reste" : true sur le dernier, il prend
##                  au terminal toute la fin de la ligne
##   "lecture"    : true si elle ne change rien
##   "hors_partie": true si elle change autre chose que la partie (le chat, une liste)
##   "chat"       : false si elle ne se tape pas dans le terminal
##   "lire"       : une fonction qui range elle-même les mots tapés, si l'ordre ne suffit pas
## Au terminal : "/nom 3 loin" dans l'ordre des paramètres, ou "/nom rayon=3".

const TEXTE_MAX := 500

static var _table := {}
## Combien de commandes qui peuvent changer la partie ont été lancées, du terminal ou de la
## porte, depuis le lancement du jeu. Ce qui veut savoir si une commande a servi pendant un
## moment (temoin_du_combat.gd) compare deux relevés.
static var lancees := 0
static var _refusee := false  # voir refuser()


static func ajouter(nom: String, description: String, fonction: Callable, fiche := {}) -> void:
	_table[nom] = {"description": description, "fonction": fonction, "fiche": fiche}


## Ce que renvoie une commande qui a une fiche. [param donnees] : le détail, pour
## qui n'a pas l'écran sous les yeux.
static func reponse(ok: bool, texte: String, donnees := {}) -> Dictionary:
	return {"ok": ok, "texte": texte, "donnees": donnees}


## Pour une commande sans fiche qui n'a rien fait : elle renvoie sa phrase à travers cette
## fonction, et l'assistant sait que c'est un refus. Au terminal, rien ne change.
static func refuser(texte: String) -> String:
	_refusee = true
	return texte


static func lister() -> Array:
	return commencant_par("").map(decrire)


## Ce qu'elle demande, {} si elle ne déclare rien.
static func parametres(nom: String) -> Dictionary:
	return _table[nom]["fiche"].get("parametres", {}) if _table.has(nom) else {}


static func decrire(nom: String) -> String:
	return "/%s : %s" % [nom, _table[nom]["description"]]


static func description(nom: String) -> String:
	return _table[nom]["description"]


## La commande part avec la carte qui l'a ajoutée.
static func oublier(nom: String) -> void:
	_table.erase(nom)


static func existe(nom: String) -> bool:
	return _table.has(nom)


## Faux si personne ne l'a ajoutée, ou si le système qui l'a fait est parti avec sa carte.
static func a_une_fonction(nom: String) -> bool:
	return _table.has(nom) and _table[nom]["fonction"].is_valid()


## Les noms de commandes qui commencent par [param debut], dans l'ordre.
static func commencant_par(debut: String) -> Array:
	var noms := _table.keys().filter(func(nom: String) -> bool:
		return nom.begins_with(debut.to_lower()) and _table[nom]["fiche"].get("chat", true))
	noms.sort()
	return noms


## Exécute une ligne "/nom arguments". Renvoie toujours une phrase.
static func executer(ligne: String) -> String:
	ligne = bonne_ecriture(ligne)
	var mots := ligne.substr(1).split(" ", false)
	if mots.is_empty() or not _table.has(mots[0].to_lower()):
		return "Commande inconnue : %s (/aide liste les commandes)" % ligne
	var fonction: Callable = _table[mots[0].to_lower()]["fonction"]
	if not fonction.is_valid():
		return "Commande indisponible : %s" % ligne
	var nom := mots[0].to_lower()
	mots.remove_at(0)
	_compter(nom)
	var fiche: Dictionary = _table[nom]["fiche"]
	if fiche.is_empty():
		return str(fonction.call(mots))
	if not fiche.get("chat", true):
		return "Commande réservée à l'assistant : /%s" % nom
	var recus: Dictionary = fiche["lire"].call(mots) if fiche.has("lire") else _parametres_tapes(mots, fiche["parametres"])
	var refus := _verifier(fiche["parametres"], recus)
	return refus if refus != "" else fonction.call(recus)["texte"]


## « /histoire passer » pour « /histoire_passer » : l'espace vaut le trait, si cette commande existe.
static func bonne_ecriture(ligne: String) -> String:
	var mots := ligne.strip_edges().split(" ", false)
	if mots.size() < 2 or mots[0].to_lower() != "/histoire" or not _table.has("histoire_" + mots[1].to_lower()):
		return ligne
	return " ".join(PackedStringArray(["/histoire_" + mots[1].to_lower()]) + mots.slice(2))


## --- Pour l'assistant -------------------------------------------------------

## Ce que la porte annonce : une entrée par commande qui peut être demandée.
static func annoncer() -> Array:
	var liste := []
	for nom: String in _table:
		var fiche: Dictionary = _table[nom]["fiche"]
		if _table[nom]["fonction"].is_valid() and nom != "aide":
			liste.append({"nom": nom, "description": _table[nom]["description"],
				"lecture": fiche.get("lecture", false),
				"parametres": fiche.get("parametres", MOTS)})
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["nom"] < b["nom"])
	return liste


# /aide ne fait que lire.
static func _compter(nom: String) -> void:
	if nom != "aide" and change_la_partie(nom):
		lancees += 1


## Vrai si [param nom] peut changer la partie. Une commande sans fiche : dans le doute, oui.
static func change_la_partie(nom: String) -> bool:
	var fiche: Dictionary = _table[nom]["fiche"]
	return not fiche.get("lecture", false) and not fiche.get("hors_partie", false)


## Pourquoi cette demande serait refusée, "" si elle est bonne. Complète
## [param recus] avec les valeurs par défaut.
static func refus_de(nom: String, recus: Dictionary) -> String:
	if not _table.has(nom) or not _table[nom]["fonction"].is_valid():
		return "Action inconnue : %s" % nom
	return _verifier(_table[nom]["fiche"].get("parametres", MOTS), recus)


## Exécute une demande acceptée par refus_de(). À attendre (await) : une capture
## prend plusieurs images.
static func appeler(nom: String, recus: Dictionary) -> Dictionary:
	var fonction: Callable = _table[nom]["fonction"]
	_compter(nom)
	if not _table[nom]["fiche"].is_empty():
		return await fonction.call(recus)
	_refusee = false
	var texte := str(fonction.call(recus["mots"].split(" ", false)))
	return reponse(not _refusee, texte)


# Une commande sans fiche, vue de l'assistant : tout ce qu'on taperait à la suite.
const MOTS := {"mots": {"type": "texte", "defaut": "", "description": "ce qu'on taperait après la commande"}}


# "3 loin" dans l'ordre des paramètres, "rayon=3" par leur nom.
static func _parametres_tapes(mots: PackedStringArray, parametres: Dictionary) -> Dictionary:
	var noms := parametres.keys()
	var recus := {}
	var rang := 0
	for i in mots.size():
		var mot := mots[i]
		var egal := mot.find("=")
		if egal > 0 and mot.left(egal) in noms:
			recus[mot.left(egal)] = mot.substr(egal + 1)
		elif rang < noms.size() and parametres[noms[rang]].get("reste", false):
			recus[noms[rang]] = " ".join(mots.slice(i))
			break
		else:
			recus[noms[rang] if rang < noms.size() else mot] = mot
			rang += 1
	return recus


# Convertit et contrôle chaque valeur sur place. Rien n'est deviné : au moindre
# doute, la commande n'est pas exécutée.
static func _verifier(parametres: Dictionary, recus: Dictionary) -> String:
	for nom in recus:
		if not parametres.has(nom):
			return "Paramètre inconnu : %s (attendus : %s)" % [nom, ", ".join(parametres.keys())]
	for nom: String in parametres:
		var regle: Dictionary = parametres[nom]
		if recus.get(nom) == null:
			if not regle.has("defaut"):
				return "Il manque « %s » : %s" % [nom, regle["description"]]
			recus[nom] = regle["defaut"]
			continue
		var valeur = _convertir(recus[nom], regle["type"])
		if valeur == null:
			return "« %s » attend : %s" % [nom, regle["type"]]
		if regle.has("min") and valeur < regle["min"] or regle.has("max") and valeur > regle["max"]:
			return "« %s » va de %s à %s" % [nom, regle.get("min", "…"), regle.get("max", "…")]
		if regle.has("parmi") and valeur not in regle["parmi"]:
			return "« %s » : %s" % [nom, " ou ".join(regle["parmi"])]
		recus[nom] = valeur
	return ""


# Du JSON (tous les nombres y sont à virgule) ou un mot tapé. null si ça ne va pas.
static func _convertir(valeur: Variant, type: String) -> Variant:
	var texte := str(valeur)
	match type:
		"entier":
			if valeur is String:
				return int(texte) if texte.is_valid_int() and texte.length() < 16 else null
			var entier: bool = (valeur is float or valeur is int) and is_finite(valeur) \
				and valeur == floorf(valeur) and absf(valeur) < 1e15
			return int(valeur) if entier else null
		"nombre":
			if valeur is String:
				return float(texte) if texte.is_valid_float() and is_finite(float(texte)) else null
			return float(valeur) if (valeur is float or valeur is int) and is_finite(valeur) else null
		"texte":
			return valeur if valeur is String and valeur.length() <= TEXTE_MAX else null
		"booleen":
			if valeur is bool:
				return valeur
			return {"oui": true, "non": false}.get(texte.to_lower())
	return null


## Le commentaire si la ligne demande une capture, null si c'est autre chose.
## "/p" et "/print", avec les fautes de frappe faites en plein combat : un mot
## qui commence par "/print", ou "print" précédé d'un seul signe ("-print").
static func commentaire_de_capture(ligne: String) -> Variant:
	var mot := ligne.get_slice(" ", 0).to_lower()
	var signe := mot.left(1)
	# Une lettre change en majuscule ; un signe, non.
	var faute := mot.substr(1) == "print" and signe == signe.to_upper() and not signe.is_valid_int()
	if mot == "/p" or mot.begins_with("/print") or faute:
		return ligne.substr(mot.length()).strip_edges()
	return null
