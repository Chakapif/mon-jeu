extends Node
## =============================================================================
## geants_vague.gd — Un géant, au hasard, dans certaines vagues
## =============================================================================
## Système « geants_vague » (data/systemes.json), réglages dans
## data/geants_vague.json : chaque carte peut avoir les siens. À partir de
## « premiere_vague », chaque vague a « chance » d'amener un géant, tiré parmi
## « geants » : on ne sait ni quand, ni lequel.
##
## Il ne s'ajoute pas à la foule : il prend la place de « places » petits, sans
## descendre sous « petits_au_moins ». Il passe par le signal vague_preparee
## (vagues.gd), et laisse tranquille une vague qu'un autre système a vidée.
## Les vagues qui attaquent le château n'ont pas de liste à changer : là, il vient à
## côté d'elles (geant_du_chateau.gd).
##
## Un géant dont le « systeme » est éteint sur la carte n'est jamais tiré.
## /geant : la prochaine vague en amène un.

const SYSTEME := "geants_vague"
const HASARD := "hasard"
const Commandes := "res://scripts/commandes_terminal.gd"
const Assaut := preload("res://scripts/assaut.gd")
const DuChateau := preload("res://scripts/geant_du_chateau.gd")

var tirage := RandomNumberGenerator.new()

var _impose := ""         # /geant : son identifiant, ou HASARD
var _venus: Array = []    # ceux de la vague qui se prépare
var _composition: Array = []
var _chateau: DuChateau    # null : ces vagues n'attaquent pas de château

@onready var _vagues: Node = get_parent()


func _ready() -> void:
	name = "GeantsVague"
	tirage.randomize()
	if Assaut.actif():
		_chateau = DuChateau.new(_vagues)
		add_child(_chateau)
	_vagues.vague_preparee.connect(_sur_vague_preparee)
	_vagues.vague_commencee.connect(_sur_vague_commencee)
	# Le terminal de test est un autre système : sans lui, rien à déclarer.
	if ResourceLoader.exists(Commandes):
		(load(Commandes) as GDScript).ajouter("geant",
			"la prochaine vague amène un géant (elephant ou infernal : lequel)", commande)


## Les géants que cette carte peut faire venir.
static func possibles() -> Array:
	if not Catalogue.systeme_actif(SYSTEME):
		return []
	return Catalogue.reglages_geants()["geants"].filter(func(g: Dictionary) -> bool:
		return Catalogue.systeme_actif(g["systeme"]))


## Ceux de la vague [param numero], tirés au hasard ; [] le plus souvent.
func tirer(numero: int) -> Array:
	var choix := possibles()
	if choix.is_empty():
		return []
	if _impose != "":
		var voulus := choix.filter(func(g: Dictionary) -> bool: return g["ennemi"] == _impose)
		_impose = ""
		return [_un_parmi(choix if voulus.is_empty() else voulus)]
	var reglages := Catalogue.reglages_geants()
	# Les nombres d'un fichier JSON sont à virgule.
	if numero < int(reglages["premiere_vague"]) or float(numero) in reglages["sauf_vagues"]:
		return []
	var tires: Array = []
	for i in int(reglages["maximum"]):
		if tirage.randf() < float(reglages["chance"]):
			tires.append(_un_parmi(choix))
	return tires


## Réponse à /geant.
func commande(arguments: PackedStringArray) -> String:
	var choix := possibles()
	if choix.is_empty():
		return "Aucun géant sur cette carte."
	if arguments.is_empty():
		_impose = HASARD
		return "La prochaine vague amènera un géant, au hasard."
	var voulus := choix.filter(func(g: Dictionary) -> bool:
		return String(g["ennemi"]).begins_with(arguments[0].to_lower()))
	if voulus.is_empty():
		return "Usage : /geant, /geant elephant, /geant infernal"
	_impose = voulus[0]["ennemi"]
	return "La prochaine vague amènera : %s." % Catalogue.obtenir_pnj(_impose)["nom"]


# Chacun a « part » chances d'être choisi.
func _un_parmi(choix: Array) -> Dictionary:
	return choix[tirage.rand_weighted(PackedFloat32Array(choix.map(
		func(g: Dictionary) -> float: return g["part"])))]


func _sur_vague_preparee(numero: int, composition: Array) -> void:
	_venus = []
	_composition = composition
	if _chateau != null:
		var venus := tirer(numero) if _vagues.restants() > 0 else []
		if not venus.is_empty():
			_chateau.venir(venus[0], numero)
		return
	if composition.is_empty():
		return
	for geant: Dictionary in tirer(numero):
		var retires := _faire_de_la_place(composition, int(geant["places"]))
		composition.append(geant["ennemi"])
		_vagues.faire_arriver(geant["ennemi"], geant.merged({"sinon": retires}))
		_venus.append(geant["ennemi"])


# Retire jusqu'à [param places] petits, depuis la fin : les premiers gardent leur rang,
# et avec lui leur vitesse (vagues.gd). Renvoie ceux qui sont partis.
func _faire_de_la_place(composition: Array, places: int) -> Array:
	var retires: Array = []
	var trop := composition.filter(_est_petit).size() - int(Catalogue.reglages_geants()["petits_au_moins"])
	for i in range(composition.size() - 1, -1, -1):
		if retires.size() >= mini(places, trop):
			break
		if _est_petit(composition[i]):
			retires.append(composition.pop_at(i))
	return retires


# Ni un géant déjà tiré, ni un renfort solide (renforts_vague.gd).
func _est_petit(id: String) -> bool:
	return id not in _venus and int(Catalogue.obtenir_pnj(id).get("poids_vague", 1)) <= 1


# Notés ici seulement : un autre système a pu vider la vague entre-temps.
func _sur_vague_commencee(numero: int) -> void:
	for id: String in _venus:
		if id in _composition:
			get_node("/root/Debug").noter("vagues", "vague %d : un géant, %s" % [numero, id])
