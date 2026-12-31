extends RefCounted
## =============================================================================
## joueurs.gd — La version des joueurs : rien de nos coulisses
## =============================================================================
## Un seul interrupteur : le repère « joueurs » (OS.has_feature), posé à l'export par
## outils/livraison/presets.cfg. Sans lui (chez nous, l'éditeur, les tests), rien ne change.
## Ce qui reste dehors est dans data/joueurs.json : des systèmes éteints partout (catalogue.gd),
## des nœuds retirés de la carte (main.gd), des options de lancement refusées (debug.gd).
## Nos outils, nos tests et nos documents ne sont même pas dans le paquet
## (outils/livraison/dehors.txt). Chaque retrait a sa ligne au journal de partie.

const CHEMIN := "res://scripts/bdd/data/joueurs.json"
## -1 : le repère du jeu ; 0 ou 1 : un test le force.
static var force := -1
static var _donnees := {}
## Les systèmes éteints au dernier chargement du catalogue, pour la ligne du journal.
static var eteints := PackedStringArray()


static func actif() -> bool:
	return OS.has_feature("joueurs") if force < 0 else force == 1


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		_donnees = lu if lu is Dictionary else {"_illisible": true}
	return _donnees


## Éteint les systèmes de coulisses dans [param systemes] (catalogue.gd, après tout le reste).
## Rend ceux qui étaient allumés.
static func eteindre(systemes: Dictionary) -> PackedStringArray:
	eteints = PackedStringArray()
	if not actif():
		return eteints
	for nom: String in donnees().get("systemes_eteints", []):
		if systemes.get(nom, false):
			eteints.append(nom)
		systemes[nom] = false
	return eteints


## Retire de [param carte] les nœuds de coulisses, avant leur _ready. Une ligne au journal.
static func retirer_coulisses(carte: Node) -> PackedStringArray:
	var retires := PackedStringArray()
	if not actif():
		return retires
	for chemin: String in donnees().get("noeuds_retires", []):
		if carte.has_node(chemin):
			carte.get_node(chemin).free()
			retires.append(chemin)
	var debug := carte.get_node_or_null("/root/Debug")
	if debug:
		debug.noter("livraison", "version des joueurs, carte %s : retirés %s ; systèmes éteints %s" % [carte.name,
			", ".join(retires) if not retires.is_empty() else "rien",
			", ".join(eteints) if not eteints.is_empty() else "aucun"])
	return retires


## Les catégories du journal de partie, sans celles que la version des joueurs n'écrit pas : « arbre »
## nommerait chaque nœud de la carte, même ce que le joueur n'a pas encore trouvé.
static func categories_du_journal(categories: Array[String]) -> Array[String]:
	if not actif():
		return categories
	var retirees: Array = donnees().get("journal_categories_retirees", [])
	var gardees: Array[String] = []
	for c in categories:
		if not c in retirees and not (c in ["tout", "all"] and not retirees.is_empty()):
			gardees.append(c)
	return gardees


## Les cartes (cartes.gd), avec le nom et le texte écrits pour un joueur (« accueil », « cartes »).
static func cartes(toutes: Dictionary) -> Dictionary:
	if not actif():
		return toutes
	var textes: Dictionary = donnees().get("accueil", {}).get("cartes", {})
	var siennes := {}
	for carte: String in toutes:
		siennes[carte] = (toutes[carte] as Dictionary).merged(textes.get(carte, {}), true)
	return siennes


## Où mène le train (gare.json), avec les mots écrits pour un joueur (« train »).
static func destinations(toutes: Array) -> Array:
	if not actif():
		return toutes
	var textes: Dictionary = donnees().get("train", {})
	return toutes.map(func(d: Dictionary) -> Dictionary: return d.merged(textes.get(d["carte"], {}), true))


## Les thèmes de l'écran des touches (touches.json), sans les actions de nos coulisses.
static func themes_des_touches(themes: Array) -> Array:
	if not actif():
		return themes
	var retirees: Array = donnees().get("touches_retirees", [])
	var titres: Dictionary = donnees().get("titres_des_touches", {})
	var gardes := []
	for theme: Dictionary in themes:
		var copie := theme.duplicate(true)
		copie["actions"] = copie["actions"].filter(func(a: Array) -> bool: return not a[0] in retirees)
		copie["titre"] = titres.get(copie["id"], copie["titre"])
		if not copie["actions"].is_empty():
			gardes.append(copie)
	return gardes


## Vrai si le montreur de l'arène montre [param modele] (montrer.json) à ce joueur : seulement ce que
## l'histoire lui a déjà demandé d'aller voir (« montreur »). Chez nous, tout.
static func montreur_montre(modele: String, quetes: GestionnaireQuetes) -> bool:
	if not actif():
		return true
	var permis: Dictionary = donnees().get("montreur", {})
	if not permis.has(modele):
		return false
	var quete := quetes.obtenir_quete("histoire_" + str(permis[modele]))
	return permis[modele] == "" or quete != null and quete.statut != EtatQuete.Statut.NON_COMMENCEE


## Faux si [param option] est refusée dans la version des joueurs.
static func option_permise(option: String) -> bool:
	return not (actif() and option in donnees().get("options_refusees", []))
