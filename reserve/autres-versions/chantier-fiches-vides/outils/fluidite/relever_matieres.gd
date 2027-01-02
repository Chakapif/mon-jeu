extends SceneTree
## =============================================================================
## relever_matieres.gd — Écrit la liste des matières à préparer d'avance
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://outils/fluidite/relever_matieres.gd -- <sortie.json> [quêtes : 1,2,10b]
## Traverse toute l'histoire, étape par étape, par les commandes d'essai (le héros est posé sur place, l'étape est passée
## sans se battre), puis les combats, les vagues et les sorts. À chaque endroit, tout ce qui se montre à moins de 150 m
## est relevé (releve_des_matieres.gd). L'ordre est celui d'une partie : ce qui vient d'abord se prépare d'abord.
## À relancer quand des modèles ou des effets arrivent. Une liste un peu vieille ne casse rien : ce qui manque se
## fabrique en jeu, comme avant, et le journal le compte.

const Releve := preload("res://scripts/matieres/releve_des_matieres.gd")
const Commandes := preload("res://scripts/commandes_terminal.gd")
const CARTE := "res://scenes/essai.tscn"
const QUETES := "res://scripts/bdd/data/essai/histoire/"
const LOIN_M := 150.0
const PAR_ETAPE := 260     # images après être arrivé à une étape
const TOUTES_LES := 65     # images entre deux regards
const APRES := ["/garm", "/benkei", "/garlon", "/talos", "/phase 1", "/phase 2", "/phase 3", "/phase 4", "/phase 5", "/phase 6",
	"/phase 0", "/lieu chateau", "/vague 1", "/vague 5", "/vague 10", "/vague stop", "/infernal", "/geant elephant", "/meteorite", "/etoile",
	"/necromancien", "/voleur", "/fantome", "/dragons 1", "/vague stop", "/navire", "/oeuf", "/loup"]
## La liste est publique : les mots de cette variable (séparés par « | ») n'y paraissent pas. Vide : rien n'est retiré.
const A_TAIRE := "MATIERES_A_TAIRE"

var _releve := Releve.new()
var _sortie := "user://matieres.json"


func _initialize() -> void:
	_lancer.call_deferred()


func _lancer() -> void:
	seed(7)
	var mots := OS.get_cmdline_user_args()
	if not mots.is_empty():
		_sortie = mots[0]
	var voulues: PackedStringArray = mots[1].split(",") if mots.size() > 1 else PackedStringArray()
	root.get_node("Sauvegarde").actif = false
	Catalogue.choisir_reglages("essai")
	change_scene_to_file(CARTE)
	while current_scene == null or current_scene.scene_file_path != CARTE:
		await process_frame
	await _images(90)
	_immortel()
	await _regarder("départ", 300)
	var fichiers := Array(DirAccess.get_files_at(QUETES)).filter(func(f: String) -> bool: return f.ends_with(".json") and f.left(2).is_valid_int())
	# « 10b » après « 10 » : par le nombre, puis la lettre.
	fichiers.sort_custom(func(a: String, b: String) -> bool: return [int(a.left(2)), a.get_slice("_", 0)] < [int(b.left(2)), b.get_slice("_", 0)])
	for fichier: String in fichiers:
		var numero := fichier.get_slice("_", 0).trim_prefix("0")
		if not voulues.is_empty() and not numero in voulues:
			continue
		var quete: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QUETES + fichier))
		for etape: Dictionary in quete.get("etapes", []):
			await _commande("/histoire %s %s" % [numero, etape["id"]])
			await _regarder("quête %s, %s" % [numero, etape["id"]], PAR_ETAPE)
			await _commande("/histoire_passer")
			await _regarder("quête %s, %s passée" % [numero, etape["id"]], TOUTES_LES * 2)
		_ecrire()
	if voulues.is_empty() or "suite" in voulues:
		for commande: String in APRES:
			await _commande(commande)
			await _regarder(commande, PAR_ETAPE * 2)
		_ecrire()
		await _les_sorts()
	_ecrire()
	quit()


