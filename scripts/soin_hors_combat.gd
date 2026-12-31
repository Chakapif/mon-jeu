extends RefCounted
## =============================================================================
## soin_hors_combat.gd — La vie d'un boss remonte peu à peu quand plus personne ne se bat
## =============================================================================
## Un par boss. coup() à chaque coup, donné ou reçu ; avancer() à chaque image. Réglages :
## data/soin_des_boss.json. Le boss garde sa vie dans la partie comme avant : jeu fermé, rien ne remonte.

const CHEMIN := "res://scripts/bdd/data/soin_des_boss.json"
const PAS_S := 1.0  # par petits pas : pas une écriture par image

static var _lus := {}

var calme_s := 0.0
var _depuis_s := 0.0
var _pv_vus := -1


static func reglages() -> Dictionary:
	if _lus.is_empty():
		_lus = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return _lus


func coup() -> void:
	calme_s = 0.0


## Vrai si sa vie vient de remonter. [param tout_de_suite] : sans attendre « sans_coup_s ».
func avancer(delta: float, personnage: Personnage, tout_de_suite := false) -> bool:
	var pv := personnage.obtenir_pv()
	if pv < _pv_vus:
		coup()
	_pv_vus = pv
	calme_s += delta
	var pv_max := personnage.obtenir_pv_max()
	if pv <= 0 or pv >= pv_max or not tout_de_suite and calme_s < float(reglages()["sans_coup_s"]):
		_depuis_s = 0.0
		return false
	_depuis_s += delta
	if _depuis_s < PAS_S:
		return false
	_pv_vus = mini(pv + maxi(roundi(pv_max * _depuis_s / float(reglages()["tout_en_s"])), 1), pv_max)
	_depuis_s = 0.0
	personnage.definir_pv(_pv_vus)
	return true
