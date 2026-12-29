extends Node
## =============================================================================
## debug_sorts.gd — Quand un sort part, redevient prêt, ou ne part pas
## =============================================================================
## Module de debug.gd (--debug). Écrit dans le journal de combat (debug_combat.gd) :
##   {"quoi":"sort","sort":"foudre","case":"foudre","etat":"utilisé","cible":...,
##    "mana_avant":1000,"mana":940,"recharge_s":6}   puis   {... "etat":"prêt"}
##   {"quoi":"incantation", ... "etat":"début" | "finie" | "interrompue", "pourquoi"}
##   {"quoi":"refus","sort":"foudre","pourquoi":"recharge","reste_s":2.1,"appuis":12}
##   {"quoi":"effet","a":"joueur","nom":"étourdi","etat":"début" | "fin"}
##   {"quoi":"attaque","de":"dragon_boss#3","avec":"souffle","etat":"lancée" |
##    "touchée" | "évitée"}
## Format complet : README_debug.md. Lecture : outils/lire_partie.py combat.
##
## Le combat ne sait rien de ce fichier : on lit ses temps de recharge une fois par
## image physique. Il ne dit que ce qui ne se devine pas : pourquoi un sort est
## refusé ou coupé (Debug.noter_refus, noter_coupure).

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Boss := preload("res://scripts/boss.gd")
const Gardien := preload("res://scripts/gardien.gd")

const AUTO := "auto_attaque"
const REFUS_S := 1.0  # des appuis plus rapprochés que cela tiennent en une ligne
const GESTE_S := 3.0  # un geste du dragon qui n'a pas touché d'ici là est évité
## Les phases d'un boss qui sont une attaque -> son nom dans les données.
const PHASES := {"PIED": "pied", "RECUL": "souffle", "SOUFFLE": "souffle",
	"BALANCE": "charge", "CHARGE": "charge", "METEORES": "meteores"}

var _combat: Node  # combat_joueur.gd de la carte ouverte
var _automatique: Node
var _joueur: Node
var _temps := 0.0  # secondes de jeu, sans les pauses : pour les durées
var _restes := {}       # case -> secondes de recharge vues à l'image d'avant
var _partis := {}       # case -> [sort, quand]
var _incantation := {}  # la capacité en préparation
var _incante_depuis := 0.0
var _refus := {}        # ligne ouverte, tant qu'on insiste
var _premier_appui := 0.0
var _dernier_appui := 0.0
var _effets := {}       # [identifiant, nom] -> depuis quand
var _boss: Array[Node] = []
var _attaques := {}     # identifiant, ou « identifiant nom » (annoncer) -> {de, avec, limite, touchee}

@onready var _debug: Node = get_node("/root/Debug")


func _ready() -> void:
	set_physics_process(_debug.module("combat") != null)


func _physics_process(delta: float) -> void:
	_temps += delta
	var joueur := get_tree().get_first_node_in_group("joueur")
	if joueur == null:
		return
	if joueur != _joueur:
		_brancher(joueur)
	_voir_les_recharges(delta)
	if not is_same(_combat._incantation, _incantation):
		_voir_l_incantation()
	noter_effet("joueur", "blocage", _combat.bouclier_leve())
	noter_effet("joueur", "étourdi", Etourdissement.est_etourdi(joueur))
	_voir_les_boss()
	if not _refus.is_empty() and _temps - _dernier_appui > REFUS_S:
		_finir_le_refus()


func _noter(evenement: Dictionary) -> void:
	_debug.module("combat").noter(evenement)


# Une carte vient de s'ouvrir : rien de l'ancienne ne dure.
func _brancher(joueur: Node) -> void:
	_finir_le_refus()
	for cle: Array in _effets.keys():
		noter_effet(cle[0], cle[1], false)
	_joueur = joueur
	_combat = joueur.get_node("CombatJoueur")
	_automatique = _combat.get_node_or_null("CoupAutomatique")
	_restes.clear()
	_partis.clear()
	_incantation = {}
	_attaques.clear()
	_combat.capacite_lancee.connect(_sur_lancee)
	var sorts: CarnetSorts = get_node("/root/Joueur").personnage.sorts
	if not sorts.change.is_connected(_noter_la_barre):
		sorts.change.connect(_noter_la_barre)
	_noter_la_barre()


