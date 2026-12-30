extends RefCounted
## =============================================================================
## partie_decouverte.gd — La découverte guidée est-elle ouverte, et où s'écrit-elle ?
## =============================================================================
## Système « decouverte_guidee », carte d'essai. L'accueil appelle commencer() avant d'ouvrir
## la carte, et finir() dès qu'on y revient. Entre les deux, tout ce que le jeu écrit de la
## partie va dans son propre dossier : la partie normale du joueur n'est ni lue ni changée.
##   sauvegarde.gd         chemin_de() : <dossier>/partie.json, et les fichiers à côté ;
##                         partie_grand_siege.json pour le chapitre qui se joue là-bas
##   petites_fenetres.gd   <dossier>/fenetres.json
##   terminal_test.gd      <dossier>/chat.json
##   decouverte.gd         <dossier>/avancee.json, mon-avis.txt et le fichier à envoyer
## Il ne charge aucun autre script du jeu : la sauvegarde, un autoload, s'en sert.

const SYSTEME := "decouverte_guidee"
const CARTE := "essai"
const PETITES := "res://scripts/petites_fenetres.gd"
const TERMINAL := "res://scripts/terminal_test.gd"
const IMMORTEL := "res://scripts/immortel.gd"

## Un test le change avant d'ouvrir la carte.
static var dossier := "user://decouverte"
static var en_cours := false
## Ce qui passe de chaque coup reçu : moins de 1 après « un coup de main » (decouverte.gd).
static var part_des_coups := 1.0

static var _avant := {}  # script -> le chemin à remettre


## Vrai si la carte d'essai a ce système. À l'accueil, aucune carte n'est encore choisie : on
## lit donc ses données.
static func proposee() -> bool:
	return SYSTEME in load("res://scripts/fiches_essais.gd").systemes_allumes(CARTE)


## Lancé avec --decouverte : les parties déjà commencées sur cet ordinateur ne servent pas.
static func demandee() -> bool:
	return OS.get_cmdline_user_args().has("--decouverte")


static func commencer() -> void:
	if en_cours:
		return
	en_cours = true
	part_des_coups = 1.0
	DirAccess.make_dir_recursive_absolute(dossier)
	_detourner(PETITES, "fichier", "fenetres.json")
	_detourner(TERMINAL, "fichier_chat", "chat.json")
	load(IMMORTEL).voulu = false  # un choix du jeu libre


static func finir() -> void:
	en_cours = false
	part_des_coups = 1.0
	for chemin: String in _avant:
		load(chemin).set(_avant[chemin][0], _avant[chemin][1])
	_avant.clear()


static func chemin(fichier: String) -> String:
	return dossier.path_join(fichier)


## La carte du chapitre où l'on s'est arrêté, pour ne pas en charger deux.
static func carte_a_ouvrir() -> String:
	var lecteur := JSON.new()
	if FileAccess.file_exists(chemin("avancee.json")) and lecteur.parse(FileAccess.get_file_as_string(chemin("avancee.json"))) == OK \
			and lecteur.data is Dictionary and lecteur.data.get("carte") is String and lecteur.data["carte"] != "":
		return lecteur.data["carte"]
	return CARTE


# « » : ce système n'écrit rien (sans écran) ; on n'y touche pas.
static func _detourner(script: String, variable: String, fichier: String) -> void:
	var avant: String = load(script).get(variable)
	if avant != "":
		_avant[script] = [variable, avant]
		load(script).set(variable, chemin(fichier))
