extends RefCounted
## =============================================================================
## pilote_garlon.gd — Un joueur appliqué contre Garlon, pour les tests
## =============================================================================
##   var pilote := Pilote.new(heros, garlon)
##   pilote.jouer(delta)         à chaque image physique
## Vraies touches, vraies capacités, un temps de réaction humain. Il se place près d'un sapin
## chargé pour l'y attirer, dashe quand la neige se fend, pare l'or.

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter"]
const MARCHE := 1.3          # m du bord de son corps, pour frapper

var reaction := 0.28
## La part des attaques où il se trompe.
var rate := 0.0
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _garlon: Node3D
var _temps := 0.0
var _annonce_vue := -1.0     # quand la zone ou l'or est apparu
var _se_trompe := false


func _init(heros: CharacterBody3D, garlon: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_garlon = garlon
	garlon.attaque_commence.connect(func(_nom: String) -> void:
		_annonce_vue = -1.0
		_se_trompe = hasard.randf() < rate)


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		if InputMap.has_action(touche):
			Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	if _garlon.etat in [_garlon.Etat.ATTEND, _garlon.Etat.MORT]:
		return
	if _garlon._effet != null and _annonce_vue < 0.0:
		_annonce_vue = _temps
	if _garlon.vulnerable():
		_frapper()
	elif not _repondre():
		_se_placer()


# --- Répondre -----------------------------------------------------------------------

func _repondre() -> bool:
	if _garlon.attaque == "" or _se_trompe or _annonce_vue < 0.0 or _temps - _annonce_vue < reaction:
		return false
	var ecart: Vector2 = _ici() - _garlon.ici()
	match _garlon.attaque:
		"charge", "ruee":
			_filer(_de_cote(_garlon._vers))
			return true
		"lance", "pique":
			_faire_face(_garlon.ici())
			if _reste_avant_l_or(ecart) > 0.45:
				return true
			if _combat.recharge_restante("blocage") == 0.0:
				_combat.lancer("blocage")
			elif not _combat.bouclier_leve() and _reste_avant_l_or(ecart) < 0.24:
				_filer(_de_cote(-ecart))
			return true
		"fauche":
			_filer(ecart.normalized())
			return true
	return false


func _reste_avant_l_or(ecart: Vector2) -> float:
	if _garlon.attaque == "lance":
		return ecart.length() / maxf(_garlon._vitesse, 8.0)
	return float(_garlon.reglages["attaques"]["pique"]["annonce_s"]) + 0.18 - _garlon._temps


# Le côté le plus dégagé : loin des troncs et du bord.
func _de_cote(axe: Vector2) -> Vector2:
	var choix := axe.normalized().orthogonal()
	return choix if _place_libre(_ici() + choix * 5.0) >= _place_libre(_ici() - choix * 5.0) else -choix


func _place_libre(point: Vector2) -> float:
	var libre := 26.0 - point.length()
	for sapin in _garlon._monde.sapins:
		libre = minf(libre, point.distance_to(sapin.centre))
	return libre


func _filer(sens: Vector2) -> void:
	_faire_face(_ici() + sens * 6.0)
	Input.action_press("avancer")
	if _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")


# --- Se placer et frapper -------------------------------------------------------------

# À cheval : juste devant un sapin chargé, du côté d'où il vient, pour que sa course le
# frôle. À pied : à une ronde du tronc, pour que son cercle passe dessous.
func _se_placer() -> void:
	var sapin := _sapin_choisi()
	if sapin == null:
		_marcher_vers(Vector2.ZERO)
		return
	var but: Vector2
	if _garlon.phase == 0:
		var vers_lui: Vector2 = (_garlon.ici() - sapin.centre).normalized()
		but = sapin.centre - vers_lui * 1.2 + vers_lui.orthogonal() * 1.3
	else:
		var dedans: Vector2 = -sapin.centre.normalized()
		but = sapin.centre + dedans * float(_garlon.reglages["pied"]["rayon_ronde_m"])
	if _ici().distance_to(but) > 0.6:
		_marcher_vers(but)
	else:
		_faire_face(_garlon.ici())


func _sapin_choisi() -> Node3D:
	var choisi: Node3D = null
	for sapin in _garlon._monde.sapins:
		if sapin.charge and (choisi == null or _ici().distance_to(sapin.centre) < _ici().distance_to(choisi.centre)):
			choisi = sapin
	return choisi


func _frapper() -> void:
	if _heros.get_node("Ciblage").cible_actuelle() != _garlon.cible:
		_heros.get_node("Ciblage").attaquer(_garlon.cible)
	if _garlon.cible.distance_bord(_heros.global_position) > MARCHE:
		_marcher_vers(_garlon.ici())
	else:
		_faire_face(_garlon.ici())
	if _combat.incante():
		return
	for attaque: String in ["coup_puissant", "lancer_poignards"]:
		_combat.lancer(attaque)


# --- Outils -------------------------------------------------------------------------

func _ici() -> Vector2:
	return _garlon._plan(_heros)


func _faire_face(point: Vector2) -> void:
	var vers := point - _ici()
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.y)
		_heros.camera_rig.rotation.y = _heros.cap + PI


func _marcher_vers(point: Vector2) -> void:
	_faire_face(_contourner(point))
	Input.action_press("avancer")


# Un tronc sur le chemin : il passe à côté.
func _contourner(point: Vector2) -> Vector2:
	var ici := _ici()
	for sapin in _garlon._monde.sapins:
		var proche := Geometry2D.get_closest_point_to_segment(sapin.centre, ici, point)
		if proche.distance_to(sapin.centre) < 0.9 and sapin.centre.distance_to(point) > 0.9:
			var cote := (point - ici).orthogonal().normalized()
			if (sapin.centre + cote).distance_to(proche) > (sapin.centre - cote).distance_to(proche):
				cote = -cote
			return sapin.centre + cote * 1.6
	return point
