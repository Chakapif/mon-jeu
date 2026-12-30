extends Node3D
## =============================================================================
## epreuves.gd — Les quatre coins de Jeanzantest, un gardien dans chacun
## =============================================================================
## Système « epreuves » (Jeanzantest), posé par vagues_chateau.gd. Après les vagues 1 à 4, un
## coin s'ouvre : une colonne de lumière, une flèche, un repère sur la carte, et un temps
## avant la vague suivante. Tous les chiffres sont dans bdd/data/epreuves.json.
##
## Où en est l'épreuve : Joueur.assaut.epreuve (assaut.gd), sauvée et effacée avec la partie.
## Ce nœud fait avancer son temps et montre ce qu'elle dit, rien de plus.
##
## Le temps ne coûte rien pendant une carte de niveau : le jeu est en pause. Il continue
## après la mort du gardien, pour que la vague parte quand même.

## Ce qu'il y a à faire a changé (suivi_quetes.gd).
signal change
## Le temps du coin est écoulé : la vague suivante doit partir.
signal alerte(rang: int)

const Assaut := preload("res://scripts/assaut.gd")
const Bulle := preload("res://scripts/bulle_monde.gd")
const Balise := preload("res://scripts/balise_de_coin.gd")
const Fleches := preload("res://scripts/fleches_des_derniers.gd")
const EcranBilan := preload("res://scripts/ecran_bilan.gd")
const CommandeEpreuve := preload("res://scripts/commande_epreuve.gd")
const SYSTEME := "epreuves"
const CHEMIN := "res://scripts/bdd/data/epreuves.json"

static var _lus := {}

var _vagues: Node3D
var _assaut: Assaut
var _balise: Balise
var _rang := 0    # le coin dont les squelettes sont partis, 0 : aucun
var _dit := []    # ce que montrait le suivi


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _lus.is_empty():
		var lu = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
		if lu is Dictionary:
			_lus = lu
		else:
			push_error("epreuves.gd : %s illisible" % CHEMIN)
	return _lus


## Le coin ouvert après la vague [param rang], de 1 à 4 ; {} s'il n'y en a pas.
static func coin(rang: int) -> Dictionary:
	var coins: Array = reglages().get("coins", [])
	return coins[rang - 1] if rang >= 1 and rang <= coins.size() else {}


func _init(vagues: Node3D, assaut: Assaut) -> void:
	name = "Epreuves"
	_vagues = vagues
	_assaut = assaut


func _ready() -> void:
	add_child(Fleches.new(_a_montrer, _vagues.get_node("../Player"), {"actif": true, "nombre": 1}, Balise.DORE))
	add_child(CommandeEpreuve.new(self, _assaut))


# --- Ouvrir, fermer ---------------------------------------------------------------------

## Après la vague [param rang]. Faux si ce coin n'existe pas encore dans le jeu.
func ouvrir(rang: int) -> bool:
	return rang <= int(reglages()["coins_ouverts"]) and forcer(rang)


## Le même, sans regarder « coins_ouverts » (/epreuve). Un seul coin est ouvert à la fois.
func forcer(rang: int) -> bool:
	var lieu := coin(rang)
	if lieu.is_empty():
		return false
	fermer()
	_assaut.epreuve = {"rang": rang, "temps_s": 0.0, "etat": Assaut.AU_COIN, "x": float(lieu["x"]), "z": float(lieu["z"]), "vie": 1.0}
	get_node("/root/Debug").noter("epreuves", "coin %d ouvert : %s" % [rang, lieu["nom"]])
	_accorder()
	return true


func fermer() -> void:
	_assaut.epreuve = {}
	_accorder()


## Vrai aussi une fois le gardien battu, jusqu'au départ de la vague suivante.
func ouverte() -> bool:
	return not _assaut.epreuve.is_empty()


## Secondes avant que la vague suivante parte seule, 0 si c'est fait.
func temps_restant() -> float:
	return maxf(float(reglages()["alerte_s"]) - _assaut.epreuve["temps_s"], 0.0) if ouverte() else 0.0


## Le gardien et sa petite foule, tant qu'ils sont au coin. Personne n'y est encore posé.
func vivants() -> int:
	return 0


