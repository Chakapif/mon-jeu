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
## Des squelettes ordinaires l'attendent au bord du lac : attaqué, il se bat d'abord (defense.gd),
## à l'étape geste au plus DEFENSE_MAX_S (le vide avance).
## Il lit le jeu, il n'écrit rien : touches et souris par 16_les_cinq_prisonniers/mains.gd.

const Mains := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/mains.gd")
const Montee := preload("res://outils/pilote_combats/16_les_cinq_prisonniers/montee.gd")
const Mains10 := preload("res://outils/pilote_combats/mains_10_13.gd")
const Vivres := preload("res://outils/pilote_combats/vivres_10_13.gd")
const Defense := preload("res://outils/pilote_combats/defense.gd")
const Chemin := preload("res://outils/pilote_combats/chemin.gd")
const DEFENSE_MAX_S := 200.0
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
var _mains_combat
var _defense
var _defenses := 0
var _se_bat := false
var _sur_l_escalier := false
var _chemin := Chemin.new()


func debut(pilote, etape: Dictionary) -> bool:
	if not is_instance_valid(pilote._joueur) or not pilote._joueur.is_inside_tree():
		return false  # la carte change : le héros d'avant est libéré
	if _mains == null or _mains.pilote != pilote:
		_mains = Mains.new(pilote)
	_chemin.noter = _mains.noter
	if _defense == null or _mains_combat.heros != pilote._joueur:
		_mains_combat = Mains10.new(pilote, pilote._joueur)
		_mains_combat.noter = _mains.noter
		var vivres = Vivres.new(_mains_combat, pilote, pilote._joueur)
		vivres.noter = _mains.noter
		_defense = Defense.new(_mains_combat, vivres, pilote, pilote._joueur)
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
			_sur_l_escalier = false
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
			if _se_defendre(delta):
				return true
			_mains.tic(delta)
			var place: Variant = _reglage("place_maelle")
			if place == null:
				return false  # la fiche ne dit pas où : le pilote commun la cherche
			_marcher(pilote, place, 6.0, delta)
		"geste":
			if float(pilote._temps) - _debut_s < DEFENSE_MAX_S and _se_defendre(delta):
				return true
			_mains.tic(delta)
			_frapper_maelle(pilote)
		"dernier_nom":
			if _se_defendre(delta):
				return true
			_mains.tic(delta)
			var lueur := _du_decor(pilote, "_lueur")  # le_nord_s_endort.gd
			if not _lueur_prise and lueur != null:
				if _marcher(pilote, lueur.global_position, 0.6, delta):
					_lueur_prise = true
					_mains.noter("sur la lueur de Maëlle, en %s" % _arrondi(pilote._joueur.global_position))
				return true
			var mur := _du_decor(pilote, "_mur")
			if mur == null:  # le mur se dresse un instant après le début de l'étape
				_mains.arreter()
				return float(pilote._temps) - _debut_s < 10.0
			_marcher(pilote, mur.global_position, 1.5, delta)
		_:
			return false
	return true


func fin(pilote, etape: Dictionary) -> void:
	if not is_instance_valid(pilote._joueur):
		return
	if _mains == null:
		return
	_mains.lacher_tout()
	_mains_combat.lacher_tout()
	_se_bat = false
	_mains.noter("quête 18, étape %s : fin après %d s, %d déblocages, %d touches de sort, %d combats, %d abattus" % [
		str(etape.get("id", "")), roundi(float(pilote._temps) - _debut_s), _deblocages, _frappes, _defenses, _defense.abattus])


# Par les chemins de la carte, comme un joueur ; vrai une fois à « pres » m.
func _marcher(pilote, but: Vector3, pres: float, delta: float) -> bool:
	var ici: Vector3 = pilote._joueur.global_position
	if Vector2(but.x - ici.x, but.z - ici.z).length() <= pres:
		_mains.arreter()
		return true
	var pas: Vector3 = _chemin.pas(pilote._joueur, but) if Vector2(but.x - ici.x, but.z - ici.z).length() > 8.0 else but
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


