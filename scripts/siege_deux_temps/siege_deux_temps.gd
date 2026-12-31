extends Node
## =============================================================================
## siege_deux_temps.gd — Le siège en deux temps : dix vagues au château, puis la gorge
## =============================================================================
## Système « siege_deux_temps », carte d'essai seulement ; réglages dans
## data/siege_deux_temps.json ; mode d'emploi pour brancher une quête : LISEZMOI.md.
## Seul point d'entrée : main.gd appelle poser(), qui met ce nœud sur la carte d'essai, ou
## l'arrivée dans la gorge (arrivee_gorge.gd) sur le grand siège.
##
## Avant : le siège attend. Il commence avec la quête 10 (« commence_avec_la_quete »), ou par
## /siege ; jusque-là les vagues venues seules restent ordinaires, rien n'est compté.
##
## Premier temps : les vagues venues seules (vague_seule.gd) sont celles du siège. Elles
## viennent d'elles-mêmes, à l'heure de l'horloge du monde (horloge_du_monde.gd), sans menu
## ni mise en garde ; chacune est plus forte que la précédente, car sa force suit son numéro
## (vagues.gd). Rien n'est réparé entre deux : murs, portes enfoncées et étals pillés gardent
## l'état où la vague les a laissés, dans la partie (chateau_cassable.gd, etals_pilles.gd).
##
## Entre deux vagues : réparer (a_reparer.gd), recruter des mercenaires (compagnie.gd),
## allumer les feux d'alarme (lieux/feux/). Tout compte pour la suite.
##
## À l'arrivée de la dixième, la grande porte cède : c'est le repli. Un feu brûle au fond de
## la cour ; un clic droit y fait partir vers la gorge, avec ce qui reste (emporte()). Le grand
## siège (Sauvegarde.partir_en_visite) se joue alors avec le héros du joueur.
##
## Où il en est : Sauvegarde.lieux["siege_deux_temps"] = {"etape", "memoire"} :
##   etape    "attente" (pas commencé), "vagues", "repli" (la porte a cédé), "gorge" (parti) ;
##   memoire  {"avant": numéro de la dernière vague venue avant le siège,
##             "vague": la dernière vague du siège venue, 0 avant la première,
##             (« avant » est relu quand le siège commence)
##             "mercenaires": leur part de vie, [] sans groupe (compagnie.gd),
##             "emporte": ce qui est parti vers la gorge, {} avant,
##             "vague_en_cours": vrai d'une annonce à la fin d'une vague du siège}.
## Dans la partie : quitter ne fait rien éviter, et la mort qui l'efface refait le siège.

signal siege_commence(pourquoi: String)  # la quête 10, ou /siege
signal vague_annoncee(vague: int)  # ses signes commencent
signal vague_la(vague: int)
signal vague_finie(vague: int)
signal porte_cedee                 # la dixième est là : le repli commence
signal depart_vers_la_gorge(emporte: Dictionary)

const Horloge := preload("res://scripts/horloge_du_monde.gd")
const ToucheFouiller := preload("res://scripts/touche_fouiller.gd")
const ZoneACliquer := preload("res://scripts/zone_a_cliquer.gd")
const Flamme := preload("res://scripts/lieux/flamme.gd")
const Compagnie := preload("res://scripts/siege_deux_temps/compagnie.gd")
const ArriveeGorge := "res://scripts/siege_deux_temps/arrivee_gorge.gd"
const Assaut := preload("res://scripts/assaut.gd")
const FEUX := "res://scripts/lieux/feux/feux.gd"
const Commandes := "res://scripts/commandes_terminal.gd"
const SYSTEME := "siege_deux_temps"
const GROUPE := &"siege_deux_temps"
const DONNEES := "res://scripts/bdd/data/siege_deux_temps.json"
const EVENEMENT := "vagues"  # dans horloge_du_monde.json
const ATTENTE := "attente"
const VAGUES := "vagues"
const REPLI := "repli"
const GORGE := "gorge"
const ETAPES := [ATTENTE, VAGUES, REPLI, GORGE]
const CARTE_GORGE := "grand_siege"
const COULEUR := Color("#e0c27a")

## Ce qui part vers la gorge, gardé aussi le temps du changement de carte.
static var emporte_en_route := {}

var reglages: Dictionary
var compagnie: Compagnie

var _horloge: Node
var _vagues: Node
var _seule: Node  # vague_seule.gd
var _fiche: Dictionary  # la même que dans Sauvegarde.lieux
var _repli: Node3D
var _retenues := {}  # clé -> raison : le départ attend (une quête)
var _guette := 0.0   # secondes avant de revoir si la quête 10 a commencé


