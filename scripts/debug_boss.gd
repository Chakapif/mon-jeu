extends Node
## =============================================================================
## debug_boss.gd — Chaque combat de boss : son début, ses étapes, sa fin, sa durée
## =============================================================================
## Module de debug.gd (--debug). Dans le fichier de partie :
##   [boss] début : dragon_boss#3, vie 5000, en (…) ; joueur niveau 12, vie 900 sur 1000, arme epee
##   [boss] étape finie : combat final, BARRIERE, 12 s, vie du joueur 850
##   [boss] fin : dragon_boss#3, vaincu en 132 s ; infligé 5000 en 84 coups ; reçu 420 en 6 coups ;
##     1 paré ; attaques : 12 évitées, 5 touchées ; 3 potions ; vie du joueur 430 sur 1000
## « vaincu », « perdu » (le joueur est mort), « abandonné » (il a fui), « quitté ».
##
## Les boss ne savent rien de ce fichier : on écoute leurs signaux, et quatre fois par
## seconde ceux qui n'en ont pas. Qui se bat : boss.gd, gardien.gd, le dragon volant, le
## combat final et le miniboss de chaque plateforme. Un nouveau boss qui hérite de
## boss.gd est suivi tout seul. Les comptes viennent du journal de combat.

const Boss := preload("res://scripts/boss.gd")
const Gardien := preload("res://scripts/gardien.gd")

const PAS_S := 0.25
const FINAL := "combat final"
const DEHORS := "DEHORS"


class Combat:
	var nom := ""
	var contre := ""     # identifiant de l'adversaire ; "" : tout ce que vit le joueur compte
	var debut := 0.0
	var etape := 0.0     # début de l'étape en cours
	var etapes := 0
	var issue := ""      # "" tant qu'il dure
	var duree := 0.0
	var image_de_fin := 0
	var comptes := {"donnes": 0, "infliges": 0, "recus": 0, "pris": 0, "pares": 0,
		"évitée": 0, "touchée": 0, "potions": 0}


var _combats := {}  # nom -> Combat
var _gardiens: Array[Node] = []
var _temps := 0.0   # secondes de jeu, sans les pauses
var _avant_de_regarder := 0.0
var _personnage: Personnage
var _image_de_la_mort := -1
var _final: Node
var _etape_finale := DEHORS
var _depuis_l_etape := 0.0
var _plateforme: Node

@onready var _debug: Node = get_node("/root/Debug")


func _exit_tree() -> void:
	for nom: String in _combats.keys():
		_finir(nom, "quitté")
	_ecrire_les_fins(true)


func _physics_process(delta: float) -> void:
	_temps += delta
	_avant_de_regarder -= delta
	if _avant_de_regarder > 0.0:
		return
	_avant_de_regarder = PAS_S
	_ecrire_les_fins()
	_ecouter_le_joueur()
	_voir_les_gardiens()
	_voir_le_final()


func _ecouter_le_joueur() -> void:
	var personnage: Personnage = get_node("/root/Joueur").personnage
	if personnage != _personnage:
		_personnage = personnage
		personnage.pv_change.connect(_sur_pv_du_joueur)


func _sur_pv_du_joueur(pv: int, _pv_max: int) -> void:
	if pv > 0:
		return
	_image_de_la_mort = Engine.get_physics_frames()
	for nom: String in _combats:
		_finir(nom, "perdu")


# --- Les boss de la carte ---------------------------------------------------------

## Appelé par debug_ennemis.gd pour chaque ennemi.
func suivre(ennemi: Node) -> void:
	if ennemi is Boss:
		ennemi.etat_change.connect(_sur_etat.bind(ennemi))
	elif ennemi is Gardien:
		_gardiens.append(ennemi)
		ennemi.mort.connect(_vaincu.bind(ennemi))
	elif ennemi.is_in_group("dragons_volants"):
		ennemi.blesse.connect(func(_degats: int) -> void: _commencer_contre(ennemi))
		ennemi.mort.connect(_vaincu.bind(ennemi))
		if ennemi.get_parent().has_signal("geste_commence"):
			ennemi.get_parent().geste_commence.connect(func(_genre: String) -> void:
				if is_instance_valid(ennemi):
					_commencer_contre(ennemi))
	else:
		return
	ennemi.tree_exiting.connect(func() -> void: _finir(_debug.id_de(ennemi), "quitté"))


