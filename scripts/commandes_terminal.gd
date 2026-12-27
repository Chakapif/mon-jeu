extends RefCounted
## Table des commandes du terminal de test. Chaque système ajoute la sienne avec
## ajouter(), sans toucher au terminal. La fonction reçoit les arguments
## (PackedStringArray) et renvoie la phrase à afficher.

static var _table := {}


static func ajouter(nom: String, description: String, fonction: Callable) -> void:
	_table[nom] = {"description": description, "fonction": fonction}


static func lister() -> Array:
	return commencant_par("").map(decrire)


static func decrire(nom: String) -> String:
	return "/%s : %s" % [nom, _table[nom]["description"]]


## Les noms de commandes qui commencent par [param debut], dans l'ordre.
static func commencant_par(debut: String) -> Array:
	var noms := _table.keys().filter(func(nom: String) -> bool: return nom.begins_with(debut.to_lower()))
	noms.sort()
	return noms


## Exécute une ligne "/nom arguments". Renvoie toujours une phrase.
static func executer(ligne: String) -> String:
	var mots := ligne.substr(1).split(" ", false)
	if mots.is_empty() or not _table.has(mots[0].to_lower()):
		return "Commande inconnue : %s (/aide liste les commandes)" % ligne
	var fonction: Callable = _table[mots[0].to_lower()]["fonction"]
	if not fonction.is_valid():
		return "Commande indisponible : %s" % ligne
	mots.remove_at(0)
	return str(fonction.call(mots))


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