func _les_sorts() -> void:
	await _commande("/lieu depart")
	var heros := get_first_node_in_group("joueur") as Node3D
	if heros == null:
		return
	var combat := heros.get_node("CombatJoueur")
	combat.sans_recharge = true
	await _commande("/talents meilleurs")
	await _commande("/ennemis_appeler squelette_guerrier 3")
	await _images(60)
	var forces: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/bdd/data/force_des_sorts.json"))
	var lances := 0
	for groupe: Variant in forces.values():
		if groupe is Dictionary:
			for id: String in groupe:
				if not is_instance_valid(combat):
					return
				var joueur := root.get_node("Joueur")
				joueur.personnage.set("mana", joueur.personnage.get("mana_max"))
				if not joueur.capacite(id).is_empty() and combat.lancer(id):
					lances += 1
					for i in 6:
						await _images(8)
						_voir()
	print("RELEVE sorts lancés : %d" % lances)


func _immortel() -> void:
	root.get_node("Joueur").personnage.immortel = true


func _commande(ligne: String) -> void:
	print("RELEVE %s : %s" % [ligne, Commandes.executer(ligne).replace("\n", " ").left(140)])
	paused = false
	await _images(10)
	# Un changement de carte : la nouvelle s'installe.
	while current_scene == null or not current_scene.is_node_ready():
		await process_frame
	_immortel()


func _regarder(ou: String, images: int) -> void:
	var avant := _releve.ordre.size()
	var fiches := _releve.fiches.size()
	var faites := 0
	while faites < images:
		await _images(TOUTES_LES)
		faites += TOUTES_LES
		paused = false
		_voir()
	print("RELEVE %s : %d matières neuves, %d programmes neufs ; en tout %d et %d" % [ou, _releve.fiches.size() - fiches,
		_releve.ordre.size() - avant, _releve.fiches.size(), _releve.ordre.size()])


func _voir() -> void:
	var camera := root.get_camera_3d()
	if camera != null and current_scene != null:
		_releve.regarder(current_scene, camera, LOIN_M)


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _ecrire() -> void:
	var mots := OS.get_environment(A_TAIRE)
	var taire: RegEx = RegEx.create_from_string(mots) if mots != "" else null
	var gardees := []  # rang dans le relevé -> rang dans la liste, -1 : tue
	var fiches := []
	var tues := 0
	for fiche: Dictionary in _releve.fiches:
		if taire != null and taire.search(JSON.stringify(fiche).to_lower()) != null:
			gardees.append(-1)
			tues += 1
			continue
		gardees.append(fiches.size())
		fiches.append(fiche)
	var texte := "{\n\t\"_\": \"Écrit par outils/fluidite/relever_matieres.gd : ne pas modifier à la main. fiches : ce qui décide du programme d'une matière (scripts/matieres/fiche_matiere.gd). ordre : [fiche, ambiance, lampes, en nombre], dans l'ordre d'une partie.\",\n"
	texte += "\t\"ambiances\": [\n\t\t%s\n\t],\n" % ",\n\t\t".join(_releve.ambiances.map(func(a: Dictionary) -> String: return JSON.stringify(a, "", true)))
	texte += "\t\"fiches\": [\n\t\t%s\n\t],\n" % ",\n\t\t".join(fiches.map(func(f: Dictionary) -> String: return JSON.stringify(f, "", true)))
	var lignes := []
	for o: Array in _releve.ordre:
		if gardees[o[0]] >= 0:
			lignes.append("[%d,%d,\"%s\",%d]" % [gardees[o[0]], o[1], o[2], o[3]])
	texte += "\t\"ordre\": [%s]\n}\n" % ",".join(lignes)
	FileAccess.open(_sortie, FileAccess.WRITE).store_string(texte)
	print("RELEVE ÉCRIT %s : %d ambiances, %d matières, %d programmes, %d gardées pour nous" % [_sortie, _releve.ambiances.size(), fiches.size(), lignes.size(), tues])
