extends RefCounted
## =============================================================================
## paroles.gd — Une étape où l'on va parler à quelqu'un, ou se tenir quelque part, aux touches
## =============================================================================
## Pour l'essai ciblé (essai_combats_10_13.gd) : les étapes « parler » des quêtes 13 à 18, et la scène
## du lutrin (14, « ciel »), sans /histoire_passer. Le pilote de l'alpha a les siennes.
## À pied, en se battant s'il le faut (defense.gd), F à portée, Échap (12_le_visiteur/parler.gd).
## Même interface qu'un module : debut, image, fin, bilan.

const Mains := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Tenir := preload("res://outils/pilote_combats/tenir.gd")
const Parler := preload("res://outils/pilote_combats/12_le_visiteur/parler.gd")
const Portes := preload("res://outils/pilote_combats/12_le_visiteur/portes.gd")
const MainsDesPortes := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Montee := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd")
const Recit := preload("res://scripts/histoire/recit.gd")
const Y_RESTER := ["14_vorndrak/ciel"]
const MAX_S := 700.0   # une vague au château peut durer (048834)

var bilan := {}

var _mains
var _vivres
var _tenir
var _parler
var _montee = null
var _cle := ""
var _temps := 0.0
var _echec := ""


func sait(cle: String, etape: Dictionary) -> bool:
	return cle in Y_RESTER or str(etape.get("type", "")) == "parler"


func debut(pilote: SceneTree, etape: Dictionary) -> bool:
	_cle = pilote._histoire.deroulement.cle_de_l_etape()
	if not sait(_cle, etape):
		return false
	var heros := pilote._joueur as CharacterBody3D
	_temps = 0.0
	_echec = ""
	_parler = null
	_mains = Mains.new(pilote, heros)
	_mains.noter = Callable(pilote, "_noter")
	_vivres = Vivres.new(_mains, pilote, heros)
	_vivres.noter = _mains.noter
	var la: Array = etape.get("lieu", [heros.global_position.x, 0.0, heros.global_position.z])
	_tenir = Tenir.new(_mains, _vivres, pilote, heros, Vector3(float(la[0]), float(la[1]), float(la[2])), 2.5)
	var portes := Portes.new(MainsDesPortes.new(pilote), {})
	_tenir.detour = portes.a_cote_des_portes
	if not _cle in Y_RESTER:
		_parler = Parler.new(_mains, _tenir.defense, pilote, heros, Recit.pnj_de(str(etape["qui"])))
		_parler.detour = portes.a_cote_des_portes
	return true


func image(pilote: SceneTree, _etape: Dictionary) -> bool:
	_temps += 1.0 / 60.0
	if not pilote._heros_vivant() or _temps > MAX_S:
		return false
	if _redescendre(pilote):
		return true
	if _parler == null:
		_tenir.jouer()
	elif not _parler.jouer():
		_echec = _parler.echec
		return false
	_mains.appliquer(1.0 / 60.0)
	return true


# Posé sur une île après Vorndrak : tout droit vers la cour, il tombait de trente-quatre mètres
# (047673). Il redescend par les ponts et l'escalier (montee.gd).
func _redescendre(pilote: SceneTree) -> bool:
	if _montee == null:
		if pilote._joueur.global_position.y < 8.0 or not pilote._joueur.is_on_floor():
			return false
		_montee = Montee.new(MainsDesPortes.new(pilote))
		if not _montee.sur_les_iles() or _montee.preparer_descente() != "":
			_montee = null
			return false
	if pilote._joueur.global_position.y < 2.0 or not _montee.jouer(1.0 / 60.0):
		_montee._mains.lacher_tout()
		_montee = null
		return false
	_montee._mains.livrer()
	return true


# L'étape passe dès que la conversation s'ouvre : elle est refermée ici, avant la suite.
func fin(pilote: SceneTree, _etape: Dictionary) -> void:
	for i in 180:
		if _parler == null or not pilote._heros_vivant() or _parler.ferme():
			break
		_parler.fermer()
		_mains.appliquer(1.0 / 60.0)
		await pilote.physics_frame
	_mains.lacher_tout()
	bilan = {"etape": _cle, "finie": pilote._histoire.deroulement.cle_de_l_etape() != _cle, "duree_s": roundi(_temps),
		"abattus": _tenir.defense.abattus, "echec": _echec}