## Les sorts à disposition : un sort jamais lancé se voit aussi.
func _noter_la_barre() -> void:
	var cases: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	_noter({"quoi": "barre", "cases": cases.filter(func(id: String) -> bool: return id != "")})


# --- Les sorts du joueur --------------------------------------------------------

func _sur_lancee(capacite: Dictionary) -> void:
	if not _incantation.is_empty():
		_noter({"quoi": "incantation", "sort": _incantation["id"], "etat": "finie",
			"apres_s": _temps - _incante_depuis})
		_incantation = {}
	# Avec un arc, « tir_puissant » part de la case « coup_puissant » : c'est elle
	# qui se recharge.
	var case: String = capacite["id"]
	for cle: String in _combat._recharges:
		if _combat._recharges[cle] > _restes.get(cle, 0.0):
			case = cle
	var bouclier: bool = capacite.get("effet", "") == "blocage"  # rechargé une fois baissé
	_utiliser(case, capacite["id"], _combat._cible if capacite.get("visee", "") == "ennemi_proche" else null,
		float(capacite["cout_mana"]), capacite["delai_recharge"] if bouclier else _combat.recharge_restante(case))
	_restes[case] = _combat.recharge_restante(case)


func _utiliser(case: String, sort: String, cible, cout: float, recharge: float) -> void:
	_finir_le_refus()
	_partis[case] = [sort, _temps]
	var mana: int = _combat.stats.mana_courante
	_noter({"quoi": "sort", "sort": sort, "case": case, "etat": "utilisé",
		"cible": _debug.id_de(cible) if is_instance_valid(cible) else null,
		"mana_avant": mana + int(cout), "mana": mana, "recharge_s": recharge})


func _voir_les_recharges(delta: float) -> void:
	for case: String in _combat._recharges:
		_voir_une_recharge(case, _combat._recharges[case], delta)
	if _automatique != null:
		var attente: float = _automatique._attente
		if attente > _restes.get(AUTO, 0.0):
			_utiliser(AUTO, AUTO, _automatique._cible, 0.0, attente)
			_restes[AUTO] = attente
		else:
			_voir_une_recharge(AUTO, attente, delta)


func _voir_une_recharge(case: String, reste: float, delta: float) -> void:
	var avant: float = _restes.get(case, 0.0)
	if reste == avant:
		return
	_restes[case] = reste
	# Plus que le temps passé : un effet l'a raccourcie.
	var gagne := avant - reste - delta
	if reste > 0.0 and gagne < 0.01:
		return
	var parti: Array = _partis.get(case, [case, _temps])
	var ligne := {"quoi": "sort", "sort": parti[0], "case": case, "etat": "prêt" if reste <= 0.0 else "raccourci",
		"apres_s": _temps - parti[1]}
	if gagne >= 0.01:
		ligne["gagne_s"] = gagne
	_noter(ligne)


func _voir_l_incantation() -> void:
	if not _incantation.is_empty():  # ni lancée, ni coupée par noter_coupure()
		noter_coupure("?")
	_incantation = _combat._incantation
	if _incantation.is_empty():
		return
	_incante_depuis = _temps
	_finir_le_refus()
	_noter({"quoi": "incantation", "sort": _incantation["id"], "etat": "début",
		"duree_s": _incantation["incantation_s"],
		"cible": _debug.id_de(_combat._cible) if is_instance_valid(_combat._cible) else null})


## Voir Debug.noter_coupure().
func noter_coupure(pourquoi: String) -> void:
	if _incantation.is_empty():
		return
	_noter({"quoi": "incantation", "sort": _incantation["id"], "etat": "interrompue",
		"pourquoi": pourquoi, "apres_s": _temps - _incante_depuis})
	_incantation = {}


## Voir Debug.noter_refus(). Un joueur qui insiste ne remplit pas le journal.
func noter_refus(sort: String, pourquoi: String, reste := 0.0) -> void:
	if _refus.get("sort") != sort or _refus.get("pourquoi") != pourquoi:
		_finir_le_refus()
		_refus = {"quoi": "refus", "sort": sort, "pourquoi": pourquoi, "appuis": 0}
		_premier_appui = _temps
		if reste > 0.0:
			_refus["reste_s"] = reste
	_refus["appuis"] += 1
	_dernier_appui = _temps


