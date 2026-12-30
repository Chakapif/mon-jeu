extends SceneTree
## =============================================================================
## test_partie_d_avant.gd — Une partie écrite par un jeu plus ancien ne perd rien
## =============================================================================
##   godot --headless --fixed-fps 60 --path . -s res://scripts/test_partie_d_avant.gd
## La partie de scripts/parties_d_essai/ a été écrite par le jeu d'avant les métiers et
## les classes au choix (outils/ecrire_partie_d_avant.gd). Ici, la carte d'essai s'ouvre
## avec elle, on n'y fait rien, on la quitte, deux fois de suite : d'abord sans les métiers,
## comme le jeu d'aujourd'hui sans eux, puis avec. Les deux doivent écrire la même chose :
## même héros, même barre, même mana, même coffre, même maison, aucune clé en plus.
## Le jeu d'aujourd'hui sans les métiers a le droit de convertir une vieille partie (version 6,
## la tendance des objets : sauvegarde.gd) ; ce qu'il convertit est écrit à la fin, pour mémoire.
## Le jeu ne touche qu'une copie.

const Metiers := preload("res://scripts/metiers.gd")
const PARTIE := "res://scripts/parties_d_essai/avant_metiers_et_classes.json"
const COPIE := "user://test_partie_d_avant.json"
const MARGE := 0.05  # m : le héros se pose au sol
## Tirés au sort quand la partie ne les a pas encore : différents à chaque ouverture, avec ou
## sans les métiers. Comparés seulement si la vieille partie les avait.
const TIRES_AU_SORT := ["/partie/lieux/gardiens_iles/memoire"]

var _nb := 0
var _echecs := 0


func _initialize() -> void:
	_lancer.call_deferred()


func _verifier(condition: bool, intitule: String) -> void:
	_nb += 1
	if not condition:
		_echecs += 1
	print(("[OK]    " if condition else "[ECHEC] ") + intitule)


func _images(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame


func _lancer() -> void:
	var avant: Dictionary = _lire(PARTIE)
	Catalogue.choisir_reglages("essai")  # avant de forcer : la carte, en s'ouvrant, oublierait le reste
	Catalogue.forcer_systeme(Metiers.SYSTEME, false)
	print("\n== Sans les métiers ==")
	var sans := await _ouvrir_deux_fois(avant)
	Catalogue.revenir_aux_differences()
	_verifier(Metiers.actif(), "les métiers sont là sur la carte d'essai")
	print("\n== Avec les métiers ==")
	var avec := await _ouvrir_deux_fois(avant)
	for fois in 2:
		var fautes: Array[String] = []
		_comparer(sans[fois], avec[fois], "", fautes)
		fautes = fautes.filter(func(faute: String) -> bool: return not TIRES_AU_SORT.any(
			func(chemin: String) -> bool: return faute.begins_with(chemin + "/") and not _a(avant, chemin)))
		_verifier(fautes.is_empty(), "passage %d : les métiers ne changent rien %s" % [fois + 1, fautes])
		var neuves: Array[String] = []
		_chercher_les_neuves(sans[fois], avec[fois], "", neuves)
		_verifier(neuves.is_empty(), "passage %d : aucune clé en plus %s" % [fois + 1, neuves])
	var converti: Array[String] = []
	_comparer(avant, sans[1], "", converti)
	print("\nPour mémoire, ce que le jeu d'aujourd'hui convertit, sans les métiers : %s" % [converti])
	_effacer_la_copie()
	print("\nBilan : %d / %d tests réussis" % [_nb - _echecs, _nb])
	quit(1 if _echecs > 0 else 0)


# La carte d'essai ouverte puis quittée deux fois avec une copie de la vieille partie ;
# ce qui est écrit après chaque passage.
func _ouvrir_deux_fois(avant: Dictionary) -> Array[Dictionary]:
	_effacer_la_copie()
	DirAccess.copy_absolute(PARTIE, COPIE)
	var auto: Node = root.get_node("Sauvegarde")
	auto.chemin = COPIE
	var ecrites: Array[Dictionary] = []
	for fois in 2:
		print("\n-- Ouverte puis quittée, passage %d --" % (fois + 1))
		auto.demarrer()
		var scene: Node = load("res://scenes/essai.tscn").instantiate()
		root.add_child(scene)
		current_scene = scene
		for ennemi in get_nodes_in_group("ennemis"):
			ennemi.process_mode = Node.PROCESS_MODE_DISABLED
		await _images(60)
		_verifier(auto.actif, "la partie est relue, et s'écrira")
		var joueur: Node = root.get_node("Joueur")
		var perso: Dictionary = avant["partie"]["joueur"]["personnage"]
		# Un sort que donnait un talent rendu garde sa case, grisé (« À reprendre ») : barre_montree().
		_verifier(joueur.talents.barre_montree() == perso["sorts"]["barre"], "même barre : %s" % [joueur.talents.barre_montree()])
		_verifier(joueur.personnage.obtenir_mana_max() == int(perso["mana_max"]), "même mana : %d" % joueur.personnage.obtenir_mana_max())
		scene.free()  # quitter la carte écrit la partie
		await process_frame
		var apres: Dictionary = _lire(COPIE)
		_verifier(not apres.is_empty(), "elle est écrite")
		ecrites.append(apres)
	auto.actif = false
	auto._automatique = false
	return ecrites


# Vrai si [param partie] a quelque chose à ce [param chemin] (« /a/b »).
func _a(partie: Variant, chemin: String) -> bool:
	for cle in chemin.split("/", false):
		if not (partie is Dictionary and partie.has(cle)):
			return false
		partie = partie[cle]
	return true


func _lire(chemin: String) -> Dictionary:
	var lu = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return lu if lu is Dictionary else {}


func _effacer_la_copie() -> void:
	for fichier in DirAccess.get_files_at("user://"):
		if fichier.begins_with(COPIE.get_file().get_basename()):
			DirAccess.remove_absolute("user://" + fichier)


# Chaque valeur de [param avant] doit être dans [param apres], à la même place.
func _comparer(avant, apres, ou: String, fautes: Array[String]) -> void:
	if avant is Dictionary and apres is Dictionary:
		for cle in avant:
			if apres.has(cle):
				_comparer(avant[cle], apres[cle], "%s/%s" % [ou, cle], fautes)
			else:
				fautes.append("%s/%s a disparu" % [ou, cle])
	elif avant is Array and apres is Array and avant.size() == apres.size():
		for i in avant.size():
			_comparer(avant[i], apres[i], "%s/%d" % [ou, i], fautes)
	elif not (avant is float and apres is float and absf(avant - apres) <= (MARGE if "position" in ou else 0.0)) \
			and avant != apres:
		fautes.append("%s : %s devient %s" % [ou, avant, apres])


func _chercher_les_neuves(avant: Dictionary, apres: Dictionary, ou: String, neuves: Array[String]) -> void:
	for cle in apres:
		if not avant.has(cle):
			neuves.append("%s/%s" % [ou, cle])
		elif avant[cle] is Dictionary and apres[cle] is Dictionary:
			_chercher_les_neuves(avant[cle], apres[cle], "%s/%s" % [ou, cle], neuves)