## Le seul point d'entrée, appelé par main.gd sur chaque carte.
static func poser(carte: Node) -> void:
	var sauvegarde := carte.get_node("/root/Sauvegarde")
	if sauvegarde.carte == CARTE_GORGE and sauvegarde.en_visite() and sauvegarde.visite.get("de", "") == "essai":
		var emporte := vers_la_gorge(carte)
		if not emporte.is_empty():
			carte.add_child(load(ArriveeGorge).new(emporte))
		return
	if Catalogue.systeme_actif(SYSTEME) and Catalogue.systeme_actif(Horloge.SYSTEME) and not Assaut.actif() \
			and carte.has_node("Vagues/VagueSeule"):
		carte.add_child((load("res://scripts/siege_deux_temps/siege_deux_temps.gd") as GDScript).new())


## Le siège de la carte, ou null.
static func de(noeud: Node) -> Node:
	return noeud.get_tree().get_first_node_in_group(GROUPE) if noeud.is_inside_tree() else null


func _init() -> void:
	name = "SiegeDeuxTemps"


func _ready() -> void:
	add_to_group(GROUPE)
	reglages = JSON.parse_string(FileAccess.get_file_as_string(DONNEES))
	_horloge = Horloge.de(self)
	_vagues = get_parent().get_node_or_null("Vagues")
	_seule = _vagues.get_node_or_null("VagueSeule") if _vagues != null else null
	if _horloge == null or _seule == null:
		_noter("ni horloge du monde ni vagues venues seules : pas de siège")
		return
	compagnie = Compagnie.new(self, reglages["mercenaires"])
	add_child(compagnie)
	# vague_seule.gd lit la partie et se branche après deux images de physique : le siège
	# passe après elle, et lit son numéro une fois qu'elle l'a choisi.
	for i in 3:
		await get_tree().physics_frame
	if not is_inside_tree():
		return
	_relire()
	if etape() != GORGE:  # une mort, ou un siège repris : rien n'est plus en route
		emporte_en_route = {}
	_horloge.signes_commencent.connect(_sur_signes)
	_horloge.est_la.connect(_sur_arrivee)
	_horloge.fini.connect(_sur_fin)
	get_node("/root/Sauvegarde").bientot_fermee.connect(enregistrer)
	_regler()
	if etape() != GORGE:  # partis vers la gorge, ils n'y sont plus
		compagnie.remettre(_fiche["memoire"].get("mercenaires", []), vague())
	if etape() == REPLI:
		_allumer_le_repli()
	compagnie.montrer_le_recruteur(etape() != ATTENTE)
	if ResourceLoader.exists(Commandes):
		load(Commandes).ajouter("siege", "le siège en deux temps, pour essayer (mercenaires, vague N, repli, gorge)", commande)
	_noter("%s, vague %d sur %d" % [etape(), vague(), nombre_de_vagues()])


# --- Ce que demandent les autres (LISEZMOI.md) --------------------------------------------

func etape() -> String:
	return _fiche.get("etape", VAGUES)


## La dernière vague du siège venue : 0 avant la première.
func vague() -> int:
	return int(_fiche.get("memoire", {}).get("vague", 0))


func nombre_de_vagues() -> int:
	return int(reglages["vagues"])


## Faux tant que le siège n'a pas commencé (la quête 10, ou /siege).
func commence() -> bool:
	return etape() != ATTENTE


## Le siège commence maintenant : la prochaine vague venue seule est la vague 1. Ce qui est
## déjà en route reste une vague ordinaire. Faux : déjà commencé.
func commencer(pourquoi: String) -> bool:
	if etape() != ATTENTE or _fiche.is_empty():
		return false
	_fiche["etape"] = VAGUES
	_fiche["memoire"]["avant"] = int(_seule.numero())
	_fiche["memoire"]["vague"] = 0
	_noter("le siège commence (%s) : la prochaine vague est la vague 1 sur %d" % [pourquoi, nombre_de_vagues()])
	_regler()
	compagnie.montrer_le_recruteur(true)
	enregistrer()
	siege_commence.emit(pourquoi)
	return true


## Vrai pendant les dix vagues, jusqu'à ce que la porte cède.
func premier_temps() -> bool:
	return etape() == VAGUES


## Vrai quand aucune vague ne s'annonce ni n'est là : on répare, on recrute, on allume.
func entre_deux_vagues() -> bool:
	return premier_temps() and _horloge != null and _horloge.etat(EVENEMENT) == Horloge.ATTENTE


