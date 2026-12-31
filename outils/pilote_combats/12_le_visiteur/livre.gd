extends RefCounted
## =============================================================================
## livre.gd — Quête 14, la tombe du Livre : quatre morts qu'on ne touche que dans le rayon
## =============================================================================
## Pour portes.gd (ses gestes), dans le monde « tombe_du_livre ». Dans le noir, les coups traversent
## les morts ; dans le rayon qui tombe du plafond, ils prennent corps (monde.dans_la_lumiere). Comme un
## joueur qui l'a compris : il garde le rayon entre lui et celui qui vient ; le mort le traverse pour
## l'atteindre, il tire. Personne ne vient : il va réveiller le plus proche, puis revient.
##   var livre := Livre.new(portes)
##   livre.jouer(monde, delta)       à chaque image
##   Livre.reste(monde)              les morts encore debout

const Coup := preload("res://outils/pilote_combats/mains_10_13.gd")
const TENUE_M := 4.7          # du milieu du rayon : entre lui et les colonnes, et hors de portée d'une hache
const PRES_M := 3.4           # un mort plus près que ça, dans le noir : il tourne autour du rayon
const REVEILLE_M := 9.0
const VU_M := 30.0

var reveils := 0
var demi_tours := 0

var _p                         # portes.gd
var _lit                       # mains_10_13.gd : pour lire les coups annoncés, aucune touche
var _temps := 0.0
var _seul_a := 0.0
var _sortie: Variant = null
var _sortie_a := -10.0
var _cote := 0.0              # de quel côté il tourne ; 0 : il ne tourne pas
var _la_ou := Vector2.INF
var _la_a := 0.0


func _init(portes) -> void:
	_p = portes


static func reste(monde: Node3D) -> Array:
	return (monde.ennemis as Array).filter(func(e: Variant) -> bool: return is_instance_valid(e) and e.est_vivant())


func jouer(monde: Node3D, delta: float) -> void:
	_temps += delta
	var joueur: CharacterBody3D = _p._joueur
	if _lit == null:
		_lit = Coup.new(joueur.get_tree(), joueur)
	var ici: Vector2 = _p._plan(monde, joueur.global_position)
	var bas := Vector2(monde._bas.x, monde._bas.z)
	var morts := reste(monde)
	var suivent := morts.filter(func(e: Node3D) -> bool: return int(e.etat) in [1, 2, 3])
	if not suivent.is_empty():
		_seul_a = _temps
	var lui := _le_plus_proche(monde, ici, suivent if not suivent.is_empty() else morts)
	if lui == null:
		_p._mains.arreter()
		return
	var la := _p._plan(monde, lui.global_position) as Vector2
	# Un gros coup annoncé sur lui : il en sort d'abord.
	var zones: Array = _lit.coups_annonces(joueur.global_position, 12.0)
	if zones.any(func(z: Array) -> bool: return z[1].call(joueur.global_position)):
		if _sortie == null or _temps - _sortie_a > 0.5:
			_sortie = _lit.sortie(zones, suivent, joueur.global_position, 7.0)
			_sortie_a = _temps
		if _sortie != null:
			_p._filer(monde, _p._plan(monde, _sortie))
			return
	_sortie = null
	if suivent.is_empty():
		if _temps - _seul_a > 1.5 and ici.distance_to(la) > REVEILLE_M * 0.6:  # il va le réveiller, à côté du rayon
			_p._marcher(lui.global_position, 1.0, delta)
			reveils += 1 if _temps - _seul_a < 1.5 + delta * 2.0 else 0
			return
		_p._mains.tourner_vers(lui.global_position)
		return
	# Le rayon entre eux. Un mort sur ses talons, dans le noir : il court autour du rayon, plus vite que
	# lui, du même côté jusqu'à l'avoir en face ; le mort coupe alors par la lumière.
	var vers_moi := ici - bas if ici.distance_to(bas) > 0.3 else Vector2(0.0, 1.0)
	var entre_eux := absf(vers_moi.angle_to(la - bas))
	var touchable := _un_eclaire(monde, ici, suivent)
	var eclaire := touchable != null and ici.distance_to(la) > PRES_M
	if not eclaire and (entre_eux < 1.9 or ici.distance_to(la) < PRES_M or _cote != 0.0 and entre_eux < 2.6):
		if _cote == 0.0:
			_cote = -1.0 if vers_moi.angle_to(la - bas) >= 0.0 else 1.0
			_la_ou = ici
			_la_a = _temps
		elif ici.distance_to(_la_ou) > 1.5:
			_la_ou = ici
			_la_a = _temps
		elif _temps - _la_a > 0.8:  # une colonne, un mort en travers : de l'autre côté
			_cote = -_cote
			_la_ou = ici
			_la_a = _temps
			demi_tours += 1
			_p._mains.sauter()
		var but := bas + vers_moi.normalized().rotated(_cote * 0.8) * TENUE_M
		if ici.distance_to(la) < 2.6:
			_p._filer(monde, but)  # collé : tourné vers sa sortie, un dash
			return
		_p._aller(monde, but)
	else:
		_cote = 0.0
		var place := bas + (bas - la).normalized() * TENUE_M if bas.distance_to(la) > 0.6 else ici
		if eclaire or ici.distance_to(place) < 0.7 or entre_eux > 2.6 and absf(ici.distance_to(bas) - TENUE_M) < 0.8:
			_p._mains.arreter()
		else:
			_p._aller(monde, bas + vers_moi.normalized() * TENUE_M if entre_eux > 2.6 else place)
	if touchable != null:
		_p._tirer(touchable)
	else:
		_p._mains.tourner_vers(lui.global_position)


func _un_eclaire(monde: Node3D, ici: Vector2, liste: Array) -> Node3D:
	var choisi: Node3D = null
	for e: Node3D in liste:
		if monde.dans_la_lumiere(e.global_position + Vector3.UP) and (choisi == null
				or ici.distance_to(_p._plan(monde, e.global_position)) < ici.distance_to(_p._plan(monde, choisi.global_position))):
			choisi = e
	return choisi


func _le_plus_proche(monde: Node3D, ici: Vector2, liste: Array) -> Node3D:
	var choisi: Node3D = null
	var moindre := VU_M * 3.0
	for e: Node3D in liste:
		var loin: float = ici.distance_to(_p._plan(monde, e.global_position))
		if monde.dans_la_lumiere(e.global_position + Vector3.UP):
			loin -= 6.0  # celui qu'on peut toucher d'abord
		if loin < moindre:
			moindre = loin
			choisi = e
	return choisi
