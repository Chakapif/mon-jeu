extends Node
## =============================================================================
## mise_a_mort.gd — Achever un ennemi presque mort, d'un coup spécial
## =============================================================================
## Posé par combat_joueur.gd (système « mise_a_mort », carte d'essai). Contre l'ennemi
## désigné, à portée de main et à bout de vie, la touche 1 devient la mise à mort :
##   - l'ennemi est tenu, son coup en cours est arrêté ; il meurt au bout du geste ;
##   - le héros ne bouge plus et rien ne le protège : les autres peuvent le frapper.
##     Une esquive coupe le geste et relâche l'ennemi ;
##   - réussie, elle rend un peu de vie et de mana.
## « À bout » : moins de « vie » de sa vie, ou « vie_etourdi » s'il est étourdi. Jamais un
## boss, un gardien ou un éléphant (ennemi.repoussable()), ni pendant le combat final.
## Avec un arc ou une arbalète, le geste est un coup de pied.
##
## Le coup lui-même est une capacité ordinaire (capacites.json, champ « acheve »).
## Réglages : data/coups_d_adresse.json. Dessin : signes_adresse.gd.

signal commencee(proie: Node3D)
signal reussie(proie: Node3D, vie: int, mana: int)

const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const Controles := preload("res://scripts/controles_ennemi.gd")
const SYSTEME := "mise_a_mort"
const NOM := "MiseAMort"
const AU_PIED := "mise_a_mort_pied"
const MARGE := 0.2  # secondes : la prise dure un peu plus que le geste

var _combat: Node
var _reglages: Dictionary
var _prise: Prise
var _nom_proie := ""
# Mort, l'ennemi finit par être libéré : lu ici, il vaut alors null.
var _proie: Node3D:
	get:
		return _proie if is_instance_valid(_proie) else null


## Ce qui tient l'ennemi : un de ses « gestes » (ennemi.gd), comme un étourdissement. Il ne
## compte pas comme un contrôle, et ne se refuse donc pas.
class Prise extends Node:
	var reste := 0.0

	func tenir(delta: float) -> bool:
		var ennemi: CharacterBody3D = get_parent()
		reste -= delta
		if reste <= 0.0:
			lacher()
			return false
		ennemi.velocity = Vector3(0.0, 0.0 if ennemi.is_on_floor() else ennemi.velocity.y - ennemi.gravite * delta, 0.0)
		ennemi.move_and_slide()
		return true

	func tient() -> bool:
		return reste > 0.0

	func annuler() -> bool:
		return false

	func lacher() -> void:
		reste = 0.0
		get_parent().gestes.erase(self)
		queue_free()


static func active() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _ready() -> void:
	_combat = get_parent()
	_reglages = Catalogue.reglages_adresse()["mise_a_mort"]
	_combat.capacite_lancee.connect(_sur_capacite)
	get_node("/root/Joueur").coup_donne.connect(_sur_coup_donne)


## La case où se fait la mise à mort, -1 : pas dans la barre.
func case() -> int:
	return _combat._barre().find(_reglages["a_la_place_de"])


## Vrai si [param ennemi] peut être achevé, où qu'il soit.
func a_bout(ennemi: Node) -> bool:
	if ennemi == null or not "gestes" in ennemi or not ennemi.est_vivant() or not ennemi.repoussable() \
			or ennemi.pv_max <= 0 or _combat_final():
		return false
	var controles := ennemi.get_node_or_null("Controles")
	var etourdi: bool = controles != null and controles.etourdi()
	return ennemi.personnage.obtenir_pv() <= ennemi.pv_max * float(_reglages["vie_etourdi" if etourdi else "vie"])


## Le sort que la touche de [param id] lance en ce moment : la mise à mort si l'ennemi désigné
## est à bout, à portée de main, et si elle est prête. Sinon [param id], comme d'habitude.
func a_la_place_de(id: String) -> String:
	return _le_coup() if id == _reglages["a_la_place_de"] and prete() else id


