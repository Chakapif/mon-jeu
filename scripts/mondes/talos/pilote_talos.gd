extends RefCounted
## =============================================================================
## pilote_talos.gd — Un joueur appliqué contre Talos, pour les tests
## =============================================================================
##   var pilote := Pilote.new(heros, talos)
##   pilote.jouer(delta)         à chaque image physique
## Vraies touches, vraies capacités, un temps de réaction humain. Il reste sous le géant :
## quand un pied monte, il file vers l'autre et frappe le clou ; il pare l'or ou saute ;
## il sort du bronze brûlant ; il passe entre les jambes quand la main ramasse.

const TOUCHES := ["avancer", "reculer", "pas_gauche", "pas_droite", "sauter"]
const MARCHE := 1.4          # m du bord de la cible, pour frapper

var reaction := 0.3
## La part des attaques où il se trompe.
var rate := 0.0
## Faux : il ne frappe jamais (pour l'essai où le héros est battu).
var frappe := true
var hasard := RandomNumberGenerator.new()

var _heros: CharacterBody3D
var _combat: Node
var _talos: Node3D
var _temps := 0.0
var _vue := -1.0             # quand l'attaque a commencé
var _se_trompe := false
var _cote := 1.0


func _init(heros: CharacterBody3D, talos: Node3D) -> void:
	_heros = heros
	_combat = heros.get_node("CombatJoueur")
	_talos = talos
	talos.attaque_commence.connect(func(_nom: String) -> void:
		_vue = _temps
		_cote = 1.0 if hasard.randf() < 0.5 else -1.0
		_se_trompe = hasard.randf() < rate)


static func tout_relacher() -> void:
	for touche: String in TOUCHES:
		if InputMap.has_action(touche):
			Input.action_release(touche)


func jouer(delta: float) -> void:
	_temps += delta
	tout_relacher()
	if _talos.etat in [_talos.Etat.ATTEND, _talos.Etat.MORT]:
		return
	if _repondre():
		return
	if frappe and _talos.vulnerable():
		_frapper()
	else:
		_se_placer()


func _repondre() -> bool:
	var nom: String = _talos.attaque
	if nom == "" or _se_trompe or _temps - _vue < reaction:
		return false
	var fiche: Dictionary = _talos.reglages["attaques"][nom]
	var ici := _ici()
	match nom:
		"ecrasement", "paume":
			# Loin du pied qui monte, vers le talon qui porte : il frappe en même temps.
			if ici.distance_to(_talos._vise) < float(fiche["rayon_m"]) + 1.2:
				_filer((_talon() - ici).normalized() if _talon().distance_to(_talos._vise) > 2.0 else (ici - _talos._vise).normalized())
				return true
			return false
		"balayage":
			var reste: float = _talos._duree - _talos._temps
			_faire_face(_talos.ici())
			if _talos.etat != _talos.Etat.ANNONCE:
				return false
			if reste < 0.45 and _combat.recharge_restante("blocage") == 0.0:
				_combat.lancer("blocage")
			elif reste < 0.25 and not _combat.bouclier_leve() and _heros.is_on_floor():
				Input.action_press("sauter")
			return true
		"rocher":
			if _talos.etat == _talos.Etat.COUP and ici.distance_to(_talos._vise) < float(fiche["rayon_m"]) + 1.5:
				_filer((ici - _talos.ici()).orthogonal().normalized() * _cote)
				return true
			return false
		"brulant":
			var loin: float = float(fiche["rayon_m"]) + 2.0
			if ici.distance_to(_talos.ici()) < loin:
				_filer((ici - _talos.ici()).normalized() if ici.distance_to(_talos.ici()) > 0.5 else Vector2.RIGHT)
			return true
		"main":
			# Entre ses jambes : le milieu de ses pieds, ou derrière.
			var abri: Vector2 = _talos.ici() - Vector2.from_angle(_talos._cap) * 1.5
			if ici.distance_to(abri) > 1.0:
				_marcher_vers(abri)
				if ici.distance_to(abri) > 4.0 and _combat.recharge_restante("dash") == 0.0:
					_combat.lancer("dash")
			return true
	return false


# Sous lui, près du pied qui porte, jamais loin : loin de lui, ce sont les rochers.
func _se_placer() -> void:
	var but: Vector2 = _talos.ici()
	if _talos.phase == 1:
		# Couper sa route : l'attendre plus loin sur son cercle, au lieu de lui courir après.
		var r: float = _talos.reglages["ronde"]["rayon_m"]
		but = _talos._centre + Vector2.from_angle(_talos._ronde + 1.3) * r
		if _ici().distance_to(_talos.ici()) < 6.0:
			but = _talos.ici()
	elif _talos.phase == 2:
		but = _talos.ici() - Vector2.from_angle(_talos._cap) * 2.5
	if _ici().distance_to(but) > 1.5:
		_marcher_vers(but)
	else:
		_faire_face(_talos.ici())


func _frapper() -> void:
	var cible: Node3D = _talos.cible
	if _heros.get_node("Ciblage").cible_actuelle() != cible:
		_heros.get_node("Ciblage").attaquer(cible)
	var ou := _plan(cible.global_position)
	if cible.distance_bord(_heros.global_position) > MARCHE:
		_marcher_vers(ou)
	else:
		_faire_face(ou)
	if _combat.incante():
		return
	for attaque: String in ["coup_puissant", "lancer_poignards"]:
		_combat.lancer(attaque)


func _talon() -> Vector2:
	return _plan(_talos.cible.global_position)


func _ici() -> Vector2:
	return _plan(_heros.global_position)


func _plan(point: Vector3) -> Vector2:
	var p: Vector3 = _talos._monde.to_local(point)
	return Vector2(p.x, p.z)


func _faire_face(point: Vector2) -> void:
	var vers := point - _ici()
	if vers.length() > 0.1:
		_heros.cap = atan2(vers.x, vers.y)
		_heros.camera_rig.rotation.y = _heros.cap + PI


func _marcher_vers(point: Vector2) -> void:
	_faire_face(point)
	Input.action_press("avancer")


func _filer(sens: Vector2) -> void:
	_faire_face(_ici() + sens * 6.0)
	Input.action_press("avancer")
	if _combat.recharge_restante("dash") == 0.0:
		_combat.lancer("dash")
