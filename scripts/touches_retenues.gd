extends Node
## =============================================================================
## touches_retenues.gd — Une touche pressée un peu trop tôt n'est pas perdue
## =============================================================================
## Posé par combat_joueur.gd (système « combats_dynamiques »). La capacité demandée
## pendant la fin d'un geste, d'une recharge ou d'un étourdissement part toute seule
## dès qu'elle le peut. Une seule est retenue : la dernière touche l'emporte.

## [param attente] : secondes entre la touche et le départ.
signal partie(id: String, attente: float)

const CombatsDynamiques := preload("res://scripts/combats_dynamiques.gd")
const Etourdissement := preload("res://scripts/etourdissement.gd")
## Au-delà de ce qui était prévu (il recule, il saute...), on oublie.
const MARGE := 0.15

var retenue := ""   ## la capacité qui attend, "" : aucune

var _combat: Node
var _depuis := 0.0


func _ready() -> void:
	_combat = get_parent()


## Lance [param id], ou le retient s'il ne manque presque rien. Faux : ni l'un ni
## l'autre, combat_joueur.gd dit pourquoi.
func presser(id: String) -> bool:
	retenue = ""
	var attente := _attente(id)
	if attente <= 0.0 or attente > float(Catalogue.reglages_combats()["touches"]["retenue_s"]):
		return _combat.lancer(id)
	retenue = id
	_depuis = 0.0
	return true


func _physics_process(delta: float) -> void:
	if retenue == "":
		return
	_depuis += delta
	if not _combat.est_vivant() or _depuis > float(Catalogue.reglages_combats()["touches"]["retenue_s"]) + MARGE:
		retenue = ""
	elif _attente(retenue) <= 0.0:
		var id := retenue
		retenue = ""
		if _combat.lancer(id):
			# Au journal de partie : [combat] touche retenue : coup_puissant, partie 0.12 s après
			get_node("/root/Debug").noter("combat", "touche retenue : %s, partie %.2f s après" % [id, _depuis])
			partie.emit(id, _depuis)


# Secondes avant que [param id] puisse partir ; 0 : tout de suite, ou jamais.
func _attente(id: String) -> float:
	var effet: String = Catalogue.obtenir_capacite(id).get("effet", "")
	var attente: float = _combat.recharge_restante(id)
	var etat := _combat.get_parent().get_node_or_null(Etourdissement.NOM)
	if etat != null:
		attente = maxf(attente, etat.restant)
	# Le bouclier coupe tout ; l'esquive aussi, bouclier levé ou non. Contre un boss, elle ne
	# coupe pas une attaque : elle attend la fin du geste. Une mise à mort, elle la coupe partout.
	# La volte part toujours, au plus tard quand le coup en cours a porté : combat_joueur.gd s'en charge.
	if effet != "blocage" and not effet in CombatsDynamiques.ESQUIVES:
		attente = maxf(attente, _combat.reste_du_geste())
	elif effet == "dash" and not CombatsDynamiques.rythme_vif(get_tree()) and not _combat.met_a_mort():
		attente = maxf(attente, _combat.reste_de_l_attaque())
	return attente
