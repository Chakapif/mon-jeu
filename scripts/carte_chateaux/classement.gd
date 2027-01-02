extends RefCounted
## =============================================================================
## classement.gd — Ce que la carte des châteaux montre : le classement de la galerie, le paquet de modèles
## =============================================================================
## La galerie calcule les places et les notes, et les écrit dans notes-courantes.json. On le lit une fois, à
## l'ouverture : rien ne bouge pendant qu'on marche, et rien n'est calculé ici.
## Le paquet (presentation.json, « paquet ») apporte les modèles, déjà importés par Godot. Il n'est pas dans le
## dépôt ; il est ouvert sans jamais remplacer un fichier du jeu.
## Montrés : ceux que la galerie marque « sept » (7 et plus) ou « pris », qui sont dans le paquet et ont leur ligne
## dans presentation.json.

const RACINE := "res://carte_chateaux/"

## Où chercher le paquet et le classement ; vide : à côté du programme, puis dans le dossier des parties. Un test met le sien.
static var dossiers: Array[String] = []
## Un test met le sien.
static var reglages := "res://scripts/bdd/data/mondes/chateaux/presentation.json"

var presentation: Dictionary
var rangees: Array[Dictionary] = []   # {cle, sorte, titre, ecart_m, devant_m, total, modeles: [fiche]}
var manque := ""                      # ce qui empêche de montrer, en une phrase ; "" : tout va bien
var heure := ""                       # celle du classement lu
var ecartes := PackedStringArray()    # pas montrés, avec la raison


func _init() -> void:
	presentation = _lire(reglages)
	var tailles := _ouvrir_le_paquet()
	var lu := _lire(_trouver(presentation["classement"]))
	heure = str(lu.get("heure", ""))
	if tailles.is_empty():
		manque = "Les modèles ne sont pas là : il manque le fichier « %s »." % presentation["paquet"]
	elif not lu.get("rangees") is Dictionary:
		manque = "Le classement de la galerie n'est pas là : il manque le fichier « %s »." % presentation["classement"]
	if manque != "":
		return
	for voulue: Dictionary in presentation["rangees"]:
		var sienne = lu["rangees"].get(voulue["cle"])
		if sienne is Dictionary and sienne.get("modeles") is Array:
			_ranger(voulue, sienne, tailles)
	if rangees.is_empty():
		manque = "Aucun modèle du paquet n'est dans le classement."


func _ranger(voulue: Dictionary, sienne: Dictionary, tailles: Dictionary) -> void:
	var rangee := voulue.merged({"titre": str(sienne.get("titre", voulue["cle"])), "total": sienne["modeles"].size(), "modeles": []})
	for modele: Variant in sienne["modeles"]:
		if not modele is Dictionary or not modele.has_all(["id", "nom", "place"]) or not (modele.get("sept", false) or modele.get("pris", false)):
			continue
		var id := str(modele["id"])
		var sa_ligne: Dictionary = presentation["modeles"].get(id, {})
		if not tailles.has(id) or sa_ligne.is_empty():
			ecartes.append("%s (%s)" % [modele["nom"], "pas dans le paquet" if not tailles.has(id) else "pas de ligne dans presentation.json"])
			continue
		var boite: Dictionary = tailles[id]
		var fiche: Dictionary = modele.merged(sa_ligne)
		fiche["rangee"] = voulue["cle"]
		fiche["sorte"] = voulue["sorte"]
		fiche["titre_rangee"] = rangee["titre"]
		fiche["total"] = rangee["total"]
		fiche["echelle"] = float(sa_ligne["hauteur_m"]) / maxf(float(boite["taille"][1]), 0.001)
		fiche["bas"] = _vecteur(boite["bas"])
		fiche["taille"] = _vecteur(boite["taille"]) * float(fiche["echelle"])
		fiche["loin"] = tailles.has(id + "-loin")
		fiche["triangles"] = int(boite.get("triangles", 0))
		fiche["images_mo"] = float(boite.get("images_mo", 0.0))
		rangee["modeles"].append(fiche)
	if rangee["modeles"].is_empty():
		return
	rangee["modeles"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["place"]) < float(b["place"]))
	rangees.append(rangee)


static func chemin(id: String) -> String:
	return RACINE + "%s/%s.gltf" % [id, id]


static func _vecteur(trois: Array) -> Vector3:
	return Vector3(trois[0], trois[1], trois[2])


static func _lire(fichier: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(fichier)) if fichier != "" and FileAccess.file_exists(fichier) else null
	return lu if lu is Dictionary else {}


static func _trouver(nom: String) -> String:
	var ou: Array[String] = dossiers
	if ou.is_empty():
		ou = [OS.get_executable_path().get_base_dir(), OS.get_user_data_dir()]
	for dossier in ou:
		if FileAccess.file_exists(dossier.path_join(nom)):
			return dossier.path_join(nom)
	return ""


# Les tailles des modèles du paquet, {} s'il n'est pas là. Ouvert une seule fois par lancement.
func _ouvrir_le_paquet() -> Dictionary:
	var liste := RACINE + "modeles.json"
	if not FileAccess.file_exists(liste):
		var fichier := _trouver(presentation["paquet"])
		if fichier == "" or not ProjectSettings.load_resource_pack(fichier, false):
			return {}
	return _lire(liste)
