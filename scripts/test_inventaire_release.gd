extends SceneTree
## =============================================================================
## test_inventaire_release.gd — Tout ce qui est fait est dans l'inventaire, et s'atteint
## =============================================================================
##   godot --headless --path . -s res://scripts/test_inventaire_release.gd
## Sans scène. L'inventaire (outils/inventaire_release/inventaire.json) : chaque monde, lieu,
## scène de monde et ennemi des données y a sa ligne ; chaque accès par une quête vise une des
## dix-huit ; ce qui n'a aucun accès dit le lien proposé. Puis chaque rumeur qui relie une chose
## que l'histoire ne cite pas : le personnage la dit pendant sa quête, et c'est au journal
## (« dit : <qui> : … »).

const Joueur := preload("res://scripts/joueur.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Deroulement := preload("res://scripts/histoire/deroulement.gd")

const INVENTAIRE := "res://outils/inventaire_release/inventaire.json"
const ACCES := ["depart", "pied", "portail", "marchand", "niveau", "hasard", "mort", "aucun", "dehors"]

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
	_tester_les_rumeurs(choses)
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
		var acces := str(chose.get("acces", ""))
		if id == "" or str(chose.get("nom", "")) == "" or str(chose.get("genre", "")) == "":
			fautes.append("%s : genre, id et nom" % id)
		if ids.has(id):
			fautes.append("%s : deux fois" % id)
		ids[id] = true
		if acces.begins_with("quete:"):
			var n := int(acces.trim_prefix("quete:"))
			if Recit.par_numero(n).is_empty():
				fautes.append("%s : la quête %d n'existe pas" % [id, n])
			acces = "quete"
		elif not acces in ACCES:
			fautes.append("%s : accès inconnu « %s »" % [id, acces])
		if acces == "aucun" and str(chose.get("relier", "")) == "":
			fautes.append("%s : rien n'y mène, et aucun lien n'est proposé" % id)
		compte[acces] = int(compte.get(acces, 0)) + 1
	print("        %d choses : %s" % [choses.size(), compte])
	_verifier(choses.size() > 100 and fautes.is_empty(), "chaque ligne a son genre, son nom, un accès connu ; une quête qui existe (%s)" % [fautes])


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
			cherches[nom] = "mondes.json"
	for dossier: String in ["res://scenes/mondes", "res://scenes/lieux"]:
		for fichier: String in DirAccess.get_files_at(dossier):
			if fichier.ends_with(".tscn"):
				cherches[fichier.get_basename()] = dossier.get_file()
	for fichier: String in DirAccess.get_files_at(data + "lieux_vivants"):
		if fichier.ends_with(".json") and fichier != "commun.json":
			cherches[fichier.get_basename()] = "lieux_vivants"
	for pnj: Variant in JSON.parse_string(FileAccess.get_file_as_string(data + "pnjs.json")):
		if pnj is Dictionary and pnj.has("id"):
			cherches[str(pnj["id"])] = "pnjs.json"
	var manquent: Array[String] = []
	for nom: String in cherches:
		if not connus.has(nom):
			manquent.append("%s (%s)" % [nom, cherches[nom]])
	print("        %d noms cherchés dans les données" % cherches.size())
	_verifier(cherches.size() > 50 and manquent.is_empty(), "chaque monde, lieu, scène de monde et ennemi des données est dans l'inventaire : %s" % [manquent])


## Une rumeur : la quête commence (comme le bouton « À tester »), le personnage parle, sa
## phrase est dite et notée.
func _tester_les_rumeurs(choses: Array) -> void:
	print("\n-- Les rumeurs --")
	var vues := 0
	for chose: Dictionary in choses:
		if not chose.has("rumeur"):
			continue
		var rumeur: Dictionary = chose["rumeur"]
		var qui := str(rumeur["qui"])
		var joueur = Joueur.new()
		var d := Deroulement.new(joueur)
		var notes: Array[String] = []
		d.note.connect(notes.append)
		d.faire_taire()
		d.preparer(int(rumeur["quete"]))
		var dite := d.replique(Recit.pnj_de(qui))
		var notee := notes.any(func(n: String) -> bool: return n.begins_with("dit : %s : " % qui) and str(rumeur["contient"]) in n)
		_verifier(d.quete_en_cours().get("numero", 0) == int(rumeur["quete"]) and str(rumeur["contient"]) in dite and notee,
			"%s : %s le dit pendant la quête %d, et c'est au journal (« %s »)" % [chose["id"], qui, int(rumeur["quete"]), dite.replace("\n", " / ")])
		vues += 1
		joueur.free()
	_verifier(vues >= 6, "six rumeurs au moins (%d)" % vues)
