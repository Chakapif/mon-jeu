extends Node
## =============================================================================
## quatre_coups.gd — Quatre coups de la touche 1 allument les touches 2 et 4
## =============================================================================
## Posé par pouvoirs.gd avec le système « quatre_coups ». Les chiffres sont dans
## styles.json (« quatre_coups »).
##
## Un coup de la touche 1 qui touche compte pour un point, même s'il touche dix ennemis.
## Au dernier point, les touches 2 et 4 s'allument quelques secondes. Ce qu'on frappe
## pendant ce temps ne compte pas, et un coup parti avant un changement non plus : chacun
## garde la « serie » de son départ.
##
## Une touche allumée, c'est la fiche de son sort transformée à l'appui (transformer()) :
## « fois » y dit par combien ses dégâts sont multipliés, et sa clé « allumee »
## (capacites.json) donne ce qui change d'autre. Une fiche qui a « fois » est allumée.
## « lancer » est le compte de cet appui, que tous ses coups se partagent : la part de vie
## déjà rendue et qui l'a donnée (effets_personnage.gd), et qui une de ses flèches a déjà
## soufflé (fleche_explosive.gd). Qui blesse le donne à Debug.annoncer_coup().
##
## Pendant ce temps, l'attente des sorts allumés est mise de côté. Celui qu'on lance repart
## pour la sienne, entière ; l'autre s'éteint et reprend celle qu'il lui restait.
##
## Le temps ne court ni pendant le bond de géant, ni pendant le rebond du piqué.

## Les coups déjà donnés, ou combien il en faut, ont changé.
signal points_change(faits: int, requis: int)
## Les sorts allumés ont changé. [] : tout est éteint.
signal allumage_change(ids: Array)

const SYSTEME := "quatre_coups"

var faits := 0
## Le dé du bouclier, de 0 à 1.
var hasard: Callable = randf

var _combat: Node
var _donnees: Node          # l'autoload Joueur
var _allumees: Array = []
var _reste := 0.0
var _total := 0.0
var _serie := 0
var _de_cote := {}          # sort allumé -> l'attente qu'il lui restait
var _portes: Array = []     # l'arme et la tenue qui ont donné ces points


static func actif() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


static func reglages() -> Dictionary:
	return Styles.reglages()["quatre_coups"]


func _ready() -> void:
	name = "QuatreCoups"
	_combat = get_parent().get_parent()
	_donnees = get_node("/root/Joueur")
	_portes = _arme_et_tenue()


## Combien de coups il faut à [param joueur] : la carte « Trois coups » en enlève un.
static func requis_de(joueur: Node) -> int:
	return maxi(roundi(Styles.valeur(joueur, "coups_a_porter", float(reglages()["coups"]))), 1)


func requis() -> int:
	return requis_de(_donnees)


## Ce que son info-bulle dit de ce sort allumé. "" s'il ne s'allume pas, ou sans le système.
static func explication(joueur: Node, capacite: Dictionary) -> String:
	if not actif():
		return ""
	var barre: Array = joueur.personnage.sorts.obtenir_barre()
	var case := barre.find(capacite.get("id", ""))
	if case < 0 or not case in reglages()["cases"].map(func(c: float) -> int: return int(c)):
		return ""
	var dite := allumer_la_fiche(capacite)
	dite["explication"] = capacite.get("explication_allumee", reglages()["explication_allumee"])
	return "Allumée (%d coups de la touche 1 qui touchent) : %s" % [requis_de(joueur), Styles.explication(dite)]


## Change à chaque allumage, extinction ou remise à zéro : un coup le note en partant.
func serie() -> int:
	return _serie


## Un coup de la touche 1 vient de toucher.
func compter(capacite: Dictionary, serie_au_depart: int) -> void:
	if serie_au_depart != _serie or not _allumees.is_empty() or not Styles.est_un_coup_de_base(capacite["id"]):
		return
	faits += int(reglages()["compte_instantanee"] if capacite.get("instantanee", false) else capacite.get("compte", 1))
	if faits >= requis():
		if touches().is_empty():
			faits = requis() - 1  # rien à allumer : le dernier point attend
		else:
			faits -= requis()
			allumer()
	points_change.emit(faits, requis())


## Allume [param ids], les touches 2 et 4 d'habitude, pour [param reste_s] secondes, -1 : la
## durée entière.
func allumer(reste_s := -1.0, ids := touches()) -> void:
	_total = float(reglages()["duree_s"])
	_reste = _total if reste_s < 0.0 else minf(reste_s, _total)
	_allumees = ids
	_serie += 1
	for id: String in _allumees:
		_de_cote[id] = maxf(_combat.recharge_restante(id), _de_cote.get(id, 0.0))
		_combat.changer_la_recharge(id, 0.0)
	allumage_change.emit(allumees())


func eteindre() -> void:
	if not _allumees.is_empty():
		_eteindre()


