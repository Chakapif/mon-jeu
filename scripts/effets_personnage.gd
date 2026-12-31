extends Node
## =============================================================================
## effets_personnage.gd — Les cartes de personnage qui réagissent au combat
## =============================================================================
## Posé sous Pouvoirs, donc seulement avec les styles. Celles qui changent un simple
## chiffre passent par Styles.valeur() ; ici, ce qui se passe à un instant précis :
##   - Soif de sang : un peu de vie à chaque ennemi tué ;
##   - Épines : un squelette de mêlée qui frappe prend des dégâts, bouclier et bulle
##     compris, sauf si le héros esquivait ;
##   - Seconde chance : relevé au lieu de mourir. La carte s'use.

const CoupDonne := preload("res://scripts/coup_donne.gd")
const CHUTE_DU_CHATEAU := "chute du château"  # vagues_chateau.gd : rien n'en relève
const REPIT_S := 2.0
const RAYON_REPOUSSE := 5.0
const OR := Color(1.0, 0.85, 0.3)

var _pouvoirs: Node
var _combat: Node
var _joueur: CharacterBody3D

@onready var _donnees: Node = get_node("/root/Joueur")


func _init() -> void:
	name = "EffetsPersonnage"


func _ready() -> void:
	_pouvoirs = get_parent()
	_combat = _pouvoirs.get_parent()
	_joueur = _combat.get_parent()
	_combat.frappe_par.connect(_sur_un_coup)
	_donnees.quetes.ennemi_tue.connect(_sur_une_mort)
	_donnees.personnage.derniere_chance = _se_relever


func _exit_tree() -> void:
	_donnees.personnage.derniere_chance = Callable()


func _sur_une_mort(_famille: String) -> void:
	var personnage: Personnage = _donnees.personnage
	var part := Styles.valeur(_donnees, "soif", 0.0)
	if part > 0.0 and personnage.est_vivant():
		personnage.modifier_pv(roundi(personnage.obtenir_pv_max() * part))


# Différé : il est au milieu de son geste, le blesser maintenant changerait son état
# pendant qu'il s'en sert.
func _sur_un_coup(ennemi: Node3D) -> void:
	var degats := epines(_donnees, Styles.valeur(_donnees, "epines", 0.0))
	if degats > 0 and not _pouvoirs.en_esquive():
		_piquer.call_deferred(ennemi, degats)


func _piquer(ennemi: Node3D, degats: int) -> void:
	if is_instance_valid(ennemi) and ennemi.est_vivant():
		get_node("/root/Debug").annoncer_coup("epines")
		CoupDonne.porter(ennemi, degats, false)


## Ce que [param base] retire vraiment : le niveau et l'arme comptent, pas les autres cartes.
static func epines(joueur: Node, base: float) -> int:
	return roundi(joueur.personnage.degats_au_niveau(roundi(base)) * Styles.force(joueur.personnage.equipement.obtenir("arme")))


# Appelé par personnage.gd à la place de la mort. Renvoie la vie rendue, 0 pour mourir.
func _se_relever() -> int:
	var part := Styles.valeur(_donnees, "survie", 0.0)
	if part <= 0.0 or _combat.derniere_attaque == CHUTE_DU_CHATEAU:
		return 0
	var rendus := roundi(_donnees.personnage.obtenir_pv_max() * part)
	_donnees.ameliorations.user("seconde_chance")
	_pouvoirs.proteger(REPIT_S)
	for ennemi: Node3D in get_tree().get_nodes_in_group("ennemis"):
		var ecart := ennemi.global_position - _joueur.global_position
		if ennemi.has_method("repousser") and Vector2(ecart.x, ecart.z).length() <= RAYON_REPOUSSE:
			ennemi.repousser(ecart, RAYON_REPOUSSE)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("amelioration")
	var ciblage := _joueur.get_node_or_null("Ciblage")
	if ciblage != null:
		ciblage.message("Raté. Recommence.", 3.0)
	return maxi(rendus, 1)
