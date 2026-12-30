extends Node
## =============================================================================
## mana_des_sorts.gd — La mana compte à tout niveau, et un beau geste en rend
## =============================================================================
## Système « mana_a_niveau », réservé à la carte d'essai. Nombres dans
## data/mana_des_sorts.json.
##   - au_prix() : ce que coûte un sort, en part de la barre du niveau. Appelée par
##     personnage.gd (presser()), au lancement comme à l'affichage.
##   - assez() : les sorts laissent toujours de quoi dasher et lever le bouclier.
##   - ce nœud, posé par combat_joueur.gd : une parade ou une esquive parfaite rend de la
##     mana. La mise à mort a déjà la sienne (mise_a_mort.gd).
## Une façon de jouer à part (« facon », le Tisseombre) garde sa propre règle.

## Un beau geste vient de rendre [param mana] points.
signal rendue(geste: String, mana: int)

const CHEMIN := "res://scripts/bdd/data/mana_des_sorts.json"
const SYSTEME := "mana_a_niveau"
const NOM := "ManaDesSorts"

static var _nombres := {}

var _combat: Node
var _repos := 0.0


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	if _nombres.is_empty():
		_nombres = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _nombres


## Vrai si le prix de ce sort suit le niveau.
static func suit_le_niveau(capacite: Dictionary) -> bool:
	return int(capacite.get("cout_mana", 0)) > 0 and actif() and not capacite.has("facon") \
		and not capacite.get("effet", "") in reglages()["prix_fixe"]


## [param capacite] à son prix pour une barre de [param mana_max] (celle du niveau, sans les
## objets). Un talent qui baisse le coût baisse ce prix d'autant. [param ou] : la
## colonne de l'arme en main (force_des_sorts.gd).
static func au_prix(capacite: Dictionary, mana_max: int, ou := "contact") -> Dictionary:
	if not suit_le_niveau(capacite):
		return capacite
	var cout := int(capacite["cout_mana"])
	var id: String = capacite.get("id", "")
	var ecrit := int(Catalogue.obtenir_capacite(id).get("cout_mana", cout))
	var part := float(reglages()["parts"].get(id, ecrit / 10.0)) / 100.0 * float(reglages()["par_arme"][ou]["prix"])
	return capacite.merged({"cout_mana": maxi(roundi(part * mana_max * cout / ecrit), 1)}, true)


## Par combien l'arme multiplie la mana qui remonte pendant un combat.
static func retour(ou: String) -> float:
	return float(reglages()["par_arme"][ou]["retour"]) if actif() else 1.0


## Vrai si [param mana] paie [param capacite] en laissant la réserve des gestes de survie.
static func assez(capacite: Dictionary, mana: int) -> bool:
	return mana - int(capacite["cout_mana"]) >= (int(reglages()["reserve"]) if suit_le_niveau(capacite) else 0)


func _ready() -> void:
	_combat = get_parent()
	_combat.coup_pare.connect(_sur_parade)
	var evite := _combat.get_node_or_null("CoupEvite")
	if evite != null:
		evite.evite.connect(func(_par: Node, _attaque: String, _sort: String) -> void: rendre("esquive_parfaite"))


func _physics_process(delta: float) -> void:
	_repos = maxf(_repos - delta, 0.0)


func _sur_parade(id: String) -> void:
	if _repos > 0.0 or id in reglages()["rendue"]["sans"]:
		return
	_repos = float(reglages()["rendue"]["repos_s"])
	rendre("parade")


## [param geste] : « parade » ou « esquive_parfaite ». Rien pour qui a sa propre façon de jouer.
func rendre(geste: String) -> void:
	if _combat.get("facon") != null:
		return
	var stats: Node = _combat.stats
	var avant: int = stats.mana_courante
	stats.restaurer_mana(ceili(stats.mana_max * float(reglages()["rendue"][geste])))
	var gagnee: int = stats.mana_courante - avant
	if gagnee > 0:
		get_node("/root/Debug").noter("combat", "mana rendue : %d (%s)" % [gagnee, geste.replace("_", " ")])
		rendue.emit(geste, gagnee)