# Les îles encore là après le vrai combat, leur escalier passe à sa place : elle est posée sur ses
# marches, à trois mètres du sol (045398). D'en bas, ni Tab ni un clic ne la trouve : il prend
# l'escalier par son pied et monte jusqu'à elle. Vrai tant qu'il y va.
func _la_rejoindre_par_l_escalier(pilote, elle: Vector3) -> bool:
	var ici: Vector3 = pilote._joueur.global_position
	if absf(elle.y - ici.y) < 1.2 and Vector2(elle.x - ici.x, elle.z - ici.z).length() < 6.0:
		return false
	var pied := pilote.get_first_node_in_group("pied_escalier_iles") as Node3D
	if elle.y - ici.y < 1.2 and not _sur_l_escalier or pied == null:
		return false
	var delta: float = pilote._joueur.get_physics_process_delta_time()
	if not _sur_l_escalier:
		var dehors := (pied.global_position - elle) * Vector3(1, 0, 1)
		var devant := pied.global_position + dehors.normalized() * 3.0
		if _marcher(pilote, devant, 1.2, delta):
			_sur_l_escalier = true
			_mains.noter("elle est sur l'escalier des îles, à %.1f m du sol : il le monte" % (elle.y - ici.y))
		return true
	var vers := (elle - ici) * Vector3(1, 0, 1)
	_mains.tourner_vers(elle)
	_mains.courir(vers)
	return true


# Elle ne se défend pas : un coup suffit (le_nord_s_endort.gd, sa cible a un point de vie).
func _frapper_maelle(pilote) -> void:
	var cible := _cible_de_maelle(pilote)
	if cible == null:
		return
	if _la_rejoindre_par_l_escalier(pilote, cible.global_position):
		return
	_mains.tourner_vers(cible.global_position)
	if pilote._joueur.global_position.distance_to(cible.global_position) > 6.0:
		_marcher(pilote, cible.global_position, 3.0, pilote._joueur.get_physics_process_delta_time())
		return
	var ici: Vector3 = pilote._joueur.global_position
	if ici.y - cible.global_position.y > 1.2:
		# Lui sur les marches, elle au pied : le bord de l'escalier la cache à Tab (056083, 300 s). Il descend vers elle.
		_mains.courir((cible.global_position - ici) * Vector3(1, 0, 1))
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


# Ce qu'on frappe sur elle : la cible que le script de l'étape (le_nord_s_endort.gd) a posée.
func _cible_de_maelle(pilote) -> Node3D:
	return _du_decor(pilote, "_cible")


# La fin est un décor de la fiche, pas un script d'étape : histoire.gd le garde dans _decors.
func _du_decor(pilote, propriete: String) -> Node3D:
	var histoire: Object = pilote._histoire
	if not is_instance_valid(histoire) or not histoire.get("_decors") is Dictionary:
		return null
	for pose: Variant in histoire._decors.values():
		if not is_instance_valid(pose):
			continue
		var valeur: Variant = (pose as Object).get(propriete)
		if is_instance_valid(valeur) and valeur is Node3D and (valeur as Node3D).is_inside_tree():
			return valeur
	return null


# Vrai tant qu'il se bat. Une seule paire de mains à la fois : l'autre lâche tout avant.
func _se_defendre(delta: float) -> bool:
	if _defense.jouer():
		if not _se_bat:
			_se_bat = true
			_defenses += 1
			_mains.lacher_tout()
			_mains.noter("attaqué : il se bat")
		_mains_combat.appliquer(delta)
		return true
	if _se_bat:
		_se_bat = false
		_mains_combat.lacher_tout()
		_mains.noter("plus personne contre lui, %d abattus en tout : il repart" % _defense.abattus)
	return false


func _reglage(cle: String) -> Variant:
	var r: Variant = _fiche.get("reglages", {}).get(cle)
	return Vector3(float(r[0]), float(r[1]), float(r[2])) if r is Array and r.size() == 3 else null


static func _arrondi(v: Vector3) -> String:
	return "(%.0f, %.0f, %.0f)" % [v.x, v.y, v.z]
