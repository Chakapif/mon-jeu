extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 05_trois_coups_de_cloche.gd — Quête 5 : la sœur d'Isaure, pour le pilote de l'alpha
## =============================================================================
## La trappe arrachée, la sœur d'Isaure sort la dernière de la cale (scripts/histoire_acte1b/cale.gd).
## L'étape « soeur » est un choix : l'abattre à bord, ou descendre et la laisser au navire. Le
## pilote prend la première option, comme partout : il l'abat (A, D, W sur le pont jusqu'à
## portée, clic droit, 1). L'étape « cloche » (monter à bord) : ici aussi, plus bas. La trappe :
## le pilote commun.

var _cale: Node3D


func debut(p, etape: Dictionary) -> bool:
	_monte = false
	if str(etape.get("id", "")) == "cloche":
		return _commencer_a_monter(p)
	if str(etape.get("id", "")) != "soeur":
		return false
	_cale = noeud_au_script(p, "histoire_acte1b/cale.gd")
	if _cale == null:
		p._noter("cale, sœur d'Isaure : pas de cale sur la carte, le pilote commun joue l'étape")
		return false
	var depuis: float = p._temps
	while not vivant(_cale.get("soeur")) and p._temps - depuis < 15.0:
		await attendre(p, 0.25)
	if not vivant(_cale.get("soeur")):
		p._noter("cale, sœur d'Isaure : pas debout en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
		return false
	var navire = _cale.navire() if _cale.has_method("navire") else null
	var a_bord: bool = navire != null and navire.get("pont") != null and navire.pont.porte(p._joueur)
	viser(p, _cale.soeur, "la sœur d'Isaure, sortie de la cale ; héros %s" % ("à bord" if a_bord else "PAS à bord"))
	return true


func image(p, _etape: Dictionary) -> bool:
	if _monte:
		return _monter_a_bord(p)
	battement(p, "le combat de l'étape")
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	if _monte:
		lacher(p)
		var pont: Variant = _navire.get("pont") if is_instance_valid(_navire) else null
		p._noter("navire, monter à bord : %s, %d saut(s), en %d s" % ["à bord" if pont != null and pont.porte(p._joueur) else "PAS à bord",
			_sauts, roundi(p._temps - _debut)])
		return
	p._noter("cale, sœur d'Isaure : %s" % chiffres(p))



# --- Monter à bord (l'étape « cloche ») -------------------------------------------------
# Le navire longe la côte (navire_fantome.json, « couloir »). On ne monte que par le mât brisé
# qui pend dans l'eau côté grève (cale.gd ; son pied, « pied_du_mat », dans le repère du
# navire : x vers la côte, z vers la proue). Il attend à la grève, va au pied du mât, puis
# remonte le mât vers l'axe du navire, W tenu, un saut s'il bute ; sur le pont (pont.porte),
# il s'arrête : l'étape est faite, la trappe vient après.

const BUTE_S := 0.6

var _monte := false
var _navire: Node = null
var _pied := Vector3.ZERO
var _attente := Vector3.ZERO
var _sauts := 0
var _bouge := Vector3.INF
var _bouge_a := 0.0
var _phase := ""
var _point := 0


func _commencer_a_monter(p) -> bool:
	_cale = noeud_au_script(p, "histoire_acte1b/cale.gd")
	_navire = _cale.navire() if _cale != null and _cale.has_method("navire") else null
	if _navire == null or not (_cale.get("reglages") is Dictionary) or not _cale.reglages.has("navire"):
		p._noter("navire : ni cale ni navire, le pilote commun joue l'étape")
		return false
	var pied: Array = _cale.reglages["navire"]["pied_du_mat"]
	_pied = Vector3(float(pied[0]), float(pied[1]), float(pied[2]))
	var couloir: Dictionary = _navire.reglages["couloir"]
	_attente = Vector3(float(couloir["cote_x"]) + 3.0, 0.0, p._joueur.global_position.z)
	_monte = true
	_sauts = 0
	_phase = ""
	_point = 0
	_debut = p._temps
	_pv_debut = vie(p)
	_pv_min = _pv_debut
	p._noter("navire : monter à bord par le mât brisé (pied %s du navire, lu dans la cale) ; il attend à la grève en %s" % [_pied, p._arrondi(_attente)])
	return true


func _monter_a_bord(p) -> bool:
	if not heros_vivant(p) or not is_instance_valid(_navire):
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	var pont: Variant = _navire.get("pont")
	var ici: Vector3 = p._joueur.global_position
	battement(p, "navire : %s" % _phase)
	var but: Vector3
	if pont == null:
		_dit_phase(p, "attend le navire à la grève")
		but = _attente
		if _a_plat(but - ici).length() < 2.0:
			aller_dans(p, Vector3.ZERO)
			return true
	elif (pont as Node3D) != null and pont.porte(p._joueur):
		_dit_phase(p, "à bord, il s'arrête")
		aller_dans(p, Vector3.ZERO)
		return true
	else:
		# Les points du trajet, dans le repère du navire : le pied du mât, trois mètres plus haut
		# sur le mât, puis le pont (« demi_x » du pont, navire_fantome.json, moins un mètre). Un
		# point atteint à 0,8 m près, le suivant ; retombé à l'eau loin du mât, il recommence.
		var la: Vector3 = (pont as Node3D).to_local(ici)
		var dedans := float(_navire.reglages["navire"]["pont"]["demi_x"]) - 1.1
		var points: Array[Vector3] = [_pied, _pied - Vector3(3.0, 0.0, 0.0), Vector3(dedans, 0.0, _pied.z)]
		if _point > 0 and la.y < 0.5 and _a_plat(la - _pied).length() > 4.0:
			_point = 0
			_compter("retombé, recommence au pied")
		if _point < points.size() - 1 and _a_plat(la - points[_point]).length() < 0.8:
			_point += 1
		_dit_phase(p, ["au pied du mât", "sur le mât", "vers le pont"][_point])
		but = (pont as Node3D).to_global(points[_point])
	var vers := _a_plat(but - ici)
	var tourne: bool = p._orienter(vers)
	tenir(p, KEY_W, tourne or _angle(p, vers) < 0.7)
	if _bouge == Vector3.INF or ici.distance_to(_bouge) > 0.3:
		_bouge = ici
		_bouge_a = p._temps
	elif p._temps - _bouge_a > BUTE_S and pont != null:
		_bouge_a = p._temps
		_sauts += 1
		_compter("saut, bute")
		p._appuyer(KEY_SPACE)
	return true


func _dit_phase(p, quoi: String) -> void:
	if quoi != _phase:
		_phase = quoi
		p._noter("navire : %s (héros en %s)" % [quoi, p._arrondi(p._joueur.global_position)])


func _angle(p, vers: Vector3) -> float:
	return absf(angle_difference(float(p._joueur.get("cap")), atan2(vers.x, vers.z)))


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
