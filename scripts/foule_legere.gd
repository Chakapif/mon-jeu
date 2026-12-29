extends RefCounted
## =============================================================================
## foule_legere.gd — En foule, un ennemi ne décide pas à chaque pas de physique
## =============================================================================
## Système « foule_legere ». Presque tout ce que coûte un squelette est sa décision : voir le
## héros, sa route, ses voisins, son tour. À 60 fois par seconde, c'est bien plus qu'il n'en
## faut. À partir d'un certain nombre d'ennemis éveillés, chacun décide un pas sur deux, puis
## un sur trois, à tour de rôle ; entre deux, il continue sur sa lancée. Le temps écoulé lui est
## compté en entier : ses attaques gardent leur rythme.
##
## Jamais de pas sauté quand cela pourrait se voir : un coup qui part, qui touche ou s'annonce,
## un bond, une esquive, un recul, un étourdissement, une chute. En petit groupe, rien ne change.
## Réglages, dans reglages.json : « foule_un_sur_deux_des » et « foule_un_sur_trois_des ».
## Appelé par ennemi.gd.

const SYSTEME := "foule_legere"
const PAS_MAX := 0.15  # mètres ; plus vite que ça, il cherche les murs à chaque pas

static var _pas := -1
static var _eveilles := 0   # comptés pendant le pas en cours
static var _un_sur := 1
static var _dernier_rang := 0

var _ennemi: CharacterBody3D
var _rang := 0
var _attendu := 0.0         # secondes écoulées depuis sa dernière décision
var _plein := false         # un geste le tient : rien n'est sauté


## Pour [param ennemi] ; null si le système est éteint, et pour ceux qui décident toujours à
## chaque pas : tout ce qui n'est pas un squelette (boss, gardiens, éléphants), et les
## squelettes qui annoncent un gros coup (chevalier, golem).
static func pour(ennemi: CharacterBody3D) -> RefCounted:
	if not Catalogue.systeme_actif(SYSTEME) or ennemi.donnees.get("famille", "") != "squelette" \
			or not ennemi.donnees.get("geste_annonce", {}).is_empty():
		return null
	return new(ennemi)


func _init(ennemi: CharacterBody3D) -> void:
	_ennemi = ennemi
	_dernier_rang = (_dernier_rang + 1) % 6  # chacun son tour, sur deux comme sur trois
	_rang = _dernier_rang


## Le temps à compter pour cette décision, ou -1 : pas cette fois, il continue sur sa lancée.
func temps(delta: float) -> float:
	_compter()
	_attendu += delta
	if _un_sur > 1 and not _plein and _peut_attendre() and (_pas + _rang) % _un_sur != 0:
		return -1.0
	var ecoule := _attendu
	_attendu = 0.0
	_plein = false
	return ecoule


## Entre deux décisions, il avance sans chercher de mur, si son dernier vrai pas n'en a pas
## touché : au plus deux pas de suite, moins que l'épaisseur de son corps. Il suit la pente, et
## son prochain vrai pas le repose au sol. Faux : à lui de faire un vrai pas.
func glisser(delta: float) -> bool:
	if _ennemi.velocity == Vector3.ZERO or _ennemi.is_on_wall() \
			or _ennemi.velocity.length_squared() * delta * delta > PAS_MAX * PAS_MAX:
		return false
	_ennemi.global_position += _ennemi.velocity.slide(_ennemi.get_floor_normal()) * delta
	return true


## Un geste (coup annoncé, bond, contrôle) tient l'ennemi : il décide aussi au prochain pas.
func tenu() -> void:
	_plein = true


# Le coup part, et il touche, au pas exact où il l'aurait fait en décidant à chaque fois.
func _peut_attendre() -> bool:
	var etat: int = _ennemi.etat
	if etat == _ennemi.Etat.ATTAQUE:
		if _ennemi._recharge <= _attendu or _ennemi._impact_dans >= 0.0 and _ennemi._impact_dans < _attendu:
			return false
	elif etat != _ennemi.Etat.POURSUITE and etat != _ennemi.Etat.RETOUR and etat != _ennemi.Etat.MARCHE:
		return false
	return _ennemi._poussee_restante <= 0.0 and _ennemi.coup_leve == null and _ennemi.is_on_floor()


# Les ennemis éveillés du pas d'avant décident du rythme de celui-ci.
func _compter() -> void:
	var pas := Engine.get_physics_frames()
	if pas != _pas:
		_pas = pas
		_un_sur = 3 if _eveilles >= int(Catalogue.reglage("foule_un_sur_trois_des")) \
			else 2 if _eveilles >= int(Catalogue.reglage("foule_un_sur_deux_des")) else 1
		_eveilles = 0
	if _ennemi.etat != _ennemi.Etat.REPOS and _ennemi.etat != _ennemi.Etat.MORT:
		_eveilles += 1