## Dans combien de secondes la prochaine vague s'annonce (signes compris), -1 sans siège.
func prochaine_dans_s() -> float:
	if not premier_temps() or _horloge == null:
		return -1.0
	return maxf(_horloge.dans(EVENEMENT) - float(Catalogue.reglages_horloge()["evenements"][EVENEMENT]["signes_s"]), 0.0)


func ennemis_vivants() -> Array:
	if _vagues == null:
		return []
	return _vagues.ennemis_vivants().filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())


## Une quête retient le départ vers la gorge tant qu'elle ne l'a pas libéré.
func retenir_le_depart(cle: String, raison := "") -> void:
	_retenues[cle] = raison
	_noter("départ retenu par « %s » %s" % [cle, raison])


func liberer_le_depart(cle: String) -> void:
	if _retenues.erase(cle):
		_noter("départ libéré par « %s »" % cle)


## Ce qu'on emporterait si l'on partait maintenant (voir arrivee_gorge.gd).
func emporte() -> Dictionary:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	var pans := 0
	var intacts := 0
	var portes := 0
	if chateau != null:
		for mur: Node in chateau.murs.values():
			pans += 1
			intacts += 1 if mur.etat() == [0, 0] else 0
		for nom: String in chateau.portes:
			portes += 1 if nom != reglages["cede"] and not chateau.portes[nom].est_perce() else 0
	var etals := get_tree().get_first_node_in_group("etals_pilles")
	var debout_etals: int = 0 if etals == null else etals.etals.values().filter(func(e: Node) -> bool: return not e.est_pille()).size()
	var feux: Dictionary = load(FEUX).resultat_dans({"partie": {"lieux": get_node("/root/Sauvegarde").lieux}}) \
		if ResourceLoader.exists(FEUX) else {"feux": 0}
	return {"vague": vague(), "mercenaires": compagnie.debout().map(func(m: Node) -> String: return m.fiche["nom"]),
		"pans": pans, "pans_intacts": intacts, "portes_debout": portes, "etals_debout": debout_etals,
		"feux": int(feux["feux"]), "gorge": reglages["gorge"].duplicate()}


# --- Les vagues ----------------------------------------------------------------------------

# Avant le siège : il guette la quête 10, une fois par seconde.
func _process(delta: float) -> void:
	_guette -= delta
	if _guette > 0.0 or etape() != ATTENTE or _fiche.is_empty():
		return
	_guette = 1.0
	var quete := str(reglages.get("commence_avec_la_quete", ""))
	var histoire := get_node_or_null("/root/Histoire")
	var deroulement: Variant = histoire.get("deroulement") if histoire != null else null
	if quete == "" or deroulement == null:
		return
	var fiche: Dictionary = deroulement.quete_en_cours()
	if str(fiche.get("id", "")) != quete:
		return
	# À partir de son étape « commence_a_l_etape » : avant, on parle encore.
	var ids: Array = fiche.get("etapes", []).map(func(e: Dictionary) -> String: return str(e.get("id", "")))
	var depuis := ids.find(str(reglages.get("commence_a_l_etape", "")))
	if int(deroulement.numero_etape()) >= maxi(depuis, 0):
		commencer("la quête « %s », étape « %s »" % [quete, str(deroulement.etape_en_cours().get("id", ""))])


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
	_fiche["memoire"]["vague_en_cours"] = true
	_noter("vague %d sur %d : elle s'annonce, %d ennemis" % [vague(), nombre_de_vagues(), _seule.restants()])
	enregistrer()
	vague_annoncee.emit(vague())


func _sur_arrivee(id: String, _rang: int) -> void:
	if id != EVENEMENT or not premier_temps() or vague() == 0:
		return
	_noter("vague %d sur %d : elle est là" % [vague(), nombre_de_vagues()])
	_dire("Vague %d sur %d" % [vague(), nombre_de_vagues()])
	compagnie.nouvelle_vague(vague())
	vague_la.emit(vague())
	if vague() >= nombre_de_vagues():
		_ceder()


# Battue, repartie, ou arrêtée par /stop.
func _sur_fin(id: String, _rang: int) -> void:
	if id != EVENEMENT or etape() == GORGE or vague() == 0 or not _fiche["memoire"].has("vague_en_cours"):
		return
	_fiche["memoire"].erase("vague_en_cours")
	compagnie.rendre_toutes_les_routes()
	_noter("vague %d sur %d : finie, %d ennemis encore debout, %d mercenaires debout, la suivante dans %d s" % [
		vague(), nombre_de_vagues(), _seule.restants(), compagnie.debout().size(), roundi(_horloge.dans(EVENEMENT))])
	enregistrer()
	vague_finie.emit(vague())


# --- La porte cède, le repli ---------------------------------------------------------------

