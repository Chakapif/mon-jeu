extends RefCounted
## =============================================================================
## remplacements.gd — Les anciens modèles que l'utilisateur a remplacés
## =============================================================================
## data/remplacements.json donne, pour l'ancien chemin d'un modèle, celui qui se dessine à
## sa place : même rôle, même place, même taille. L'ancien fichier reste dans le dépôt ;
## plus rien ne le charge. Ce qui charge un modèle remplaçable passe par chemin() :
##     load(Remplacements.chemin("res://assets/nature/bloc_b.glb"))

const DONNEES := "res://scripts/bdd/data/remplacements.json"

## Le système qui les allume : la carte d'essai seulement (systemes_reserves.json). Ailleurs,
## la carte de jeu et Jeanzantest gardent les anciens.
const SYSTEME := "remplacements"

## Vrai : rien n'est remplacé (pour photographier l'avant et l'après dans la même partie).
static var coupe := false

static var _table := {}  # ancien chemin -> nouveau
static var _lue := false
static var _notes := {}  # ce qui est déjà au journal


## Le chemin à charger pour [param ancien] : le remplaçant s'il y en a un, sinon lui-même.
static func chemin(ancien: String) -> String:
	_lire()
	var nouveau: String = ancien if coupe or not allume() else _table.get(ancien, ancien)
	if nouveau != ancien and not _notes.has(ancien):
		_notes[ancien] = true
		_noter("remplacé : %s -> %s" % [ancien, nouveau])
	return nouveau


static func _lire() -> void:
	if _lue:
		return
	_lue = true
	var lu: Variant = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	if lu is Dictionary:
		for famille: Dictionary in (lu as Dictionary)["familles"].values():
			_table.merge(famille["modeles"])


static func allume() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


## Vrai si [param ancien] se dessine avec un autre modèle : sa matière change avec lui.
static func remplace(ancien: String) -> bool:
	return chemin(ancien) != ancien


static func _noter(texte: String) -> void:
	var boucle := Engine.get_main_loop() as SceneTree
	var debug := boucle.root.get_node_or_null("Debug") if boucle != null else null
	if debug != null:
		debug.noter("decor", texte)
	else:
		print("[decor] " + texte)
