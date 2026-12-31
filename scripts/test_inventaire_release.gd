extends SceneTree
## =============================================================================
## test_inventaire_release.gd — Tout ce qui est fait est dans l'inventaire, et s'atteint
## =============================================================================
##   godot --headless --path . -s res://scripts/test_inventaire_release.gd
## Sans scène. L'inventaire (outils/inventaire_release/inventaire.json) : chaque monde, lieu,
## scène de monde et ennemi des données y a sa ligne ; chaque accès par une quête vise une des
## dix-huit ; chaque état est connu. Le vérificateur complet (toutes les familles, les lignes réservées,
## les disparus) est outils/inventaire_release/verifier.py, sans Godot : ce test en reprend
## le cœur pour la file des essais.

const Recit := preload("res://scripts/histoire/recit.gd")

const INVENTAIRE := "res://outils/inventaire_release/inventaire.json"
const ETATS := ["dans l'histoire", "à mettre dans l'histoire", "partout", "technique", "réservé", "refusé",
	"outil d'essai", "à réunir", "plus tard", "hors de la release", "à vérifier"]

var _nb_tests := 0
var _nb_echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	print("=== Tests de l'inventaire de la release ===")
	Catalogue.choisir_reglages("essai")
	var choses: Array = (JSON.parse_string(FileAccess.get_file_as_string(INVENTAIRE)) as Dictionary)["choses"]
	_tester_les_lignes(choses)
	_tester_rien_ne_manque(choses)
	Catalogue.choisir_reglages("")
	print("Bilan : %d / %d tests réussis" % [_nb_tests - _nb_echecs, _nb_tests])
	quit(1 if _nb_echecs > 0 else 0)


func _verifier(condition: bool, intitule: String) -> void:
	_nb_tests += 1
	if not condition:
		_nb_echecs += 1
	print("[OK]    " if condition else "[ECHEC] ", intitule)


func _tester_les_lignes(choses: Array) -> void:
	print("\n-- Les lignes --")
	var ids := {}
	var fautes: Array[String] = []
	var compte := {}
	for chose: Dictionary in choses:
		var id := str(chose.get("id", ""))
		var etat := str(chose.get("etat", ""))
		if id == "" or str(chose.get("nom", "")) == "" or str(chose.get("genre", "")) == "":
			fautes.append("%s : genre, id et nom" % id)
		if ids.has(id):
			fautes.append("%s : deux fois" % id)
		ids[id] = true
		if not etat in ETATS:
			fautes.append("%s : état inconnu « %s »" % [id, etat])
		var quete := str(chose.get("quete", ""))
		if quete != "" and Recit.trouver(quete.trim_suffix(".0")).is_empty():
			fautes.append("%s : la quête %s n'existe pas" % [id, quete])
		if etat == "dans l'histoire" and quete == "":
			fautes.append("%s : dans l'histoire, sans quête" % id)
		compte[etat] = int(compte.get(etat, 0)) + 1
	print("        %d choses : %s" % [choses.size(), compte])
	_verifier(choses.size() > 100 and fautes.is_empty(), "chaque ligne a son genre, son nom, un état connu ; une quête qui existe (%s)" % [fautes])


## Les noms qu'on trouve dans les données : chacun est une ligne, ou ce qu'une ligne « couvre ».
func _tester_rien_ne_manque(choses: Array) -> void:
	print("\n-- Rien ne manque --")
	var connus := {}
	for chose: Dictionary in choses:
		connus[str(chose["id"])] = true
		for autre: Variant in chose.get("couvre", []):
			connus[str(autre)] = true
	var data := "res://scripts/bdd/data/"
	var cherches := {}
	for nom: String in (JSON.parse_string(FileAccess.get_file_as_string(data + "mondes.json")) as Dictionary):
		if not nom.begins_with("_"):
			cherches["monde:" + nom] = "mondes.json"
	for dossier: String in ["res://scenes/mondes", "res://scenes/lieux"]:
		for fichier: String in DirAccess.get_files_at(dossier):
			if fichier.ends_with(".tscn"):
				cherches[("scene_monde:" if dossier.ends_with("mondes") else "scene_lieu:") + fichier.get_basename()] = dossier.get_file()
	for fichier: String in DirAccess.get_files_at(data + "lieux_vivants"):
		if fichier.ends_with(".json") and fichier != "commun.json":
			cherches["lieu:" + fichier.get_basename()] = "lieux_vivants"
	for pnj: Variant in JSON.parse_string(FileAccess.get_file_as_string(data + "pnjs.json")):
		if pnj is Dictionary and pnj.has("id"):
			cherches["pnj:" + str(pnj["id"])] = "pnjs.json"
	var manquent: Array[String] = []
	for nom: String in cherches:
		if not connus.has(nom):
			manquent.append("%s (%s)" % [nom, cherches[nom]])
	print("        %d noms cherchés dans les données" % cherches.size())
	_verifier(cherches.size() > 50 and manquent.is_empty(), "chaque monde, lieu, scène de monde et ennemi des données est dans l'inventaire : %s" % [manquent])