func _sur_etat(_ancien: int, nouveau: int, boss: Node) -> void:
	if nouveau == boss.Etat.ATTAQUE:
		_commencer_contre(boss)
	elif nouveau == boss.Etat.MORT:
		_vaincu(boss)
	elif nouveau == boss.Etat.RETOUR:
		_finir(_debug.id_de(boss), "abandonné")


func _vaincu(ennemi: Node) -> void:
	if ennemi.personnage.est_vivant():  # retiré par l'évènement, sans qu'on l'ait tué
		_finir(_debug.id_de(ennemi), "renvoyé")
		return
	_commencer_contre(ennemi)  # tué d'un seul coup : il n'avait pas encore riposté
	_finir(_debug.id_de(ennemi), "vaincu, il peut être relevé" if ennemi.get("retenir_mort") == true else "vaincu")


# Un gardien n'a pas de signal : il se bat dès qu'il est « actif ».
func _voir_les_gardiens() -> void:
	for i in range(_gardiens.size() - 1, -1, -1):
		var gardien := _gardiens[i]
		if not is_instance_valid(gardien) or not gardien.est_vivant():
			_gardiens.remove_at(i)
		elif gardien.actif:
			_commencer_contre(gardien)


func _commencer_contre(ennemi: Node) -> void:
	var id: String = _debug.id_de(ennemi)
	_commencer(id, id, ", vie %d, en %s" % [ennemi.personnage.obtenir_pv(), _debug.lieu(ennemi.global_position)])


# --- Le combat final ----------------------------------------------------------------

func _voir_le_final() -> void:
	var final := get_tree().get_first_node_in_group("boss_final")
	if final != _final:
		_final = final
		_etape_finale = DEHORS
		if final != null:
			final.etape_changee.connect(_sur_etape_finale)
			final.tree_exiting.connect(_sur_final_quitte)
	if final == null or final.plateforme == _plateforme:
		return
	_plateforme = final.plateforme
	if _plateforme == null:
		return
	var nom := _nom_du_miniboss(_plateforme.element)
	_plateforme.miniboss_vaincu.connect(func() -> void: _finir(nom, "vaincu"))
	# La première étape est déjà partie : seules les suivantes finissent la précédente.
	for annonce: String in ["phase_commencee", "vie_commencee"]:
		if _plateforme.has_signal(annonce):
			_plateforme.connect(annonce, func(_rang: int, _rappel := false) -> void: _sur_phase(nom))


func _nom_du_miniboss(element: String) -> String:
	return "miniboss " + element


func _sur_etape_finale(etape: int) -> void:
	var nom: String = _final.Etape.keys()[etape]
	if _etape_finale != DEHORS:
		_noter("étape finie : %s, %s, %.0f s, %s" % [FINAL, _etape_finale, _temps - _depuis_l_etape, _vie()])
	if _etape_finale == "PLATEFORME":
		for combat: Combat in _combats.values():
			if combat.nom.begins_with(_nom_du_miniboss("")):
				_finir(combat.nom, "pas vaincu")
	_etape_finale = nom
	_depuis_l_etape = _temps
	match nom:
		DEHORS:
			_finir(FINAL, "quitté")
		"FIN":
			_finir(FINAL, "vaincu")
		_:
			_commencer(FINAL)
			if nom == "PLATEFORME":
				_commencer(_nom_du_miniboss(_final.regles.suivant()))


func _sur_final_quitte() -> void:
	for combat: Combat in _combats.values():
		if combat.contre == "":
			_finir(combat.nom, "quitté")
	_final = null
	_plateforme = null


func _sur_phase(nom: String) -> void:
	var combat: Combat = _combats.get(nom)
	if combat == null or combat.issue != "":
		return
	combat.etapes += 1
	_noter("étape finie : %s, n° %d, %.0f s, %s" % [nom, combat.etapes, _temps - combat.etape, _vie()])
	combat.etape = _temps


