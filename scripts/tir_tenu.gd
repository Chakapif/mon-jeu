extends Node
## =============================================================================
## tir_tenu.gd — Une touche gardée enfoncée : le tir repart dès qu'il le peut
## =============================================================================
## Posé par combat_joueur.gd quand le système « styles » est allumé. Il ne s'occupe que des
## capacités « tant_que_tenue » (capacites.json) : un appui donne une flèche, la touche
## gardée en donne une à chaque fin de recharge. La boule de feu aussi, après sa préparation.
##
## Relâcher, mourir, changer d'arme, ouvrir une fenêtre ou le chat l'arrêtent net : il faut
## un nouvel appui. Étourdi, sans mana ou cible hors d'atteinte, il attend en silence ; bouclier
## levé aussi, sauf avec le système « coups_en_garde ». Il ne coupe aucun autre sort, et chacun
## d'eux passe devant lui (combat_joueur.gd, suit_un_tir_tenu()).

const Etourdissement := preload("res://scripts/etourdissement.gd")
const Viseur := preload("res://scripts/viseur.gd")
## Tapée jusqu'à tant de secondes trop tôt, la flèche part quand même.
const TROP_TOT_S := 0.35

var _combat: Node
var _joueur: CharacterBody3D
var _id := ""      # le tir demandé, "" : aucun
var _case := 0
var _due := false  # cet appui n'a pas encore donné sa flèche


func _ready() -> void:
	_combat = get_parent()
	_joueur = _combat.get_parent()


## La case [param case] vient d'être demandée. Vrai : la flèche part, ou partira dès qu'elle
## le pourra.
func presser(case: int, id: String) -> bool:
	_case = case
	_id = id
	var attente := _attente()
	_due = attente > 0.0 and (attente <= TROP_TOT_S or _tenue())
	return _due or _combat.lancer(id)


func en_cours() -> bool:
	return _id != ""


func arreter() -> void:
	_id = ""


# Le chat, le menu et le choix d'une carte mettent le jeu en pause.
func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_PAUSED:
		arreter()


func _physics_process(_delta: float) -> void:
	if not en_cours():
		return
	var attente := _attente()
	var tenue := _tenue()
	if _doit_cesser() or not tenue and not (_due and attente <= TROP_TOT_S):
		arreter()
	elif attente <= 0.0 and not (tenue and _empeche()):
		_due = false
		_combat.lancer(_id)


# Une case cliquée à la souris n'est pas tenue : une seule flèche. Les mêmes touches que
# dans hud.gd ; une manette aurait sa place ici.
func _tenue() -> bool:
	return Input.is_physical_key_pressed((KEY_1 + _case) as Key)


# Secondes avant que la prochaine flèche puisse partir : sa recharge, et le geste d'un autre
# sort.
func _attente() -> float:
	return maxf(_combat.recharge_restante(_id), 0.0 if _combat.suit_un_tir_tenu() else _combat.reste_du_geste(_id))


func _doit_cesser() -> bool:
	return not _combat.est_vivant() or _combat._en_mort() or not _id in _combat._barre() or _une_fenetre_est_ouverte()


func _une_fenetre_est_ouverte() -> bool:
	var monde := _joueur.get_parent()
	return monde.has_node("Hud") and monde.get_node("Hud").un_panneau_est_ouvert() \
		or monde.has_node("Carte") and monde.get_node("Carte").est_ouverte() \
		or monde.has_node("Dialogue") and monde.get_node("Dialogue").est_ouvert()


# Ce qui passera tout seul : le joueur n'a pas lâché, rien ne le lui répète à chaque image.
func _empeche() -> bool:
	var fiche := Catalogue.obtenir_capacite(_id)
	var cible: Node3D = _combat._cible_du_clic()
	return Etourdissement.est_etourdi(_joueur) or _combat._vol_interdit(fiche) \
		or _combat.stats.mana_courante < int(fiche["cout_mana"]) \
		or cible != null and fiche.get("visee", "") != Viseur.VISEE and _combat._refus_de_visee(cible, fiche) != ""
