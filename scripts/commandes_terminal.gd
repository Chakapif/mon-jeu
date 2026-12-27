extends RefCounted
## Table des commandes du terminal de test. Chaque système ajoute la sienne avec
## ajouter(), sans toucher au terminal. La fonction reçoit les arguments
## (PackedStringArray) et renvoie la phrase à afficher.

static var _table := {}


static func ajouter(nom: String, description: String, fonction: Callable) -> void:
	_table[nom] = {"description": description, "fonction": fonction}


static func lister() -> Array:
	var noms := _table.keys()
	noms.sort()
	return noms.map(func(nom): return "/%s : %s" % [nom, _table[nom]["description"]])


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
