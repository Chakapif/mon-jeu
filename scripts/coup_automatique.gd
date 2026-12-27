extends Node
## =============================================================================
## coup_automatique.gd — L'arme frappe seule, comme dans WoW
## =============================================================================
## Posé par combat_joueur.gd quand le système "auto_attaque_joueur" est allumé.
## Cible hostile à portée d'épée et devant : un coup toutes les
## "auto_attaque_intervalle_s" secondes, sans touche ni mana. Il ne bloque aucune
## capacité ; dû pendant le geste de l'une d'elles, il part juste après.

const Projectile := preload("res://scripts/projectile.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
## La mêlée : sa portée, son dénivelé et son geste sont repris tels quels.
const PORTEE_DE := "coup_puissant"
const GESTE_DE := "coup_rapide"
## Demi-angle, devant le héros, où la cible doit se trouver.
const DEMI_ANGLE := 90.0
const DELAI_IMPACT := 0.2
## Durée du geste : le clip est accéléré pour finir avant le coup suivant.
const DUREE_GESTE := 0.6
## Panneau d'essai « sans attente » : plus long que DELAI_IMPACT, sinon le coup
## suivant remplace le précédent avant qu'il porte.
const INTERVALLE_SANS_ATTENTE := 0.25

## Un coup vient de porter.
signal frappe(cible: Node, degats: int)

var _combat: Node  # combat_joueur.gd
var _joueur: CharacterBody3D
var _attente := 0.0   # secondes avant le prochain coup
var _impact := -1.0   # secondes avant que le coup parti porte
var _cible: Node3D


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()


func _physics_process(delta: float) -> void:
	_attente = maxf(_attente - delta, 0.0)
	if _impact >= 0.0:
		_impact -= delta
		if _impact < 0.0:
			_porter()
	if _attente > 0.0 or _empeche() or not _atteint(_combat._cible_du_clic()):
		return
	_cible = _combat._cible_du_clic()
	_attente = INTERVALLE_SANS_ATTENTE if _combat.sans_recharge \
			else Catalogue.reglage("auto_attaque_intervalle_s")
	_impact = DELAI_IMPACT
	_combat._jouer(Catalogue.obtenir_capacite(GESTE_DE).get("animation", ""), DUREE_GESTE)
	var sons := get_node_or_null("/root/Sons")
	if sons != null:
		sons.jouer("auto_attaque", _joueur.global_position)


# Mort, étourdi, bouclier levé, vol plané, ou geste d'une capacité (dont
# l'incantation).
func _empeche() -> bool:
	return not _combat.est_vivant() or _combat._en_mort() or _combat.en_action() \
		or _combat.has_method("bouclier_leve") and _combat.bouclier_leve() \
		or Etourdissement.est_etourdi(_joueur) \
		or _combat._vol_interdit(Catalogue.obtenir_capacite(PORTEE_DE))


func _atteint(cible: Node3D) -> bool:
	if cible == null or not cible.est_vivant() \
			or cible.has_method("est_neutre") and cible.est_neutre():
		return false
	var capacite := Catalogue.obtenir_capacite(PORTEE_DE)
	var vers := cible.global_position - _joueur.global_position
	vers.y = 0.0
	# Sous les pieds ou sur la tête (vol), il n'y a pas de dos.
	if vers.length() > 0.5 and vers.normalized().dot(_joueur.devant()) < cos(deg_to_rad(DEMI_ANGLE)):
		return false
	return _combat._a_portee(cible, capacite["portee"], capacite.get("hauteur_max", _combat.HAUTEUR_MELEE))


func _porter() -> void:
	_impact = -1.0
	# Mort, étourdi, bouclier levé ou incantation entre le geste et l'impact,
	# ou cible partie : rien.
	if not _combat.est_vivant() or Etourdissement.est_etourdi(_joueur) or _combat.incante() \
			or _combat.has_method("bouclier_leve") and _combat.bouclier_leve() \
			or not is_instance_valid(_cible) or not _atteint(_cible):
		return
	var degats: int = get_node("/root/Joueur").personnage.degats_au_niveau(
		int(Catalogue.reglage("auto_attaque_degats"))) + _combat.bonus_degats
	var ecart := _joueur.global_position.distance_to(_cible.global_position)
	_cible.subir_degats(degats)
	Projectile.journaliser(get_tree(), "auto_attaque", _cible, [[_cible, degats, ecart]])
	var regeneration := _joueur.get_node_or_null("Regeneration")
	if regeneration != null:
		regeneration.signaler_combat()
	frappe.emit(_cible, degats)