func _ceder() -> void:
	var chateau := get_tree().get_first_node_in_group("chateau_cassable")
	var porte: Node = chateau.portes.get(reglages["cede"]) if chateau != null else null
	if porte != null and not porte.est_perce():
		porte.ouverte = false  # ouverte, elle ne prendrait pas le coup
		porte.encaisser(int(porte.reglages["coups"]), porte.global_position, Vector3.ZERO)
	_fiche["etape"] = REPLI
	_regler()
	_noter("la dixième vague est là : %s cède, le repli commence" % (porte.reglages["nom"] if porte != null else "la porte"))
	var nom: String = porte.reglages["nom"] if porte != null else "la porte"
	_dire("%s cède. Repliez-vous vers la gorge." % (nom.left(1).to_upper() + nom.substr(1)))
	_allumer_le_repli()
	enregistrer()
	porte_cedee.emit()


func _allumer_le_repli() -> void:
	if is_instance_valid(_repli):
		return
	var ou: Array = reglages["repli"]["point"]
	_repli = Node3D.new()
	_repli.name = "Repli"
	add_child(_repli)
	_repli.global_position = Vector3(ou[0], ou[1], ou[2])
	Flamme.poser(_repli, Vector3(0.0, 0.3, 0.0), 1.2)
	ZoneACliquer.poser(_repli, Vector3(2.5, 2.5, 2.5), float(reglages["repli"]["portee_m"]), _texte_du_repli, partir)
	_noter("le feu du repli brûle en %s" % [ou])


func _texte_du_repli() -> String:
	return reglages["repli"]["texte"] if etape() == REPLI and _retenues.is_empty() else ""


## Part vers la gorge avec ce qui reste. Faux : pas maintenant, ou une quête retient le départ.
func partir() -> bool:
	if etape() != REPLI:
		return false
	if not _retenues.is_empty():
		_noter("départ refusé : retenu par %s" % [_retenues.keys()])
		return false
	var part := emporte()
	_fiche["etape"] = GORGE
	_fiche["memoire"]["emporte"] = part
	emporte_en_route = part
	enregistrer()
	_noter("départ vers la gorge : %s" % [part])
	depart_vers_la_gorge.emit(part)
	if not get_node("/root/Sauvegarde").partir_en_visite(CARTE_GORGE):
		_fiche["etape"] = REPLI
		_fiche["memoire"].erase("emporte")
		emporte_en_route = {}
		enregistrer()
		_noter("départ impossible maintenant (mort, ou combat qu'on ne quitte pas)")
		return false
	return true


## Ce qui part vers la gorge : celui du voyage en cours, sinon celui de la partie de la carte
## d'essai, écrite au départ. {} : rien n'est parti.
static func vers_la_gorge(noeud: Node) -> Dictionary:
	if not emporte_en_route.is_empty():
		return emporte_en_route
	var chemin: String = noeud.get_node("/root/Sauvegarde").chemin_de("essai")
	var partie: Variant = JSON.parse_string(FileAccess.get_file_as_string(chemin)) if FileAccess.file_exists(chemin) else null
	var la: Variant = partie
	for cle: String in ["partie", "lieux", SYSTEME]:
		la = la.get(cle) if la is Dictionary else null
	if not _lisible(la) or la["etape"] != GORGE or not la["memoire"].get("emporte") is Dictionary:
		return {}
	return la["memoire"]["emporte"]


# --- Pour essayer : /siege ------------------------------------------------------------------

## /siege : où il en est ; mercenaires : cinq sans payer ; vague N : la vague N du siège tout
## de suite ; repli : la porte cède ; gorge : la porte cède et l'on part.
func commande(arguments: PackedStringArray) -> String:
	var mot := arguments[0].to_lower() if not arguments.is_empty() else ""
	if mot in ["mercenaires", "vague", "repli", "gorge"]:
		commencer("/siege %s" % mot)
	match mot:
		"":
			return _ou_il_en_est()
		"mercenaires":
			if etape() == GORGE:
				return "Le siège est déjà parti vers la gorge."
			compagnie.offrir()
			return "Cinq mercenaires, sans payer : ils tiennent la grande porte."
		"vague":
			var n := int(arguments[1]) if arguments.size() > 1 and arguments[1].is_valid_int() else 0
			if n < 1 or n > nombre_de_vagues():
				return "Usage : /siege vague 1 à %d" % nombre_de_vagues()
			return _appeler_la_vague(n)
		"repli", "gorge":
			if etape() in [ATTENTE, VAGUES]:
				_noter("pour essayer : la porte cède sans attendre la dixième (/siege %s)" % mot)
				_fiche["memoire"]["vague"] = nombre_de_vagues()
				_ceder()
			if mot == "repli" or etape() == GORGE:
				return "La porte a cédé : le feu du repli brûle au fond de la cour." if etape() == REPLI \
					else "Le siège est déjà parti vers la gorge."
			if not partir():
				return "Pas de départ maintenant : %s" % (", ".join(_retenues.values()) if not _retenues.is_empty() else "mort, ou combat qu'on ne quitte pas")
			return "En route vers la gorge."
	return "Usage : /siege, /siege mercenaires, /siege vague 1 à %d, /siege repli, /siege gorge" % nombre_de_vagues()


