extends RefCounted
## =============================================================================
## modeles_a_noter.gd — La liste des modèles à noter, et le paquet facultatif qui l'allonge
## =============================================================================
## Deux listes de même forme, faites par outils/modeles_a_noter/fabriquer.py :
##   data/modeles_a_noter.json          les modèles du jeu, toujours là
##   res://modeles_a_noter/liste.json   ceux de « Skydown-modeles.pck », un fichier facultatif posé à côté du
##                                      programme, ou dans le dossier des parties
## Le paquet est ouvert par Godot (load_resource_pack), sans jamais remplacer un fichier du jeu. Seul ce qui
## est dans son dossier se lit. Une ligne : {"id", "nom", "auteur", "licence", "page", "categorie", "tour", "chemin"}.
## « id » est le nom stable : il ne change jamais, même si le fichier change de place.
## L'ordre : « tour » d'abord (1 passe avant 2), puis au hasard, le même hasard pour un même joueur (sa
## graine). Un modèle ajouté plus tard se glisse dans la liste sans déplacer les autres.

const LISTE := "res://scripts/bdd/data/modeles_a_noter.json"
const DEDANS := "res://modeles_a_noter/"
const CHAMPS := ["id", "nom", "auteur", "licence", "categorie", "tour", "chemin"]

## Un test le remplace. Vide : à côté du programme, puis dans le dossier des parties.
static var dossiers: Array[String] = []
static var _ouvert := ""         # le paquet chargé dans ce lancement : Godot ne sait pas le refermer

var modeles: Array[Dictionary] = []
var categories: Array[String] = []   # celles qui ont au moins un modèle, dans l'ordre des données
var paquet := ""                     # le fichier ouvert, "" s'il n'y est pas
var nom_du_paquet := ""
var dans_le_paquet := 0              # combien il en apporte, d'après nos données


func _init(graine: int) -> void:
	var lu := _lire(LISTE)
	var fiche: Dictionary = lu.get("paquet", {})
	nom_du_paquet = str(fiche.get("fichier", ""))
	dans_le_paquet = int(fiche.get("modeles", 0))
	paquet = _ouvrir_le_paquet(nom_du_paquet)
	var vus := {}
	for modele: Dictionary in _bons(lu, "res://assets/"):
		if ResourceLoader.exists(modele["chemin"]):
			vus[modele["id"]] = modele
	if paquet != "":
		for modele: Dictionary in _bons(_lire(DEDANS + "liste.json"), DEDANS):
			if not vus.has(modele["id"]):
				vus[modele["id"]] = modele
	modeles.assign(vus.values())
	ranger(modeles, graine)
	var presentes := {}
	for modele in modeles:
		presentes[modele["categorie"]] = true
	for categorie: String in lu.get("categories", []) + presentes.keys():
		if presentes.has(categorie) and not categorie in categories:
			categories.append(categorie)


## Fonction pure : le même ordre pour la même graine.
static func ranger(liste: Array[Dictionary], graine: int) -> void:
	var places := {}
	for modele in liste:
		places[modele["id"]] = ("%d/%s" % [graine, modele["id"]]).md5_text()
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["tour"] < b["tour"] if a["tour"] != b["tour"] else places[a["id"]] < places[b["id"]])


static func _lire(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null
	return lu if lu is Dictionary else {}


static func _bons(liste: Dictionary, racine: String) -> Array:
	var tous = liste.get("modeles", [])
	return tous.filter(func(m: Variant) -> bool:
		return m is Dictionary and m.has_all(CHAMPS) and str(m["chemin"]).begins_with(racine) and not ".." in str(m["chemin"])) \
		if tous is Array else []


static func _ouvrir_le_paquet(nom: String) -> String:
	if _ouvert != "" or nom == "":
		return _ouvert
	var ou: Array[String] = dossiers
	if ou.is_empty():
		ou = [OS.get_executable_path().get_base_dir(), OS.get_user_data_dir()]
	for dossier in ou:
		var chemin := dossier.path_join(nom)
		if FileAccess.file_exists(chemin) and ProjectSettings.load_resource_pack(chemin, false):
			_ouvert = chemin
			break
	return _ouvert