# --- Un combat ------------------------------------------------------------------------

func _commencer(nom: String, contre := "", suite := "") -> void:
	if _combats.has(nom):
		if _combats[nom].issue == "":
			return
		_ecrire_la_fin(_combats[nom])
	var combat := Combat.new()
	combat.nom = nom
	combat.contre = contre
	combat.debut = _temps
	combat.etape = _temps
	_combats[nom] = combat
	var heros: Personnage = get_node("/root/Joueur").personnage
	var arme: String = heros.equipement.obtenir("arme")
	_noter("début : %s%s ; joueur niveau %d, vie %d sur %d, arme %s%s" % [nom, suite, heros.obtenir_niveau(),
		heros.obtenir_pv(), heros.obtenir_pv_max(), arme if arme != "" else "aucune", _aides()])


## Un évènement du journal de combat, au moment où il s'écrit (debug_combat.gd).
func compter(ligne: Dictionary) -> void:
	for combat: Combat in _combats.values():
		var comptes := combat.comptes
		var fois: int = ligne.get("coups", 1)
		match ligne["quoi"]:
			"coup":
				if ligne["de"] == "joueur" and combat.contre in ["", ligne["a"]]:
					comptes["donnes"] += fois
					comptes["infliges"] += ligne["pris"]
				elif ligne["a"] == "joueur" and combat.contre in ["", ligne["de"]]:
					if ligne.get("evite") == "bouclier":
						comptes["pares"] += fois
					elif ligne["pris"] > 0:
						comptes["recus"] += fois
						comptes["pris"] += ligne["pris"]
			"attaque":
				if combat.contre in ["", ligne["de"]] and comptes.has(ligne["etat"]):
					comptes[ligne["etat"]] += 1
			"vie":
				if ligne["a"] == "joueur" and str(ligne["par"]).begins_with("potion"):
					comptes["potions"] += 1


func _finir(nom: String, issue: String) -> void:
	var combat: Combat = _combats.get(nom)
	if combat == null or combat.issue != "":
		return
	combat.issue = issue
	combat.duree = _temps - combat.debut
	combat.image_de_fin = Engine.get_physics_frames()


# Écrit une image plus tard : le dernier coup est alors au journal de combat.
func _ecrire_les_fins(toutes := false) -> void:
	for combat: Combat in _combats.values():
		if combat.issue != "" and (toutes or combat.image_de_fin < Engine.get_physics_frames() - 1):
			_ecrire_la_fin(combat)


func _ecrire_la_fin(combat: Combat) -> void:
	if _debug.module("combat") != null:
		_debug.module("combat").tout_ecrire()
	_combats.erase(combat.nom)
	# À la mort du joueur, un boss rentre chez lui dans la même image.
	if combat.image_de_fin == _image_de_la_mort and not combat.issue.begins_with("vaincu"):
		combat.issue = "perdu"
	var c := combat.comptes
	_noter("fin : %s, %s en %.0f s ; infligé %d en %d coups ; reçu %d en %d coups ; %d parés ; attaques : %d évitées, %d touchées ; %d potions ; %s%s" % [
		combat.nom, combat.issue, combat.duree, c["infliges"], c["donnes"], c["pris"], c["recus"], c["pares"],
		c["évitée"], c["touchée"], c["potions"], _vie(), _aides()])


func _vie() -> String:
	var heros: Personnage = get_node("/root/Joueur").personnage
	return "vie du joueur %d sur %d" % [heros.obtenir_pv(), heros.obtenir_pv_max()]


# Un combat gagné sans pouvoir mourir ne se compare pas aux autres.
func _aides() -> String:
	var aides := ""
	var corps := get_tree().get_first_node_in_group("joueur") if is_inside_tree() else null
	if get_node("/root/Joueur").personnage.immortel:
		aides += ", immortel"
	if get_node("/root/Joueur").personnage.plancher_pv > 0:
		aides += ", essai sans mort"  # essai_mj.gd
	if corps != null and corps.get_node("StatsVitales").invincible:
		aides += ", invincible"
	return aides


func _noter(message: String) -> void:
	_debug.noter("boss", message)
