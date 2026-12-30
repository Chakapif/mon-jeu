extends Node
## =============================================================================
## reveil.gd — Au réveil, trois équipements blancs : celui qu'on prend fait son style
## =============================================================================
## Système « reveil_blanc » (Jeanzantest). Créé par main.gd après offrandes.gd, qui les
## montre. Armes et tenues viennent de bdd/data/styles.json.
##
## Ce qui reste à choisir est une note dans la partie (« reveil », assaut.gd), jamais
## deviné : deux squelettes tués suffisent pour le niveau 2, et celui qui quitte sans avoir
## choisi n'aurait plus que sa dague. Elle s'écrit au départ d'une partie, et seul le choix
## l'efface.

## Il doit choisir, ou c'est fait : le suivi, à gauche, a changé (vagues_chateau.gd).
signal change

const Assaut := preload("res://scripts/assaut.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const CLE := "reveil"
const IMAGES_AVANT_DE_POSER := 3  # le sol est alors en place

var _images := 0

@onready var _joueur: Node = get_node("/root/Joueur")
@onready var _offrandes: Node = get_node("../Offrandes")


func _ready() -> void:
	name = "Reveil"
	juger_une_ancienne_partie(_joueur)
	_offrandes.prise.connect(_sur_prise)


func _physics_process(_delta: float) -> void:
	_images += 1
	if _images >= IMAGES_AVANT_DE_POSER:
		set_physics_process(false)
		reposer()


## Vrai s'il doit encore choisir son équipement.
static func a_faire(joueur: Node) -> bool:
	return joueur.assaut.reveil_a_faire()


## Une partie d'avant le réveil n'a pas la note : il choisit seulement si elle n'a pas
## commencé. Jugée une fois, puis écrite.
static func juger_une_ancienne_partie(joueur: Node) -> void:
	if not Catalogue.systeme_actif(Assaut.REVEIL) or joueur.assaut.reveil != "":
		return
	var porte: Equipement = joueur.personnage.equipement
	var neuve: bool = joueur.personnage.obtenir_niveau() == 1 and joueur.assaut.prochaine == 1 and not joueur.tenue_trouvee \
		and porte.obtenir("arme") == Styles.reglages()["arme_de_depart"] and porte.obtenir("torse") == ""
	joueur.assaut.reveil = Assaut.A_FAIRE if neuve else Assaut.FAIT


## Pose les trois équipements au départ de la carte, s'il doit choisir et s'ils n'y sont pas.
func reposer() -> void:
	change.emit()
	if not a_faire(_joueur) or _offrandes.posees().any(func(fiche: Dictionary) -> bool: return fiche["cle"] == CLE):
		return
	var styles := Styles.reglages()
	var choix: Array[Dictionary] = []
	for tenue: String in styles["tenues"]:
		var style: String = styles["tenues"][tenue]
		var objets: Array[String] = [styles["arme_du_style"][style], tenue]
		choix.append({"nom": styles["noms"][style], "objets": objets})
	_offrandes.poser({"cle": CLE, "centre": get_node("../SpawnPoint").global_position, "choix": choix})


func _sur_prise(fiche: Dictionary, choix: Dictionary) -> void:
	if fiche["cle"] != CLE:
		return
	equiper(Styles.style_de_la_tenue(choix["objets"][1]))
	_offrandes.message("Te voilà %s : cinq sorts, touches 1 à 5" % str(choix["nom"]).to_lower())


## Met sur lui l'arme et la tenue blanches de [param style]. Ce qu'il portait va dans son
## sac, même plein : il a pu trouver mieux avant de choisir. La dague de départ s'en va.
func equiper(style: String) -> void:
	var styles := Styles.reglages()
	var arme: String = styles["arme_du_style"][style]
	var tenue: String = styles["tenues"].find_key(style)
	_joueur.inventaire.ajouter(arme)
	_joueur.inventaire.ajouter(tenue)
	JournalObjets.noter({arme: 1, tenue: 1}, "choisis au réveil")
	_joueur.equiper("torse", tenue)
	_joueur.equiper("arme", arme)
	var dague: String = styles["arme_de_depart"]
	if _joueur.inventaire.retirer(dague):
		JournalObjets.noter({dague: 1}, "laissée au réveil", JournalObjets.JETE)
	_joueur.assaut.reveil = Assaut.FAIT
	_joueur.tenue_trouvee = true  # sinon une deuxième tenue tomberait à coup sûr au niveau 4
	_joueur.oublier_les_sorts_vus()  # sinon cinq annonces de 5 s se suivraient
	change.emit()
	get_node("/root/Sauvegarde").demander_sauvegarde()
