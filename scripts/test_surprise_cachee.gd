extends SceneTree
## =============================================================================
## test_surprise_cachee.gd — Une surprise reste une surprise
## =============================================================================
## Le Soldat du futur, son avion et l'ovni se découvrent tout seuls : ni la liste « À tester »
## livrée, ni les quêtes, ni le journal, ni Premiers pas, ni les Nouveautés, ni la découverte
## guidée n'en parlent. Tout le reste des données non plus, sauf les fichiers de OU_IL_VIT : un
## fichier nouveau est donc surveillé sans rien ajouter ici. Le Tisseombre n'est pas caché.
##   godot --headless --path . -s res://scripts/test_surprise_cachee.gd

const Liste := preload("res://scripts/liste_a_tester.gd")
const DONNEES := "res://scripts/bdd/data"
const SCRIPTS := "res://scripts"
## Ce qui le fait marcher, et ses commandes d'essai.
const OU_IL_VIT := ["soldat_du_futur.json", "fiches_essais/soldat_du_futur.json", "systemes.json",
	"essai/systemes.json", "systemes_reserves.json", "capacites.json", "chat_lisible.json"]
## Les fenêtres qui racontent le jeu : leurs phrases peuvent être écrites dans le script.
const FENETRES := ["quete", "journal", "premiers_pas", "nouveaut", "decouverte", "accueil"]

static var _trahit := RegEx.create_from_string("(?i)soldats?[ _]+(du[ _]+futur|modernes?)|toujours soldat|\\[soldat|(facon|style)[ _]soldat|\\bavions?\\b|\\bovnis?\\b|soucoupe volante")

var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, texte: String) -> void:
	print(("  [OK] " if condition else "  [ECHEC] ") + texte)
	_echecs += int(not condition)


func _fichiers(dossier: String, sorte: String) -> Array:
	var trouves := Array(DirAccess.get_files_at(dossier)).filter(func(f: String) -> bool: return f.get_extension() == sorte) \
		.map(func(f: String) -> String: return dossier.path_join(f))
	for sous in DirAccess.get_directories_at(dossier):
		trouves += _fichiers(dossier.path_join(sous), sorte)
	return trouves


# Les lignes d'un fichier qui trahissent la surprise : « fichier:ligne : mot ».
func _fuites(chemin: String) -> Array:
	var fuites := []
	var numero := 0
	for ligne in FileAccess.get_file_as_string(chemin).split("\n"):
		numero += 1
		var mot := _trahit.search(ligne)
		if mot != null:
			fuites.append("%s:%d : « %s »" % [chemin.trim_prefix("res://"), numero, mot.get_string()])
	return fuites


func _lancer() -> void:
	print("\n-- Ce que le contrôle reconnaît --")
	for phrase: String in ["Soldat moderne : clic gauche pour tirer", "Toujours soldat : 3 appelle l'avion", "Le Soldat du futur", "Un ovni passe", "/facon soldat"]:
		_verifier(_trahit.search(phrase) != null, "« %s » serait refusé" % phrase)
	for phrase: String in ["Tisseombre : 4 ouvre la forme du Vide", "Les soldats du château tiennent le mur", "/facon normal"]:
		_verifier(_trahit.search(phrase) == null, "« %s » est permis" % phrase)

	print("\n-- Les données --")
	var donnees := _fichiers(DONNEES, "json").filter(func(c: String) -> bool: return c.trim_prefix(DONNEES + "/") not in OU_IL_VIT)
	for voulu: String in ["a_tester.json", "quetes.json", "essai/quetes.json", "decouverte.json", "dialogues.json"]:
		_verifier(DONNEES.path_join(voulu) in donnees, "%s est relu" % voulu)
	var fuites := []
	for chemin: String in donnees:
		fuites += _fuites(chemin)
	_verifier(fuites.is_empty(), "%d fichiers de données n'en disent rien %s" % [donnees.size(), fuites])

	print("\n-- Les fenêtres --")
	var fenetres := _fichiers(SCRIPTS, "gd").filter(func(c: String) -> bool:
		return not c.get_file().begins_with("test_") and FENETRES.any(func(mot: String) -> bool: return mot in c.get_file()))
	fuites = []
	for chemin: String in fenetres:
		fuites += _fuites(chemin)
	_verifier(fenetres.size() >= 5 and fuites.is_empty(), "%d scripts n'en disent rien %s" % [fenetres.size(), fuites])

	print("\n-- La liste du jeu --")
	Liste.par_le_fichier = false
	_verifier("soldat_du_futur" not in _catalogue(), "F2 : sa fiche n'y est pas")
	_verifier("tisseombre" in _catalogue(), "F2 : celle du Tisseombre y est")
	Liste.par_le_fichier = true
	_verifier("soldat_du_futur" in _catalogue(), "avec --terminal, pour qui fait le jeu, elle y est")
	Liste.par_le_fichier = false
	var ids: Array = Liste.lire_la_livree()["listes"]["essai"]["lignes"].map(func(l: Dictionary) -> String: return l["id"])
	_verifier("tisseombre" in ids, "la liste livrée garde le Tisseombre")

	print("\n%s" % ("TOUT EST OK" if _echecs == 0 else "%d ECHEC(S)" % _echecs))
	quit(1 if _echecs > 0 else 0)


# Les fiches que F2 montre sur la carte d'essai.
func _catalogue() -> Array:
	var liste := Liste.new()
	liste.sorte = Liste.FICHES
	liste._allumes = Liste.Fiches.systemes_allumes("essai")
	for fiche: Dictionary in Liste.Fiches.lire("essai"):
		liste._fiches[fiche["id"]] = fiche
	var ids := Array(liste._lire_la_source().split("\n")).map(func(l: String) -> String: return JSON.parse_string(l)["fiche"])
	liste.free()
	return ids
