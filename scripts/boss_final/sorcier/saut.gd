extends RefCounted
## =============================================================================
## saut.gd — Sauron saute d'un morceau de sol à l'autre
## =============================================================================
##   var saut := Saut.new(sorcier, reglages["deplacement"]["saut"])
##   saut.commencer()      # il s'accroupit, cape levée : c'est toute l'annonce
##   saut.suivre(delta)    # à chaque image, jusqu'à ce qu'il soit relevé
##   saut.en_cours()       # il ne fait rien d'autre
##   saut.en_l_air()       # plus rien ne le porte
##
## Il saute quand les trous lui coupent le chemin : un îlot ne met personne à l'abri. Il
## choisit où il tombe en quittant le sol (sorcier.ou_aller_au_plus_pres()).
## Son arrivée ne blesse pas.

enum Temps { AUCUN, ACCROUPI, EN_L_AIR, RECEPTION }

var _sorcier: Node3D
var _fiche: Dictionary
var _temps := Temps.AUCUN
var _fait := 0.0             # secondes passées dans ce temps
var _vol_s := 0.0
var _haut := 0.0
var _depart: Vector3
var _porteur: Node3D         # la dalle ou l'îlot où il arrive
var _arrivee: Vector3        # sa place dessus


func _init(sorcier: Node3D, fiche: Dictionary) -> void:
	_sorcier = sorcier
	_fiche = fiche


func en_cours() -> bool:
	return _temps != Temps.AUCUN


func en_l_air() -> bool:
	return _temps == Temps.EN_L_AIR


## Ce que dure un saut jusque là, du premier geste à la fin de la réception.
func duree_vers(place: Vector3) -> float:
	return float(_fiche["annonce_s"]) + _duree_du_vol(place) + float(_fiche["reception_s"])


func _duree_du_vol(place: Vector3) -> float:
	return clampf(_a_plat(place) / float(_fiche["vitesse"]), float(_fiche["vol_s"][0]), float(_fiche["vol_s"][1]))


func _a_plat(place: Vector3) -> float:
	return ((place - _sorcier.global_position) * Vector3(1, 0, 1)).length()


func commencer() -> void:
	_passer_a(Temps.ACCROUPI)
	_sorcier.jouer("saut", float(_fiche["annonce_s"]))


func suivre(delta: float) -> void:
	_fait += delta
	match _temps:
		Temps.ACCROUPI:
			if _fait >= float(_fiche["annonce_s"]):
				_partir(_sorcier.ou_aller_au_plus_pres())
		Temps.EN_L_AIR:
			_voler(minf(_fait / _vol_s, 1.0))
		Temps.RECEPTION:
			if _fait >= float(_fiche["reception_s"]):
				_passer_a(Temps.AUCUN)


## Il s'arrête là. Vrai s'il était en l'air : à qui l'arrête de le poser au sol.
func couper() -> bool:
	var volait := en_l_air()
	_passer_a(Temps.AUCUN)
	return volait


func _passer_a(temps: Temps) -> void:
	_temps = temps
	_fait = 0.0


# Le joueur a peut-être bougé pendant l'annonce : s'il n'y a plus où aller, il se relève.
func _partir(place: Vector3) -> void:
	if place == Vector3.INF:
		_passer_a(Temps.AUCUN)
		_sorcier.jouer("attente")
		return
	_depart = _sorcier.global_position
	_porteur = _sorcier.terrain.porteur(place)
	_arrivee = _porteur.to_local(place)
	_vol_s = _duree_du_vol(place)
	var plafond: float = _sorcier.terrain.sous_le_plafond() - _sorcier.taille - float(_fiche["sous_la_dalle_m"])
	_haut = minf(maxf(float(_fiche["hauteur"]), _a_plat(place) * float(_fiche["hauteur_par_metre"])), maxf(plafond, 0.0))
	_passer_a(Temps.EN_L_AIR)
	_sorcier.jouer("en_l_air")
	_sorcier.noter("il saute de %.0f m, en %.1f s" % [_a_plat(place), _vol_s])


# Une cloche, d'un sol à l'autre. L'îlot où il arrive dérive, monte et descend : il le suit.
func _voler(part: float) -> void:
	if not is_instance_valid(_porteur):  # tombé entre-temps : il vise ce qui reste de sa place
		_porteur = _sorcier.terrain.bas
	_sorcier.global_position = _depart.lerp(_porteur.to_global(_arrivee), part) + Vector3.UP * _haut * 4.0 * part * (1.0 - part)
	if part >= 1.0:
		_passer_a(Temps.RECEPTION)
		_sorcier.jouer("reception")
