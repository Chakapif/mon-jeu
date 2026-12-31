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
##     mana. La mise à mort a déjà la sienne (mise_a_mort.gd) ;
##   - rendre_d_un_talent() : tout ce que les talents rendent, dans la limite d'une réserve
##     qui se remplit lentement (« talents »).
## Une façon de jouer à part (« facon », le Tisseombre) garde sa propre règle.

## Un beau geste vient de rendre [param mana] points.
signal rendue(geste: String, mana: int)

const CHEMIN := "res://scripts/bdd/data/mana_des_sorts.json"
const SYSTEME := "mana_a_niveau"
const NOM := "ManaDesSorts"

static var _nombres := {}

var _combat: Node
var _garde_payee := false  # une même garde levée ne rend qu'une fois, même contre un coup en morceaux
var _reserve := 0.0  # part de la barre que les talents peuvent encore rendre
var _miettes := 0.0  # moins d'un point, gardé pour la fois suivante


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
	_combat.capacite_lancee.connect(func(c: Dictionary) -> void:
		if c.get("effet", "") == "blocage":
			_garde_payee = false)
	var evite := _combat.get_node_or_null("CoupEvite")
	if evite != null:
		evite.evite.connect(func(_par: Node, _attaque: String, _sort: String) -> void: rendre("esquive_parfaite"))


func _physics_process(delta: float) -> void:
	var regle: Dictionary = reglages()["talents"]
	_reserve = minf(_reserve + float(regle["par_s"]) * delta, float(regle["au_plus"]))


func _sur_parade(id: String) -> void:
	if _garde_payee or id in reglages()["rendue"]["sans"]:
		return
	_garde_payee = true
	# Parer avec une arme à deux mains laisse passer une part du coup.
	var deux_mains: bool = _combat.has_method("part_subie") and _combat.part_subie() > 0.0
	rendre("parade_deux_mains" if deux_mains else "parade")


## [param geste] : « parade », « parade_deux_mains » ou « esquive_parfaite ». Rien pour qui a sa propre façon de jouer.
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


## Le talent [param quoi] (« talents » de mana_des_sorts.json) rend sa part, [param fois] fois,
## dans la limite de la réserve. [param raison], au journal ; "" : rien n'y est écrit. Renvoie
## les points gagnés.
func rendre_d_un_talent(quoi: String, raison: String, fois := 1.0) -> int:
	if _combat.get("facon") != null:
		return 0
	var stats: Node = _combat.stats
	var part := minf(float(reglages()["talents"][quoi]) * fois, _reserve)
	_reserve -= part
	var voulue: float = part * stats.mana_max + _miettes
	_miettes = voulue - floorf(voulue)
	var avant: int = stats.mana_courante
	if voulue >= 1.0:
		stats.restaurer_mana(floori(voulue))
	var gagnee: int = stats.mana_courante - avant
	if raison != "":
		get_node("/root/Debug").noter("talents", "%s : %d de mana" % [raison, gagnee])
	return gagnee
