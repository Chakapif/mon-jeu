extends RefCounted
## =============================================================================
## modeles_a_noter.gd — La liste des modèles à noter, et le paquet facultatif qui l'allonge
## =============================================================================
## Deux listes de même forme, faites par outils/modeles_a_noter/fabriquer.py :
##   data/modeles_a_noter.json          les modèles du jeu, toujours là
##   res://modeles_a_noter/liste.json   ceux de « Skydown-modeles.pck », un fichier facultatif posé à côté du
##                                      programme, ou dans le dossier des parties
## Le paquet est ouvert par Godot (load_resource_pack), sans jamais remplacer un fichier du jeu. Seul ce qui
## est dans son dossier se lit. Une ligne : {"id", "nom", "auteur", "licence", "page", "categorie", "tour", "chemin"},
## et « quete » pour un boss : la quête de l'histoire où on le rencontre ; avant, il reste caché aux joueurs.
## « id » est le nom stable : il ne change jamais, même si le fichier change de place.
## L'ordre : « tour » d'abord (1 passe avant 2), puis au hasard, le même hasard pour un même joueur (sa
## graine). Un modèle ajouté plus tard se glisse dans la liste sans déplacer les autres.
## Les petites images sont faites d'avance (outils/modeles_a_noter/vignettes.gd) : une planche pour le jeu, dans
## l'ordre de sa liste ; un fichier par modèle dans le paquet.

const LISTE := "res://scripts/bdd/data/modeles_a_noter.json"
const PLANCHE := "res://assets/interface/modeles_a_noter.webp"
const DEDANS := "res://modeles_a_noter/"
const CHAMPS := ["id", "nom", "auteur", "licence", "categorie", "tour", "chemin"]
const VIGNETTE := Vector2i(80, 60)
const COLONNES := 24

## Un test le remplace. Vide : à côté du programme, puis dans le dossier des parties.
static var dossiers: Array[String] = []
static var _ouvert := ""         # le paquet chargé dans ce lancement : Godot ne sait pas le refermer

var modeles: Array[Dictionary] = []
var familles: Array[String] = []     # celles qui ont au moins un modèle, dans l'ordre des données
var caches := 0                      # les boss pas encore rencontrés
var paquet := ""                     # le fichier ouvert, "" s'il n'y est pas
var nom_du_paquet := ""
var dans_le_paquet := 0              # combien il en apporte, d'après nos données

var _planche: Texture2D
var _images := {}


## [param vues] : les quêtes finies, {nom: vrai} ; null, rien n'est caché.
func _init(graine: int, vues: Variant = null) -> void:
	var lu := _lire(LISTE)
	var fiche: Dictionary = lu.get("paquet", {})
	nom_du_paquet = str(fiche.get("fichier", ""))
	dans_le_paquet = int(fiche.get("modeles", 0))
	paquet = _ouvrir_le_paquet(nom_du_paquet)
	var vus := {}
	var case := 0
	for modele: Dictionary in _bons(lu, "res://assets/"):
		modele["case"] = case
		case += 1
		if ResourceLoader.exists(modele["chemin"]):
			vus[modele["id"]] = modele
	if paquet != "":
		for modele: Dictionary in _bons(_lire(DEDANS + "liste.json"), DEDANS):
			if not vus.has(modele["id"]):
				vus[modele["id"]] = modele
	for modele: Dictionary in vus.values():
		if vues != null and modele.has("quete") and not vues.has(modele["quete"]):
			caches += 1
		else:
			modeles.append(modele)
	ranger(modeles, graine)
	var presentes := {}
	for modele in modeles:
		presentes[modele["categorie"]] = true
	for famille: String in lu.get("categories", []) + presentes.keys():
		if presentes.has(famille) and not famille in familles:
			familles.append(famille)


## Fonction pure : le même ordre pour la même graine.
static func ranger(liste: Array[Dictionary], graine: int) -> void:
	var places := {}
	for modele in liste:
		places[modele["id"]] = ("%d/%s" % [graine, modele["id"]]).md5_text()
	liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["tour"] < b["tour"] if a["tour"] != b["tour"] else places[a["id"]] < places[b["id"]])


## Sa petite image, ou null. Lue une seule fois.
func vignette(modele: Dictionary) -> Texture2D:
	var id: String = modele["id"]
	if _images.has(id):
		return _images[id]
	var image: Texture2D = null
	if modele.has("case"):
		if _planche == null and ResourceLoader.exists(PLANCHE):
			_planche = load(PLANCHE)
		if _planche != null:
			var case: int = modele["case"]
			var coupe := AtlasTexture.new()
			coupe.atlas = _planche
			coupe.region = Rect2(Vector2i(case % COLONNES, case / COLONNES) * VIGNETTE, VIGNETTE)
			image = coupe
	else:
		var chemin: String = DEDANS + "v/" + str(modele["chemin"]).get_file().get_slice(".", 0) + ".webp"
		var lue := Image.new()
		if FileAccess.file_exists(chemin) and lue.load_webp_from_buffer(FileAccess.get_file_as_bytes(chemin)) == OK:
			image = ImageTexture.create_from_image(lue)
	_images[id] = image
	return image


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
