extends Node
## =============================================================================
## arrivee_gorge.gd — L'arrivée dans la gorge, avec ce qu'on a sauvé du château
## =============================================================================
## Posé par siege_deux_temps.gd (poser()) sur le grand siège, quand on y arrive depuis la
## carte d'essai après le repli. Il règle la nuit qui commence (nuit.gd) d'après ce qui est
## parti (siege_deux_temps.gd, emporte()), puis la fait repartir de son début :
##   soldats     à chaque poste, tous les lanciers et archers de la nuit si assez de mercenaires
##               sont debout, sinon un de chaque ; la réserve de la grande salle ne change pas ;
##   munitions   les pierres au-dessus de la porte, selon les pans de mur intacts ;
##   préparatifs un étai déjà posé par porte du château encore debout.
## Sans mise en garde : la phrase d'avant l'assaut est celle de « gorge.phrase ».
## Seule la copie de la nuit en cours change : nuit.json reste tel quel. Les feux d'alarme
## comptent déjà pour les cavaliers de l'aube (charge.gd, qui lit la partie).
## Choix provisoires : « gorge » de data/siege_deux_temps.json.

## Pas « arrive » : sons_jeu.gd y reconnaît un projectile.
signal nuit_reglee(emporte: Dictionary, regle: Dictionary)

const GROUPE := &"arrivee_gorge"

var emporte: Dictionary
## Ce qui a été réglé : {"par_poste", "pierres", "etais"}.
var regle := {}


func _init(ce_qui_vient: Dictionary) -> void:
	name = "ArriveeGorge"
	emporte = ce_qui_vient


func _ready() -> void:
	add_to_group(GROUPE)
	var nuit: Node = get_tree().get_first_node_in_group(&"grand_siege")
	if nuit == null:
		_noter("pas de nuit dans la gorge : rien à régler")
		return
	regle = ce_que_ca_donne(emporte, nuit.reglages)
	var places: Array = nuit.reglages["defenseurs"]["places"]
	nuit.reglages["defenseurs"]["places"] = places.slice(0, int(regle["par_poste"]))
	nuit.reglages["defenseurs"]["archers"] = nuit.reglages["defenseurs"]["archers"].slice(0, int(regle["par_poste"]))
	nuit.reglages["preparatifs"]["pierres"]["nombre"] = int(regle["pierres"])
	# Une vraie mort, sans mise en garde : la nuit ne dit plus « tu meurs ».
	if emporte.get("gorge", {}).has("phrase"):
		nuit.reglages["la_mort"]["phrase"] = emporte["gorge"]["phrase"]
	nuit.recommencer()
	nuit.porte.poser_des_etais(int(regle["etais"]))
	_noter("arrivée dans la gorge après la vague %d : %d mercenaires (%s), %d pans intacts sur %d, %d portes debout, %d étals debout, %d feux d'alarme" % [
		int(emporte.get("vague", 0)), emporte.get("mercenaires", []).size(), ", ".join(emporte.get("mercenaires", [])),
		int(emporte.get("pans_intacts", 0)), int(emporte.get("pans", 0)), int(emporte.get("portes_debout", 0)),
		int(emporte.get("etals_debout", 0)), int(emporte.get("feux", 0))])
	_noter("la nuit est réglée : %d défenseurs (%d lanciers et autant d'archers par poste), %d pierres, %d étais" % [
		nuit.defenseurs.size(), int(regle["par_poste"]), int(regle["pierres"]), nuit.porte.etais])
	nuit_reglee.emit(emporte, regle)


## Ce que vaut [param ce_qui_vient] pour la nuit : {"par_poste", "pierres", "etais"}.
static func ce_que_ca_donne(ce_qui_vient: Dictionary, reglages_nuit: Dictionary) -> Dictionary:
	var gorge: Dictionary = ce_qui_vient.get("gorge", {})
	var places: int = reglages_nuit["defenseurs"]["places"].size()
	var mercenaires: int = ce_qui_vient.get("mercenaires", []).size()
	var par_poste := places if mercenaires >= int(gorge.get("deux_par_poste", 3)) else mini(1, places)
	var pans := maxi(int(ce_qui_vient.get("pans", 0)), 1)
	var part := float(ce_qui_vient.get("pans_intacts", 0)) / pans
	var pierres := maxi(roundi(float(gorge.get("pierres_au_plus", 3)) * part), int(gorge.get("pierres_au_moins", 1)))
	var etais := mini(int(ce_qui_vient.get("portes_debout", 0)), int(gorge.get("etais_au_plus", 2)))
	return {"par_poste": par_poste, "pierres": pierres, "etais": etais}


func _noter(quoi: String) -> void:
	get_node("/root/Debug").noter("siège", "gorge : " + quoi)