# Un sceau posé entre-temps (geler()) peut durer plus que l'attente mise de côté.
func _eteindre() -> void:
	for id: String in _allumees:
		_combat.changer_la_recharge(id, maxf(_combat.recharge_restante(id), _de_cote.get(id, 0.0)))
	_de_cote.clear()
	_allumees = []
	_reste = 0.0
	_serie += 1
	allumage_change.emit([])


## La mort, une autre arme ou une autre tenue : plus un seul point.
func remettre_a_zero() -> void:
	eteindre()
	_serie += 1
	faits = 0
	points_change.emit(faits, requis())


## Ce qu'il porte a changé. Un casque, un bouclier ou un anneau gardent les points.
func suivre_l_equipement() -> void:
	var portes := _arme_et_tenue()
	if portes != _portes:
		_portes = portes
		remettre_a_zero()


func est_allumee(id: String) -> bool:
	return id in _allumees


func allumees() -> Array:
	return _allumees.duplicate()


## Les attentes mises de côté : sort allumé -> secondes. Le vrai dictionnaire : une potion les
## efface, un anneau les raccourcit (combat_joueur.gd).
func de_cote() -> Dictionary:
	return _de_cote


## Reprend une partie quittée. Un fichier abîmé ne donne rien de plus que la règle.
## [param ids] : les sorts encore allumés. Celui que le bouclier n'a pas gardé attend.
func reprendre(coups: int, reste_s: float, ids: Array) -> void:
	faits = clampi(coups, 0, requis() - 1)
	var encore := touches().filter(func(id: String) -> bool: return id in ids)
	if reste_s > 0.0 and not encore.is_empty():
		allumer(reste_s, encore)


## La fiche de ce sort telle qu'elle part : inchangée s'il est éteint. À appeler avant
## Pouvoirs.adapter(), pour que l'arme et les cartes changent aussi ce qui est allumé.
func transformer(capacite: Dictionary) -> Dictionary:
	return allumer_la_fiche(capacite) if est_allumee(capacite.get("id", "")) else capacite


static func allumer_la_fiche(capacite: Dictionary) -> Dictionary:
	var c := capacite.merged(capacite.get("allumee", {}), true)
	c.erase("allumee")
	c["fois"] = 1.0 + float(reglages()["degats_en_plus"])
	c["lancer"] = {"rendu": 0.0, "touches": {}, "souffles": {}}
	for nom in ["etourdit_s", "etourdit_apres_s"]:
		if c.has(nom):
			c[nom] = float(c[nom]) * float(reglages()["part_d_etourdissement"])
	return c


## [param capacite] vient de partir, et sa recharge avec : c'est là, et pas à l'appui, que
## l'allumage se dépense. Un refus ne coûte donc rien. L'autre sort s'éteint, sauf si le
## bouclier le garde : il lui reste alors le même temps.
func noter_le_depart(id: String, capacite: Dictionary) -> void:
	if not est_allumee(id):
		return
	if not capacite.has("fois"):  # il se préparait déjà : son attente viendra après
		_de_cote[id] = _combat.recharge_restante(id)
		_combat.changer_la_recharge(id, 0.0)
		return
	_allumees.erase(id)
	_de_cote.erase(id)
	if _allumees.is_empty() or hasard.call() >= _chance_du_bouclier():
		_eteindre()
	else:
		get_node("/root/Debug").noter("sorts", "le bouclier garde %s allumé, %.1f s encore" % [_allumees[0], _reste])
		allumage_change.emit(allumees())


## Vrai quand le temps ne compte pas : l'appui est fait, le coup en cours ou la garde finit
## d'abord ; ou il est en plein bond, ou en plein rebond. Un simple saut ne l'arrête pas.
func en_pause() -> bool:
	return est_allumee(_combat._appui_garde) or est_allumee(_combat.retenu_par_la_garde()) or _combat.pouvoirs.en_bond()


## Les secondes qui restent, et combien il y en avait.
func temps() -> Vector2:
	return Vector2(_reste, _total)


func _physics_process(delta: float) -> void:
	if _allumees.is_empty() or en_pause():
		return
	_reste = maxf(_reste - delta, 0.0)
	if _reste <= 0.0:
		eteindre()


## Les sorts des touches que la règle allume, sans les cases vides.
func touches() -> Array:
	var barre: Array = _donnees.personnage.sorts.obtenir_barre()
	return reglages()["cases"].filter(func(case: float) -> bool: return int(case) < barre.size() and barre[int(case)] != "").map(
		func(case: float) -> String: return barre[int(case)])


func _chance_du_bouclier() -> float:
	return Styles.chance_de_rester_allumee(_donnees.personnage.equipement.obtenir("bouclier"))


func _arme_et_tenue() -> Array:
	var equipement: Equipement = _donnees.personnage.equipement
	return [equipement.obtenir("arme"), equipement.obtenir("torse")]