func _ou_il_en_est() -> String:
	var debout := compagnie.debout().size()
	match etape():
		ATTENTE:
			return "Le siège n'a pas commencé : il commence avec la quête 10, ou par /siege vague 1 (%d mercenaires debout)." % debout
		REPLI:
			return "La porte a cédé : repli vers la gorge, %d mercenaires debout." % debout
		GORGE:
			return "Le siège est parti vers la gorge."
	if not entre_deux_vagues():
		return "Vague %d sur %d en cours, %d mercenaires debout." % [vague(), nombre_de_vagues(), debout]
	return "Vague %d sur %d passée, la suivante s'annonce dans %d s, %d mercenaires debout." % [
		vague(), nombre_de_vagues(), roundi(prochaine_dans_s()), debout]


# La vague [param n] du siège s'annonce maintenant, aussi forte qu'à son tour : celles d'avant
# comptent pour passées, ce qui est cassé le reste.
func _appeler_la_vague(n: int) -> String:
	if _horloge.etat(EVENEMENT) != Horloge.ATTENTE:
		return "Une vague est déjà en route : attends qu'elle finisse."
	if is_instance_valid(_repli):
		_repli.queue_free()
	var numero := int(_seule.numero())
	var memoire: Dictionary = _fiche["memoire"]
	_fiche["etape"] = VAGUES
	memoire["avant"] = maxi(numero - (n - 1), 0)
	memoire["vague"] = n - 1
	memoire.erase("emporte")
	memoire.erase("vague_en_cours")
	if numero - int(memoire["avant"]) < n - 1:  # sa force suit le numéro de vague_seule.gd
		_seule._garde["numero"] = int(memoire["avant"]) + n - 1
	_regler()
	var refus: String = _horloge.appeler(EVENEMENT)
	if refus != "":
		return refus
	_noter("pour essayer : la vague %d sur %d vient tout de suite (/siege vague %d)" % [n, nombre_de_vagues(), n])
	enregistrer()
	return "La vague %d sur %d s'annonce : elle est là dans %d s." % [n, nombre_de_vagues(), roundi(_horloge.dans(EVENEMENT))]


# --- La partie -------------------------------------------------------------------------------

## Écrit où en est le siège, mercenaires compris.
func enregistrer() -> void:
	if _fiche.is_empty():
		return
	if compagnie != null:
		_fiche["memoire"]["mercenaires"] = compagnie.etat()
	get_node("/root/Sauvegarde").demander_sauvegarde()


# Rien d'écrit, ou illisible : le siège attend la quête 10.
func _relire() -> void:
	var lieux: Dictionary = get_node("/root/Sauvegarde").lieux
	var lu: Variant = lieux.get(SYSTEME)
	if not _lisible(lu):
		if lu != null:
			_noter("siège illisible dans la partie : il recommence")
		lu = {"etape": ATTENTE, "memoire": {"avant": int(_seule.numero()), "vague": 0, "mercenaires": []}}
		lieux[SYSTEME] = lu
	_fiche = lu


static func _lisible(lu: Variant) -> bool:
	if not (lu is Dictionary and lu.get("etape") in ETAPES and lu.get("memoire") is Dictionary):
		return false
	var memoire: Dictionary = lu["memoire"]
	return ["avant", "vague"].all(func(cle: String) -> bool:
			var v: Variant = memoire.get(cle)
			return (v is int or v is float) and is_finite(v) and v >= 0) \
		and memoire.get("mercenaires", []) is Array \
		and (memoire.get("mercenaires", []) as Array).all(func(p: Variant) -> bool: return (p is float or p is int) and p >= 0 and p <= 1) \
		and memoire.get("emporte", {}) is Dictionary and memoire.get("vague_en_cours", false) is bool


# --- À l'écran et au journal -------------------------------------------------------------------

func _dire(texte: String) -> void:
	_noter("à l'écran : « %s »" % texte)
	var butin := ToucheFouiller.butin_joueur(self)
	if butin != null:
		butin.message(texte, COULEUR)


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("siège", quoi)
