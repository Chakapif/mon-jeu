extends RefCounted
## =============================================================================
## 18_le_nord_s_endort.gd — Le pilote de l'alpha, quête 18 : le lac à l'aube, le dernier
## geste, le dernier nom
## =============================================================================
## Module de outils/pilote_alpha.gd (outils/LISEZMOI.md, « Les combats des quêtes »).
##   aube         redescendre des îles (par les ponts et l'escalier, s'il y est), marcher
##                jusqu'au bord du lac, près de Maëlle, et y rester
##   eau_noire    laissée au pilote commun : parler à Maëlle
##   geste        la désigner (Tab, sinon un clic droit bref) et frapper une fois
##   dernier_nom  CHOIX PROVISOIRE : prendre sa lueur (marcher dessus), puis marcher au mur
##                des noms : son nom à elle
## Il lit le jeu, il n'écrit rien : touches et souris par 16_les_cinq_prisonniers/mains.gd.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Montee := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd")
const SORTS := ["coup_puissant", "lancer_poignards", "boule_de_feu", "foudre"]
const PRES_M := 1.0
const COINCE_S := 1.0

var _mains: Mains
var _montee: Montee
var _descend := false
var _fiche: Dictionary = {}
var _heure := 0.0
var _debut_s := 0.0
var _essais_tab := 0
var _clic_a := -10.0
var _lueur_prise := false
var _coince_ici := Vector3.INF
var _coince_s := 0.0
var _deblocages := 0
var _frappes := 0


func debut(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	if _mains == null or _mains.pilote != pilote:
		_mains = Mains.new(pilote)
	_debut_s = float(pilote._temps)
	if _fiche.is_empty():
		var Recit = load("res://scripts/histoire/recit.gd")
		_fiche = Recit.par_numero(18)
	var id := str(etape.get("id", ""))
	match id:
		"aube":
			_montee = Montee.new(_mains)
			_descend = _montee.sur_les_iles() and _montee.preparer_descente() == ""
			_mains.noter("quête 18, étape aube : %s, puis au bord du lac" % ("il descend des îles" if _descend else "il marche"))
			return true
		"geste":
			_mains.noter("quête 18, étape geste : il la désigne et frappe une fois")
			return true
		"dernier_nom":
			_mains.noter("quête 18, étape dernier nom : sa lueur d'abord (choix provisoire), puis le mur")
			return true
	return false


func image(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	var delta: float = pilote._joueur.get_physics_process_delta_time()
	_heure += delta
	if pilote._joueur.get_tree().paused:
		_mains.lacher_tout()
		return true
	match str(etape.get("id", "")):
		"aube":
			if _descend:
				if _montee.jouer(delta):
					return true
				_descend = false
				_mains.noter("descendu des îles, en %s" % _arrondi(pilote._joueur.global_position))
			_mains.tic(delta)
			_marcher(pilote, _reglage("place_maelle", Vector3(67, 0, -104)), 6.0, delta)
		"geste":
			_mains.tic(delta)
			_frapper_maelle(pilote)
		"dernier_nom":
			_mains.tic(delta)
			var lueur := pilote._joueur.get_tree().current_scene.get_node_or_null("LueurDeMaelle") as Node3D
			if not _lueur_prise and lueur != null:
				if _marcher(pilote, lueur.global_position, 0.6, delta):
					_lueur_prise = true
					_mains.noter("sur la lueur de Maëlle, en %s" % _arrondi(pilote._joueur.global_position))
				return true
			_marcher(pilote, _reglage("mur", Vector3(6, 0, -14)), 1.5, delta)
		_:
			return false
	return true


func fin(pilote, etape: Dictionary) -> void:
	if not is_instance_valid(pilote._joueur):
		return
	if _mains == null:
		return
	_mains.lacher_tout()
	_mains.noter("quête 18, étape %s : fin après %d s, %d déblocages, %d touches de sort" % [str(etape.get("id", "")),
		roundi(float(pilote._temps) - _debut_s), _deblocages, _frappes])


# Par les chemins de la carte, comme un joueur ; vrai une fois à « pres » m.
func _marcher(pilote, but: Vector3, pres: float, delta: float) -> bool:
	var ici: Vector3 = pilote._joueur.global_position
	if Vector2(but.x - ici.x, but.z - ici.z).length() <= pres:
		_mains.arreter()
		return true
	var pas: Vector3 = pilote._prochain_pas(but) if Vector2(but.x - ici.x, but.z - ici.z).length() > 8.0 else but
	var vers := Vector3(pas.x - ici.x, 0.0, pas.z - ici.z)
	_mains.tourner_vers(pas)
	_mains.courir(vers)
	if _coince_ici == Vector3.INF or ici.distance_to(_coince_ici) > 0.4:
		_coince_ici = ici
		_coince_s = 0.0
	else:
		_coince_s += delta
		if _coince_s > COINCE_S:
			_coince_s = 0.0
			_deblocages += 1
			if _deblocages % 2 == 1:
				_mains.sauter()
			else:
				_mains.courir(vers.normalized().cross(Vector3.UP))
			_mains.noter("coincé en %s, vers %s : %s" % [_arrondi(ici), _arrondi(but), "il saute" if _deblocages % 2 == 1 else "un pas de côté"])
	return false


# Elle ne se défend pas : un coup suffit (le_nord_s_endort.gd, sa cible a un point de vie).
func _frapper_maelle(pilote) -> void:
	var cible := _cible_de_maelle(pilote)
	if cible == null:
		return
	_mains.tourner_vers(cible.global_position)
	if pilote._joueur.global_position.distance_to(cible.global_position) > 6.0:
		_marcher(pilote, cible.global_position, 3.0, pilote._joueur.get_physics_process_delta_time())
		return
	_mains.arreter()
	if not bool(cible.get("touchable")):
		return
	var ciblage: Node = pilote._joueur.get_node("Ciblage")
	if ciblage.cible_actuelle() != cible:
		if _heure - _clic_a < 0.5:
			return
		_clic_a = _heure
		_essais_tab += 1
		if _essais_tab <= 3 and _mains.appuyer("cible_suivante"):
			_mains.noter("Tab : chercher Maëlle")
		else:
			_mains.designer(cible)
		return
	for sort: String in SORTS:
		if _mains.lancer(sort):
			_frappes += 1
			return


func _cible_de_maelle(pilote) -> Node3D:
	var Recit = load("res://scripts/histoire/recit.gd")
	var maelle: Node3D = pilote._pnj(Recit.pnj_de("maelle"))
	if maelle == null:
		return null
	for enfant in maelle.get_children():
		if enfant is Node3D and enfant.has_signal("blesse") and enfant.is_in_group("ennemis"):
			return enfant
	return null


func _reglage(cle: String, sinon: Vector3) -> Vector3:
	var r: Variant = _fiche.get("reglages", {}).get(cle)
	return Vector3(float(r[0]), float(r[1]), float(r[2])) if r is Array and r.size() == 3 else sinon


static func _arrondi(v: Vector3) -> String:
	return "(%.0f, %.0f, %.0f)" % [v.x, v.y, v.z]
