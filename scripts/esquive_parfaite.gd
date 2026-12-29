extends Node
## =============================================================================
## esquive_parfaite.gd — Une esquive au dernier moment rend le prochain sort immédiat
## =============================================================================
## Posé par combat_joueur.gd (système « esquive_parfaite », carte d'essai). C'est
## coup_evite.gd qui reconnaît le coup évité de justesse ; ici, la récompense :
##   - un sort de la barre s'incante : le prochain part sans incantation, même en
##     courant, pendant « sort_immediat_s ». Il coûte toujours son mana. Les sorts de
##     « jamais » (le soin) s'incantent quand même et ne la dépensent pas ;
##   - aucun ne s'incante : la touche 1 est prête tout de suite.
## C'est le seul cas où un sort devient immédiat. Rien ne change pour qui n'esquive pas
## au bon moment. Réglages : data/coups_d_adresse.json. Dessin : signes_adresse.gd.

## Le prochain sort à incantation part tout de suite, pendant [param duree] secondes.
signal offerte(duree: float)
## Le sort immédiat est parti, ou le temps est passé.
signal finie(utilisee: bool)
## Sans sort à incantation : la touche 1 est prête.
signal rendue

const SYSTEME := "esquive_parfaite"
const NOM := "EsquiveParfaite"

var reste := 0.0   ## secondes pendant lesquelles le prochain sort est immédiat

var _combat: Node
var _duree := 0.0


static func active() -> bool:
	return Catalogue.systeme_actif(SYSTEME)


func _ready() -> void:
	_combat = get_parent()
	_duree = float(Catalogue.reglages_adresse()["esquive_parfaite"]["sort_immediat_s"])
	_combat.get_node("CoupEvite").evite.connect(_sur_evite)
	_combat.capacite_lancee.connect(_sur_capacite)
	_combat.stats.pv_change.connect(func(pv: int, _pv_max: int) -> void:
		if pv <= 0:
			_finir(false))


## Les cases de la barre dont le sort peut devenir immédiat.
func cases_a_incantation() -> Array:
	var joueur := get_node("/root/Joueur")
	var barre: Array = joueur.personnage.sorts.obtenir_barre()
	return range(barre.size()).filter(func(i: int) -> bool:
		return _peut_etre_immediat(joueur.capacite(barre[i])))


func _peut_etre_immediat(capacite: Dictionary) -> bool:
	return float(capacite.get("incantation_s", 0.0)) > 0.0 \
		and not capacite.get("id", "") in Catalogue.reglages_adresse()["esquive_parfaite"]["jamais"]


## [param capacite] telle qu'elle part : sans incantation si une esquive l'a offert.
func offrir(capacite: Dictionary) -> Dictionary:
	if reste <= 0.0 or not _peut_etre_immediat(capacite):
		return capacite
	return capacite.merged({"incantation_s": 0.0, "immediat": true}, true)


func _sur_evite(_par: Node, attaque: String, _sort: String) -> void:
	if not cases_a_incantation().is_empty():
		reste = _duree
		_noter("esquive parfaite (%s) : le prochain sort est immédiat pendant %.1f s" % [attaque, _duree])
		offerte.emit(_duree)
		return
	var barre: Array = get_node("/root/Joueur").personnage.sorts.obtenir_barre()
	if barre.is_empty() or barre[0] == "":
		return
	_combat._recharges[barre[0]] = 0.0
	_combat._signaler_recharge(barre[0])
	_noter("esquive parfaite (%s) : %s est prêt" % [attaque, barre[0]])
	rendue.emit()


func _sur_capacite(capacite: Dictionary) -> void:
	if capacite.get("immediat", false):
		_noter("sort immédiat : %s, %.1f s après l'esquive" % [capacite["id"], _duree - reste])
		_finir(true)


func _physics_process(delta: float) -> void:
	if reste > delta:
		reste -= delta
	elif reste > 0.0:
		_noter("sort immédiat perdu : pas lancé à temps")
		_finir(false)


func _finir(utilisee: bool) -> void:
	if reste > 0.0:
		reste = 0.0
		finie.emit(utilisee)


func _noter(ligne: String) -> void:
	get_node("/root/Debug").noter("combat", ligne)