# --- Le temps ---------------------------------------------------------------------------

# Partie rouverte : rien ne bouge tant que la carte des chemins n'est pas là.
func _physics_process(delta: float) -> void:
	if not _vagues._navigation.est_prete():
		return
	if ouverte():
		_avancer(delta)
	_accorder()


func _avancer(delta: float) -> void:
	var avant: float = _assaut.epreuve["temps_s"]
	var limite := float(reglages()["alerte_s"])
	if _assaut.epreuve["etat"] == Assaut.VAINCU and (avant >= limite or _vagues.en_cours()):
		fermer()  # battu, et la vague est partie : plus rien à attendre
		return
	_assaut.epreuve["temps_s"] = avant + delta
	if avant < limite and avant + delta >= limite:
		sonner()


## L'alerte, tout de suite. Une seule fois par coin.
func sonner() -> void:
	avancer_a_l_alerte()
	alerte.emit(int(_assaut.epreuve["rang"]))


## Une vague part, d'où que vienne l'ordre : le coin ouvert n'en fera pas partir une autre. Le
## temps ne recule jamais, un gardien peut attendre bien plus longtemps que l'alerte.
func avancer_a_l_alerte() -> void:
	if ouverte():
		_assaut.epreuve["temps_s"] = maxf(_assaut.epreuve["temps_s"], float(reglages()["alerte_s"]))


# --- Ce qu'on voit ----------------------------------------------------------------------

# Tout suit l'état de la partie : un coin ouvert ou fermé, un gardien battu, une partie
# rouverte ou neuve passent par ici sans que personne ait à le dire.
func _accorder() -> void:
	var rang := int(_assaut.epreuve.get("rang", 0))
	if rang != _rang:
		_vider_les_alentours(rang)
	var montre := rang if _assaut.epreuve.get("etat") == Assaut.AU_COIN else 0
	if _balise != null and _balise.rang != montre:
		_balise.queue_free()
		_balise = null
	if montre > 0 and _balise == null:
		_balise = Balise.new(rang)
		add_child(_balise)
		_balise.global_position = _vagues._au_sol(_centre(rang))
	var dit := [rang, montre, ceili(temps_restant()), _vagues.en_cours()]
	if dit != _dit:
		_dit = dit
		change.emit()


# Ceux qui vivent dans le coin s'en vont, et reviennent à sa fermeture : ils frappent trop
# fort pour se battre au milieu d'eux.
func _vider_les_alentours(rang: int) -> void:
	var bulle := get_tree().get_first_node_in_group("postes_ennemis")
	if bulle != null and _rang > 0:
		bulle.laisser_revenir()
	if bulle != null and rang > 0:
		bulle.faire_fuir(_centre(rang), float(reglages()["fuite_rayon_m"]), float(reglages()["fuite_loin_des_yeux_m"]))
	_rang = rang


func _centre(rang: int) -> Vector3:
	return Vector3(coin(rang)["x"], 0.0, coin(rang)["z"])


# La flèche se tait une fois dans le coin.
func _a_montrer() -> Array:
	var heros: Node3D = _vagues.get_node("../Player")
	if _balise == null or Bulle.distance_a_plat(heros.global_position, _balise.global_position) <= float(reglages()["rayon_du_coin_m"]):
		return []
	return [_balise]


## La même forme que vagues_chateau.gd, qui les montre avec les siens.
func suivis() -> Array[Dictionary]:
	if not ouverte():
		return []
	var lieu := coin(int(_assaut.epreuve["rang"]))
	var titre := "%s, %s : %s" % [lieu["nom"], lieu["ou"], lieu["qui"]]
	if _assaut.epreuve["etat"] == Assaut.VAINCU:
		titre = "%s est vaincu" % lieu["qui"]
	var suite := ""
	if temps_restant() > 0.0 and not _vagues.en_cours():
		suite = "La vague %d part dans %s" % [_assaut.prochaine, EcranBilan.duree(ceilf(temps_restant()))]
	return [{"id": "epreuve", "titre": titre.left(1).to_upper() + titre.substr(1), "suite": suite, "objectifs": []}]
