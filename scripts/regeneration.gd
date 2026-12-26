class_name Regeneration
extends Node
## =============================================================================
## regeneration.gd — Remontée des points de vie et de la mana hors combat
## =============================================================================
## Règle : après 5 secondes sans attaquer ni subir de dégâts, les points de vie
## et la mana remontent de 5 par seconde.
##
## Le composant voit tout seul qu'un combat a lieu quand les points de vie ou
## la mana BAISSENT (dégâts subis, capacité payée). Pour une attaque donnée qui
## ne coûte rien, le système de combat appelle signaler_combat().

const DELAI_SANS_COMBAT := 5.0  # secondes
const POINTS_PAR_SECONDE := 5.0

## Le personnage à soigner. S'il n'est pas fourni avant _ready(), c'est le
## joueur : l'autoload "Joueur" s'il existe, sinon un personnage local.
var personnage: Personnage

var _temps_calme := 0.0
var _cumul := 0.0  # fraction de point pas encore rendue
var _pv_vus := 0
var _mana_vue := 0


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


func _physics_process(delta: float) -> void:
	avancer_temps(delta)


## Repart pour 5 secondes d'attente.
func signaler_combat() -> void:
	_temps_calme = 0.0
	_cumul = 0.0


## Fait passer [param duree] secondes (appelé à chaque image physique ; les
## tests l'appellent directement pour ne pas attendre).
func avancer_temps(duree: float) -> void:
	var avant := _temps_calme
	_temps_calme += duree
	# Seule la partie située après le délai compte.
	var duree_utile := _temps_calme - maxf(avant, DELAI_SANS_COMBAT)
	if duree_utile <= 0.0 or not personnage.est_vivant():
		return

	_cumul += duree_utile * POINTS_PAR_SECONDE
	# La petite marge évite qu'une erreur d'arrondi (0.9999999) retarde un point.
	var points := int(_cumul + 0.0001)
	if points <= 0:
		return
	_cumul -= points

	if personnage.obtenir_pv() < personnage.obtenir_pv_max():
		personnage.modifier_pv(points)
	if personnage.obtenir_mana() < personnage.obtenir_mana_max():
		personnage.modifier_mana(points)


func _sur_pv_change(pv: int, _pv_max: int) -> void:
	if pv < _pv_vus:
		signaler_combat()
	_pv_vus = pv


func _sur_mana_change(mana: int, _mana_max: int) -> void:
	if mana < _mana_vue:
		signaler_combat()
	_mana_vue = mana