func _finir_le_refus() -> void:
	if _refus.is_empty():
		return
	_refus["pendant_s"] = _dernier_appui - _premier_appui
	_noter(_refus)
	_refus = {}


# --- Les effets qui durent ------------------------------------------------------

## Voir Debug.noter_effet(). Rappelé sans changement, ne fait rien.
func noter_effet(qui, nom: String, actif: bool) -> void:
	var id: String = qui if qui is String else _debug.id_de(qui)
	var cle := [id, nom]
	if actif == _effets.has(cle):
		return
	var ligne := {"quoi": "effet", "a": id, "nom": nom,
		"etat": "début" if actif else "fin"}
	if actif:
		_effets[cle] = _temps
	else:
		ligne["duree_s"] = _temps - _effets[cle]
		_effets.erase(cle)
	_noter(ligne)


# --- Les attaques des boss, des gardiens et du dragon ---------------------------

## Appelé par debug_ennemis.gd pour chaque ennemi.
func suivre(ennemi: Node) -> void:
	if ennemi is Boss or ennemi is Gardien:
		_boss.append(ennemi)
	elif ennemi.is_in_group("dragons_volants") and ennemi.get_parent().has_signal("geste_commence"):
		var dragon := ennemi.get_parent()
		dragon.geste_commence.connect(func(genre: String) -> void: _lancer(ennemi, genre, GESTE_S))
		dragon._attaques.attaque_annoncee.connect(func(genre: String) -> void: _lancer(ennemi, genre))
		dragon._attaques.attaque_finie.connect(func(_genre: String) -> void: _finir(_debug.id_de(ennemi)))


func _voir_les_boss() -> void:
	for i in range(_boss.size() - 1, -1, -1):
		var boss := _boss[i]
		if not is_instance_valid(boss):
			_boss.remove_at(i)
			continue
		if not boss.is_inside_tree():
			continue
		var nom := ""
		if boss is Boss:
			nom = PHASES.get(boss.Phase.keys()[boss.phase], "") if boss.est_vivant() and boss.en_combat() else ""
		elif not boss.zones.is_empty():  # un gardien : ses zones rouges
			nom = boss.reglage["attaque"]
		var id: String = _debug.id_de(boss) if nom != "" or boss.has_meta("id_partie") else ""
		if _attaques.get(id, {}).get("avec", "") != nom:
			_finir(id)
			if nom != "":
				_lancer(boss, nom)
	for id: String in _attaques.keys():
		if _temps > _attaques[id]["limite"]:
			_finir(id)


func _lancer(qui: Node, avec: String, limite_s := INF) -> void:
	var id: String = _debug.id_de(qui)
	_finir(id)
	_attaques[id] = {"de": id, "avec": avec, "limite": _temps + limite_s, "touchee": false}
	_noter({"quoi": "attaque", "de": id, "avec": avec, "etat": "lancée"})


## Voir Debug.noter_attaque(). La même, encore en l'air, est jugée avant de repartir.
func annoncer(id: String, avec: String, dans_s: float) -> void:
	var cle := id + " " + avec
	_finir(cle)
	_attaques[cle] = {"de": id, "avec": avec, "limite": _temps + dans_s, "touchee": false}
	_noter({"quoi": "attaque", "de": id, "avec": avec, "etat": "lancée"})


## Le joueur est atteint, blessé ou non (étourdi, paré). Voir Debug.noter_touche().
func toucher(id: String, avec: String) -> void:
	for cle: String in [id, id + " " + avec]:
		var attaque: Dictionary = _attaques.get(cle, {})
		if attaque.get("avec") == avec and not attaque["touchee"]:
			attaque["touchee"] = true
			_noter({"quoi": "attaque", "de": id, "avec": avec, "etat": "touchée"})


func _finir(id: String) -> void:
	if _attaques.has(id):
		if not _attaques[id]["touchee"]:
			_noter({"quoi": "attaque", "de": _attaques[id]["de"], "avec": _attaques[id]["avec"], "etat": "évitée"})
		_attaques.erase(id)
