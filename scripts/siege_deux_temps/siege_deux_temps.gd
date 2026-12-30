extends Node
## =============================================================================
## siege_deux_temps.gd — Le siège en deux temps : dix vagues au château, puis la gorge
## =============================================================================
## Système « siege_deux_temps », carte d'essai seulement ; réglages dans
## data/siege_deux_temps.json. Seul point d'entrée du siège : main.gd le pose après les
## vagues ; ce qui viendra ensuite (réparer, recruter, se replier) s'y branche.
##
## Premier temps : les vagues venues seules (vague_seule.gd) sont celles du siège. Elles
## viennent d'elles-mêmes, à l'heure de l'horloge du monde (horloge_du_monde.gd), sans menu
## ni mise en garde ; chacune est plus forte que la précédente, car sa force suit son numéro
## (vagues.gd). Rien n'est réparé entre deux : murs, portes enfoncées et étals pillés gardent
## l'état où la vague les a laissés, dans la partie (chateau_cassable.gd, etals_pilles.gd).
## Après la dixième, le premier temps est fini : « repli », la gorge, pas encore écrite.
##
## Où il en est : Sauvegarde.lieux["siege_deux_temps"] = {"etape", "memoire"} :
##   etape    "vagues" pendant le premier temps, "repli" après la dixième ;
##   memoire  {"avant": numéro de la dernière vague venue avant le siège,
##             "vague": la dernière vague du siège venue, 0 avant la première}.
## Dans la partie : quitter ne fait rien éviter, et la mort qui l'efface refait le siège.

signal vague_annoncee(vague: int)  # ses signes commencent
signal vague_la(vague: int)
signal premier_temps_fini

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const SYSTEME := "siege_deux_temps"
const GROUPE := &"siege_deux_temps"
const DONNEES := "res://scripts/bdd/data/siege_deux_temps.json"
const EVENEMENT := "vagues"  # dans horloge_du_monde.json
const VAGUES := "vagues"
const REPLI := "repli"
const COULEUR := Color("#e0c27a")

var reglages: Dictionary

var _horloge: Node
var _seule: Node  # vague_seule.gd
var _fiche: Dictionary  # la même que dans Sauvegarde.lieux


func _init() -> void:
	name = "SiegeDeuxTemps"


func _ready() -> void:
	add_to_group(GROUPE)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_horloge = Horloge.de(self)
	var vagues := get_parent().get_node_or_null("Vagues")
	_seule = vagues.get_node_or_null("VagueSeule") if vagues != null else null
	if _horloge == null or _seule == null:
		_noter("ni horloge du monde ni vagues venues seules : pas de siège")
		return
	# vague_seule.gd lit la partie et se branche après deux images de physique : le siège
	# passe après elle, et lit son numéro une fois qu'elle l'a choisi.
	for i in 3:
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_relire()
	_horloge.signes_commencent.connect(_sur_signes)
	_horloge.est_la.connect(_sur_arrivee)
	_horloge.fini.connect(_sur_fin)
	_regler()
	_noter("%s, vague %d sur %d" % [etape(), vague(), nombre_de_vagues()])


# --- Ce que demandent les autres ----------------------------------------------------------

func etape() -> String:
	return _fiche.get("etape", VAGUES)


## La dernière vague du siège venue : 0 avant la première.
func vague() -> int:
	return int(_fiche.get("memoire", {}).get("vague", 0))


func nombre_de_vagues() -> int:
	return int(reglages["vagues"])


## Vrai pendant les dix vagues.
func premier_temps() -> bool:
	return etape() == VAGUES


# --- Les vagues ----------------------------------------------------------------------------

# Pendant le premier temps, l'horloge les fait venir plus souvent, et toujours pour de bon.
func _regler() -> void:
	if premier_temps():
		_horloge.rythmes[EVENEMENT] = reglages["entre_s"].duplicate()
		_seule.intentions_ecartees = reglages["intentions_ecartees"].duplicate()
		_noter("rythme du siège : %d à %d s d'une vague à la suivante, jamais %s" % [
			reglages["entre_s"][0], reglages["entre_s"][1], ", ".join(_seule.intentions_ecartees)])
	else:
		_horloge.rythmes.erase(EVENEMENT)
		_seule.intentions_ecartees = []
		_noter("rythme ordinaire des vagues")


# vague_seule.gd a déjà choisi : son numéro a monté si une troupe vient.
func _sur_signes(id: String, _rang: int) -> void:
	if id != EVENEMENT or not premier_temps():
		return
	var n := int(_seule.numero()) - int(_fiche["memoire"]["avant"])
	if n <= vague():
		_noter("des signes, mais aucune troupe : ce n'est pas une vague du siège")
		return
	_fiche["memoire"]["vague"] = mini(n, nombre_de_vagues())
	_noter("vague %d sur %d : elle s'annonce, %d ennemis" % [vague(), nombre_de_vagues(), _seule.restants()])
	get_node("/root/Sauvegarde").demander_sauvegarde()
	vague_annoncee.emit(vague())


func _sur_arrivee(id: String, _rang: int) -> void:
	if id != EVENEMENT or not premier_temps() or vague() == 0:
		return
	_noter("vague %d sur %d : elle est là" % [vague(), nombre_de_vagues()])
	_dire("Vague %d sur %d" % [vague(), nombre_de_vagues()])
	vague_la.emit(vague())


# Battue, repartie, ou arrêtée par /stop : la dixième finie, le premier temps l'est aussi.
func _sur_fin(id: String, _rang: int) -> void:
	if id != EVENEMENT or not premier_temps() or vague() == 0:
		return
	_noter("vague %d sur %d : finie, %d ennemis encore debout, la suivante dans %d s" % [
		vague(), nombre_de_vagues(), _seule.restants(), roundi(_horloge.dans(EVENEMENT))])
	if vague() < nombre_de_vagues():
		return
	_fiche["etape"] = REPLI
	_regler()
	_noter("la dixième vague est passée : premier temps fini, le repli vers la gorge est à venir")
	get_node("/root/Sauvegarde").demander_sauvegarde()
	premier_temps_fini.emit()


# --- La partie -------------------------------------------------------------------------------

# Rien d'écrit, ou illisible : le siège commence maintenant, avec la prochaine vague.
func _relire() -> void:
	var lieux: Dictionary = get_node("/root/Sauvegarde").lieux
	var lu: Variant = lieux.get(SYSTEME)
	if not _lisible(lu):
		if lu != null:
			_noter("siège illisible dans la partie : il recommence")
		lu = {"etape": VAGUES, "memoire": {"avant": int(_seule.numero()), "vague": 0}}
		lieux[SYSTEME] = lu
	_fiche = lu


static func _lisible(lu: Variant) -> bool:
	return lu is Dictionary and lu.get("etape") in [VAGUES, REPLI] and lu.get("memoire") is Dictionary \
		and ["avant", "vague"].all(func(cle: String) -> bool:
			var v: Variant = lu["memoire"].get(cle)
			return (v is int or v is float) and is_finite(v) and v >= 0)


# --- À l'écran et au journal -------------------------------------------------------------------

func _dire(texte: String) -> void:
	_noter("à l'écran : « %s »" % texte)
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, COULEUR)


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("siège", quoi)
