extends Button
## =============================================================================
## reparation_du_chateau.gd — Chez Gaspard : de l'or contre de la vie pour le château
## =============================================================================
## Posé par fenetre_marchand.gd à côté de la bourse, là où sont les vagues de Luthien
## (système « assauts »). S'ajoute à ce que le château regagne seul après une vague.
##
## Chiffres : assauts.json, clé « reparation ». Chaque achat fait monter le prix d'un cran,
## chaque vague repoussée le fait redescendre (Assaut.reparations, gardé avec la partie).

const Butin := preload("res://scripts/butin.gd")
const Assaut := preload("res://scripts/assaut.gd")
const JournalObjets := preload("res://scripts/journal_objets.gd")
const PAYE := "payé"

var _conclure: Callable  # celle de la boutique : le refus ou "", puis la phrase de réussite
var _double := false     # le second clic d'un double clic paierait une autre réparation


static func _fiche() -> Dictionary:
	return Assaut.reglages()["reparation"]


static func actif() -> bool:
	return Assaut.actif() and _fiche()["actif"]


## En cuivre.
static func prix(assaut: Assaut) -> int:
	return roundi(float(_fiche()["prix"]) * pow(float(_fiche()["multiplie"]), assaut.reparations))


## La vie du château une fois réparé, de 0 à 1.
static func vie_reparee(assaut: Assaut) -> float:
	return minf(assaut.vie + float(_fiche()["part"]), 1.0)


## "" si la réparation peut se payer, sinon ce qui l'empêche.
static func refus(assaut: Assaut, bourse: Inventaire, en_vague: bool) -> String:
	if assaut.vie >= 1.0:
		return "Il est entier"
	if en_vague:
		return "Pas pendant une vague"
	var manque := prix(assaut) - bourse.pieces
	return "Il te manque %s" % Butin.texte_monnaie(manque) if manque > 0 else ""


## Paie et répare. Un refus ne prend rien.
static func payer(assaut: Assaut, bourse: Inventaire, en_vague: bool) -> String:
	var pourquoi := refus(assaut, bourse, en_vague)
	if pourquoi == "":
		bourse.payer(prix(assaut))
		assaut.reparations += 1
		assaut.soigner(float(_fiche()["part"]))
	return pourquoi


func _init(conclure: Callable) -> void:
	name = "ReparationDuChateau"
	_conclure = conclure
	theme_type_variation = &"BoutonCadre"
	focus_mode = Control.FOCUS_NONE
	size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	tooltip_text = "En plus de ce que Luthien fait réparer après chaque vague.\nLe prix monte à chaque réparation, et redescend à chaque vague repoussée."
	pressed.connect(_sur_appui)


# À chaque image : une vague peut partir ou finir pendant que la boutique est ouverte.
func _process(_delta: float) -> void:
	if not get_parent().is_visible_in_tree():
		return
	visible = actif()
	if visible:
		_montrer()


func _montrer() -> void:
	var assaut: Assaut = _joueur().assaut
	var pourquoi := refus(assaut, _joueur().inventaire, _en_vague())
	disabled = pourquoi != ""
	if assaut.vie >= 1.0:
		text = "Réparer le château : il est entier"
		return
	text = "Réparer le château : %d %% à %d %%, %s" % [_en_parts(assaut.vie), _en_parts(vie_reparee(assaut)), Butin.texte_monnaie(prix(assaut))]
	if pourquoi != "":
		text += ". " + pourquoi


# Un château à peine abîmé n'est pas à 100 %.
static func _en_parts(vie: float) -> int:
	return 100 if vie >= 1.0 else mini(roundi(vie * 100.0), 99)


func _gui_input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseButton and evenement.pressed:
		_double = evenement.double_click


func _sur_appui() -> void:
	if _double:
		return
	var assaut: Assaut = _joueur().assaut
	var cout := prix(assaut)
	var pourquoi := payer(assaut, _joueur().inventaire, _en_vague())
	var vie := _en_parts(assaut.vie)
	if pourquoi == "":
		JournalObjets.noter({Butin.MONNAIE: cout}, "réparation du château, à %d %%" % vie, PAYE)
		get_node("/root/Debug").noter("marchand", "château réparé à %d %%, pour %s" % [vie, Butin.texte_monnaie(cout)])
		get_node("/root/Sons").jouer("coupe_bois")
	_conclure.call(pourquoi, "Château réparé : %d %%" % vie)


func _en_vague() -> bool:
	var vagues := get_tree().get_first_node_in_group("vagues")
	return vagues != null and vagues.en_cours()


# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle de syntaxe.
func _joueur() -> Node:
	return get_node("/root/Joueur")
