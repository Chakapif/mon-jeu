extends Node
## =============================================================================
## facons_de_jouer.gd — Jouer autrement un moment, puis retrouver son héros tel quel
## =============================================================================
## Posé par main.gd sur la carte d'essai. Une façon de jouer (le Soldat du futur) prête une
## autre barre, montre autre chose que la mana et change les coups ; la rendre remet tout.
## Une seule à la fois : en prendre une rend l'autre.
##
## Rien n'est écrit dans la sauvegarde. Mourir, quitter la carte ou charger une partie rend
## donc toujours le héros d'avant, avec sa barre, ses sorts et ses points.
##
## Pour en ajouter une :
##     facons.ajouter("soldat", ["soldat du futur"], prendre, rendre)
## « prendre » renvoie "" ou pourquoi c'est impossible ; « rendre » peut être appelée deux
## fois. Le reste passe par ce que le jeu offre déjà : CarnetSorts.preter(),
## Hud.montrer_ressource() et CombatJoueur.facon.
##
## Au chat : /facon soldat, /facon normal. « /heros style soldat » y mène (chat_lisible.json).
## /facon seul, ou une façon inconnue, répond par la liste de celles d'ici. Une façon
## « à montrer » (le fusil) n'y est que si le héros l'a eue. Ici, /style mène à /facon
## (« ici_sinon », chat_lisible.json).

const Commandes := preload("res://scripts/commandes_terminal.gd")
const COMMANDE := "facon"
const NORMALE := ["normal", "normale", "rien", "heros"]

## [param id] : celle qui commence, "" quand le héros d'avant revient.
signal change(id: String)

var en_cours := ""
## Pourquoi la dernière façon a été rendue (« demandé », « mort », « partie chargée »...) : la
## façon le lit pendant qu'on la rend.
var pourquoi_rendue := ""
var _facons := {}  # id -> {"noms", "prendre", "rendre", "montree"}
var _prises := {}  # id -> true : prises au moins une fois depuis le lancement

@onready var _personnage: Personnage = get_node("/root/Joueur").personnage


func _init() -> void:
	name = "FaconsDeJouer"


func _ready() -> void:
	Commandes.ajouter(COMMANDE, "changer de façon de jouer, ou « normal » pour retrouver ton héros", _commande)
	_personnage.pv_change.connect(_sur_pv)
	_personnage.sorts.pret_perdu.connect(_sur_pret_perdu)


func _exit_tree() -> void:
	rendre("carte quittée")
	_personnage.pv_change.disconnect(_sur_pv)
	_personnage.sorts.pret_perdu.disconnect(_sur_pret_perdu)
	Commandes.oublier(COMMANDE)


## [param montree] : vrai si la liste peut la nommer ; sans elle, toujours.
func ajouter(id: String, noms: Array, prendre_la: Callable, rendre_la: Callable, montree := Callable()) -> void:
	_facons[id] = {"noms": noms, "prendre": prendre_la, "rendre": rendre_la, "montree": montree}


## Les façons que la liste nomme : une cachée seulement si le héros l'a déjà eue.
func connues() -> Array:
	return _facons.keys().filter(func(id: String) -> bool:
		var montree: Callable = _facons[id]["montree"]
		return not montree.is_valid() or _prises.has(id) or montree.call())


## Ce qui s'écrit ici, en une phrase ; [param debut] la commence.
func liste(debut := "Façons de jouer ici") -> String:
	var lignes: Array = connues().map(func(id: String) -> String: return "/facon " + id)
	lignes.append("/facon normal pour retrouver ton héros")
	return "%s : %s." % [debut, ", ".join(lignes.slice(0, -1)) + " ou " + lignes[-1] if lignes.size() > 1 else lignes[0]]


## "" si c'est fait, sinon pourquoi c'est impossible.
func prendre(id: String) -> String:
	if not _facons.has(id):
		return "Façon de jouer inconnue : %s" % id
	if id == en_cours:
		return ""
	rendre("une autre commence")
	var refus: String = _facons[id]["prendre"].call()
	if refus != "":
		return refus
	en_cours = id
	_prises[id] = true
	_noter("commence : " + id)
	change.emit(id)
	return ""


func rendre(pourquoi := "demandé") -> void:
	if en_cours == "":
		return
	var finie := en_cours
	en_cours = ""
	pourquoi_rendue = pourquoi
	_facons[finie]["rendre"].call()
	_noter("finie : %s (%s)" % [finie, pourquoi])
	change.emit("")


func _sur_pv(pv: int, _pv_max: int) -> void:
	if pv <= 0:
		rendre("mort")


func _sur_pret_perdu() -> void:
	rendre("partie chargée")


func _commande(mots: PackedStringArray) -> String:
	var voulue := " ".join(mots).to_lower()
	if voulue == "" or voulue == "liste":
		return liste()
	if voulue in NORMALE:
		rendre()
		return "Te revoilà comme avant."
	for id: String in _facons:
		if voulue == id or voulue in _facons[id]["noms"]:
			var refus := prendre(id)
			return refus if refus != "" else "C'est fait. « /heros style normal » te rend ton héros."
	return liste("« %s » n'est pas une façon de jouer ici, écris" % voulue)


func _noter(message: String) -> void:
	get_node("/root/Debug").noter("facon", message)
