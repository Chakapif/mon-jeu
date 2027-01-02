class_name Regeneration
extends Node
## =============================================================================
## regeneration.gd — Remontée des points de vie et de la mana
## =============================================================================
## Règle : après 5 secondes sans attaquer ni subir de dégâts (« hors combat »),
## les points de vie et la mana remontent. Pendant le combat, seule la mana peut
## remonter, à son propre rythme. Les vitesses sont dans data/reglages.json :
##   vie_par_seconde, mana_par_seconde, mana_par_seconde_en_combat : en points ;
##   vie_barre_pleine_s, mana_barre_pleine_s, mana_barre_pleine_en_combat_s : durée pour remplir une
##     barre vide, quel que soit le maximum. Au-dessus de 0, elle remplace la
##     vitesse en points.
##
## Un combat, c'est seulement : un coup reçu (les points de vie BAISSENT, sauf en
## changeant d'équipement), un coup donné (signal coup_donne de l'autoload Joueur,
## ou signaler_combat() du système de combat), ou un ennemi qui vise le héros (il le
## poursuit ou le frappe). La mana qui baisse n'en est pas un : une forme comme celle
## du Vide, ou un sort lancé dans le vide, ne coupe pas le repos.
## Sur la carte d'essai seulement : ailleurs (« mana_payee_est_un_combat » à 1), la mana qui
## baisse est encore un combat, comme avant, et un ennemi qui vise n'en est pas un.

const ManaDesSorts := preload("res://scripts/mana_des_sorts.gd")
const ForceDesSorts := preload("res://scripts/force_des_sorts.gd")
const DELAI_SANS_COMBAT := 5.0  # secondes
const DELAI_AU_PLUS_COURT := 1.5  # avant que la vie remonte, cartes comprises
const ENTRE_DEUX_REGARDS := 0.25  # s : qui le vise, regardé si souvent

## Le personnage à soigner. S'il n'est pas fourni avant _ready(), c'est le
## joueur : l'autoload "Joueur" s'il existe, sinon un personnage local.
var personnage: Personnage

var _temps_calme := 0.0
var _a_combattu := false  # depuis que la carte est ouverte
# Fractions de point pas encore rendues.
var _cumul_pv := 0.0
var _cumul_mana := 0.0
var _pv_vus := 0
var _mana_vue := 0
var _regard_dans := 0.0
var _du_joueur := false  # celui du héros : les ennemis et ses coups le concernent


func _ready() -> void:
	if personnage == null:
		# Par son chemin : écrit "Joueur.", ce script échouerait au contrôle
		# de syntaxe, et l'autoload n'est pas encore enregistré partout.
		var joueur := get_node_or_null("/root/Joueur")
		if joueur != null:
			personnage = joueur.personnage
		else:
			personnage = Personnage.depuis_classe("Héros", Personnage.CLASSE_PAR_DEFAUT)
	_pv_vus = personnage.obtenir_pv()
	_mana_vue = personnage.obtenir_mana()
	personnage.pv_change.connect(_sur_pv_change)
	personnage.mana_change.connect(_sur_mana_change)
	var joueur := get_node_or_null("/root/Joueur")
	_du_joueur = joueur != null and joueur.get("personnage") == personnage
	if _du_joueur and joueur.has_signal("coup_donne"):
		joueur.coup_donne.connect(func(_cible: Node3D, _sort: String, _voulu: int, _pris: int, _evite: String, _critique: bool) -> void:
			if _la_mana_seule_ne_compte_pas():
				signaler_combat())


func _physics_process(delta: float) -> void:
	avancer_temps(delta)
	_regard_dans -= delta
	if _du_joueur and _regard_dans <= 0.0:
		_regard_dans = ENTRE_DEUX_REGARDS
		if _la_mana_seule_ne_compte_pas() and _un_ennemi_le_vise():
			signaler_combat()


static func _la_mana_seule_ne_compte_pas() -> bool:
	return Catalogue.reglage("mana_payee_est_un_combat") <= 0.0


## Vrai si un ennemi vivant poursuit ou frappe le héros, sans mission qui l'en détourne.
func _un_ennemi_le_vise() -> bool:
	for ennemi: Node in get_tree().get_nodes_in_group("ennemis"):
		var etat = ennemi.get("etat")
		if not etat is int or not etat in [1, 2, 3]:  # ennemi.gd : POURSUITE, ATTAQUE, TOUCHE
			continue
		if ennemi.get("_joueur") == null or not ennemi.has_method("est_vivant") or not ennemi.est_vivant():
			continue
		if is_instance_valid(ennemi.get("attire_par")):  # un allié l'attire (allie_vise.gd)
			continue
		var marche = ennemi.get("marche")
		if marche != null and marche.has_method("en_poursuite") and not marche.en_poursuite():
			continue
		return true
	return false