func prete() -> bool:
	var cible: Node3D = _combat._cible_du_clic()
	if case() < 0 or not a_bout(cible):
		return false
	var fiche := Catalogue.obtenir_capacite(_le_coup())
	return _combat.recharge_restante(fiche["id"]) <= 0.0 \
		and _combat._a_portee(cible, fiche["portee"], fiche["hauteur_max"])


## Vrai pendant le geste : le héros ne bouge pas (player.gd).
func en_cours() -> bool:
	return _proie != null and _combat._effet_dans >= 0.0


func _le_coup() -> String:
	var arme: String = get_node("/root/Joueur").personnage.equipement.obtenir("arme")
	var fiche := Catalogue.capacite_selon_arme(_reglages["a_la_place_de"], arme)
	return SYSTEME if fiche.get("effet", "") == "frappe" else AU_PIED


func _combat_final() -> bool:
	return get_tree().get_nodes_in_group("boss_final").any(func(combat: Node) -> bool:
		return combat.has_method("en_cours") and combat.en_cours())


func _sur_capacite(capacite: Dictionary) -> void:
	if not capacite.get("acheve", false):
		return
	_proie = _combat._cible
	_nom_proie = get_node("/root/Debug").id_de(_proie)
	var controles := Controles.de(_proie)
	if controles != null:
		controles.interrompre()
	_proie._impact_dans = -1.0
	if controles == null or not controles.a_terre():  # couché, il ne se redresse pas pour mourir
		_proie._jouer(_proie.anim_touche, true)
	_prise = Prise.new()
	_prise.name = "Prise"
	# Le geste vient de partir : son délai n'est pas encore compté dans combat_joueur.gd.
	_prise.reste = float(CombatsDynamiques.presser(capacite, get_tree()).get("delai_impact", 0.0)) + MARGE
	_proie.add_child(_prise)
	_proie.gestes.push_front(_prise)
	commencee.emit(_proie)


func _physics_process(_delta: float) -> void:
	if _nom_proie == "" or _combat._effet_dans >= 0.0:
		return
	# Le geste est fini sans mise à mort : coupé, ou l'ennemi est tombé avant.
	_noter("mise à mort coupée : %s relâché" % _nom_proie if _proie != null and _proie.est_vivant() \
		else "mise à mort sans effet : %s était déjà tombé" % _nom_proie)
	_relacher()


func _sur_coup_donne(cible: Node3D, sort: String, _voulu: int, pris: int, _evite: String, _critique: bool) -> void:
	if _nom_proie == "" or cible != _proie or not sort in [SYSTEME, AU_PIED]:
		return
	if cible.est_vivant():
		_noter("mise à mort manquée : %s a tenu, %d de vie perdue" % [_nom_proie, pris])
		_relacher()
		return
	if pris <= 0:
		return  # il était déjà mort : _physics_process le dira
	var personnage: Personnage = get_node("/root/Joueur").personnage
	var avant := [personnage.obtenir_pv(), personnage.obtenir_mana()]
	get_node("/root/Debug").annoncer_soin(personnage, SYSTEME)
	_combat.stats.soigner(ceili(_combat.stats.pv_max * float(_reglages["rend_vie"])))
	_combat.stats.restaurer_mana(ceili(_combat.stats.mana_max * float(_reglages["rend_mana"])))
	var vie := personnage.obtenir_pv() - int(avant[0])
	var mana := personnage.obtenir_mana() - int(avant[1])
	_noter("mise à mort : %s, +%d vie, +%d mana" % [_nom_proie, vie, mana])
	reussie.emit(cible, vie, mana)
	_relacher()


func _relacher() -> void:
	if is_instance_valid(_prise) and not _prise.is_queued_for_deletion():
		_prise.lacher()
	_prise = null
	_proie = null
	_nom_proie = ""


func _noter(ligne: String) -> void:
	get_node("/root/Debug").noter("combat", ligne)