## Repart pour 5 secondes d'attente.
func signaler_combat() -> void:
	# En plein combat, la fraction de mana est gardée : l'effacer à chaque sort
	# ferait perdre des points.
	if _temps_calme >= DELAI_SANS_COMBAT:
		_cumul_mana = 0.0
	_temps_calme = 0.0
	_a_combattu = true
	_cumul_pv = 0.0


## Vrai jusqu'à 5 secondes après la dernière attaque ou le dernier coup reçu.
func en_combat() -> bool:
	return _temps_calme < DELAI_SANS_COMBAT


func _facteur_de_vie() -> float:
	var joueur := get_node_or_null("/root/Joueur")
	if joueur == null or joueur.personnage != personnage or not Styles.actif():
		return 1.0
	return Styles.valeur(joueur, "regeneration", 1.0)


## La même chose, mais fausse à l'ouverture d'une carte, où rien ne s'est encore passé.
func vient_de_combattre() -> bool:
	return _a_combattu and en_combat()


## Fait passer [param duree] secondes (appelé à chaque image physique ; les
## tests l'appellent directement pour ne pas attendre).
func avancer_temps(duree: float) -> void:
	var avant := _temps_calme
	_temps_calme += duree
	if not personnage.est_vivant():
		return
	# Seule la partie située après le délai est hors combat.
	var hors_combat := maxf(_temps_calme - maxf(avant, DELAI_SANS_COMBAT), 0.0)
	# La carte « Régénération » : plus de vie, et plus tôt. La mana n'y gagne rien.
	var facteur := _facteur_de_vie()
	var calme := maxf(_temps_calme - maxf(avant, maxf(DELAI_SANS_COMBAT / facteur, DELAI_AU_PLUS_COURT)), 0.0)

	_cumul_mana += hors_combat * _vitesse_mana("") \
		+ (duree - hors_combat) * _vitesse_mana("_en_combat")
	_cumul_pv += calme * _vitesse_vie() * facteur

	# La petite marge évite qu'une erreur d'arrondi (0.9999999) retarde un point.
	var pv := int(_cumul_pv + 0.0001)
	if pv > 0:
		_cumul_pv -= pv
		if personnage.obtenir_pv() < personnage.obtenir_pv_max():
			if is_inside_tree():  # un test s'en sert sans la scène
				get_node("/root/Debug").annoncer_soin(personnage, "repos")
			personnage.modifier_pv(pv)
	var mana := int(_cumul_mana + 0.0001)
	if mana > 0:
		_cumul_mana -= mana
		if personnage.obtenir_mana() < personnage.obtenir_mana_max():
			personnage.modifier_mana(mana)


# Points de vie rendus par seconde, hors combat.
func _vitesse_vie() -> float:
	var secondes := Catalogue.reglage("vie_barre_pleine_s")
	return personnage.obtenir_pv_max() / secondes if secondes > 0.0 else Catalogue.reglage("vie_par_seconde")


# Points de mana rendus par seconde, [param quand] : "" ou "_en_combat".
func _vitesse_mana(quand: String) -> float:
	var secondes := Catalogue.reglage("mana_barre_pleine%s_s" % quand)
	# La hâte fait partir plus de sorts : la mana suit.
	var rythme := 1.0 + personnage.hate()
	if quand != "":  # chaque arme a son retour de mana (mana_des_sorts.json)
		rythme *= ManaDesSorts.retour(ForceDesSorts.colonne_de(personnage.arme_de_combat()))
	if secondes > 0.0:
		return personnage.obtenir_mana_max() / secondes * rythme
	return Catalogue.reglage("mana_par_seconde" + quand) * rythme


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv < _pv_vus and not personnage.change_d_equipement:
		signaler_combat()
	_pv_vus = pv


# Sur la carte d'essai, la payer n'est pas combattre.
func _sur_mana_change(mana: int, _mana_max: int) -> void:
	if mana < _mana_vue and not personnage.change_d_equipement and not _la_mana_seule_ne_compte_pas():
		signaler_combat()
	_mana_vue = mana
