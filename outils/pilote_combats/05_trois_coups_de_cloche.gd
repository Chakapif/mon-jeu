extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 05_trois_coups_de_cloche.gd — Quête 5 : le navire, la cale, la sœur d'Isaure, pour le pilote de l'alpha
## =============================================================================
## cloche  il attend le navire à la grève, puis monte par le mât brisé (cale.gd, « pied_du_mat ») ;
## cale    par l'escalier du flanc jusqu'à la trappe (le chemin des captifs, à l'envers) ; les morts
##         proches d'abord, sans quitter sa place ; F, et il reste là tant que les planches cèdent ;
## soeur   un choix : il l'abat à bord, la première option, comme partout ; elle à terre, il descend
##         par où sautent les captifs, avant que le navire reparte (y rester, c'est mourir).
## Le navire raté ou reparti : il revient à la grève et attend le passage suivant, comme un joueur.
## Sur le pont, ni repos ni détour d'avant l'étape : le navire n'attend pas (« presse »).
## Touches et souris seulement ; les places sont lues dans le jeu (cale.gd, navire_fantome.json).

const BUTE_S := 0.6
const PRES_M := 9.0          # un mort du navire à moins : il se bat avant de toucher à la trappe
const ATTENTE_DE_LA_PROUE := 45.0  # il attend à tant de mètres du début du couloir, vers le sud

var _cale: Node3D
var _navire: Node = null
var _quoi := ""              # l'étape que ce module joue : cloche, cale, soeur
var _attente := Vector3.ZERO
var _route: Array[Vector3] = []   # du pont à la trappe, repère du navire
var _point := 0
var _point_pont := 0
var _point_mer := -1
var _sauts := 0
var _bouge := Vector3.INF
var _bouge_a := 0.0
var _phase := ""
var _f_a := -100.0
var _montees := 0
var _etait_a_bord := false
var _garde_a := -100.0


## Pas de repos, de repas, de coffre ni de marche d'approche avant ces étapes (pilote_alpha.gd).
var _soin_a := -10.0


func presse(etape: Dictionary) -> bool:
	return str(etape.get("id", "")) in ["cale", "soeur"]


## Le navire n'est pas là, il n'y a qu'à l'attendre : le pilote peut l'interrompre (les dragons).
func peut_attendre() -> bool:
	return _quoi == "cloche" and is_instance_valid(_navire) and (_navire.get("pont") == null or _trop_tard())


## Deux coups de cloche déjà : le temps d'ouvrir la trappe n'y est plus, il n'y monte pas, il attend
## le passage suivant (045337, traite 1 : à bord une seconde après le troisième coup, emporté).
func _trop_tard() -> bool:
	return is_instance_valid(_navire) and _navire.get("pont") != null and int(_navire.coups) >= 2 and (_navire._retenu as Dictionary).is_empty()


func debut(p, etape: Dictionary) -> bool:
	_quoi = str(etape.get("id", ""))
	if not _quoi in ["cloche", "cale", "soeur"]:
		return false
	_cale = noeud_au_script(p, "histoire_acte1b/cale.gd")
	_navire = _cale.navire() if _cale != null and _cale.has_method("navire") else null
	if _navire == null or not (_cale.get("reglages") is Dictionary) or not _cale.reglages.has("navire"):
		p._noter("navire : ni cale ni navire, le pilote commun joue l'étape")
		return false
	var couloir: Dictionary = _navire.reglages["couloir"]
	_attente = Vector3(float(couloir["cote_x"]) + 3.0, 0.0, float(couloir["de_z"]) + ATTENTE_DE_LA_PROUE)
	_route.clear()
	var chemin: Array = _navire.reglages["captifs"]["chemin"]
	for i in range(chemin.size() - 2, 0, -1):  # sans la mer ni l'intérieur de la cale
		_route.append(_v(chemin[i]))
	_phase = ""
	_sauts = 0
	_point = 0
	_point_pont = 0
	_point_mer = -1
	_debut = p._temps
	_pv_debut = vie(p)
	_pv_min = _pv_debut
	_etait_a_bord = _a_bord(p)
	p._noter("navire, étape %s : %s ; vie %d / %d" % [_quoi, "à bord" if _etait_a_bord else "à terre, il attend à la grève en %s" % p._arrondi(_attente),
		_pv_debut, vie_max(p)])
	return true


func image(p, _etape: Dictionary) -> bool:
	if not heros_vivant(p) or not is_instance_valid(_navire):
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	battement(p, "navire, %s : %s" % [_quoi, _phase])
	if vie(p) < vie_max(p) * 0.4:
		p._boire_s_il_faut(0.4)  # sans attendre : il garde sa place
	var dessus := _a_bord(p)
	if dessus and not _etait_a_bord:
		_montees += 1
		_point_pont = 0
		_point_mer = -1
		p._noter("navire, monter à bord : à bord, montée n° %d, %d saut(s), %d coup(s) de cloche" % [_montees, _sauts, int(_navire.coups)])
	elif _etait_a_bord and not dessus:
		_point = 0
		p._noter("navire : plus à bord (héros en %s, %d coup(s) de cloche)" % [p._arrondi(p._joueur.global_position), int(_navire.coups)])
	_etait_a_bord = dessus
	if not dessus:
		_monter(p)
	elif _quoi == "cloche":
		_dit_phase(p, "à bord, il s'arrête")
		aller_dans(p, Vector3.ZERO)
	elif int(_navire.coups) >= 3 and (_navire._retenu as Dictionary).is_empty():
		_dit_phase(p, "troisième coup de cloche : il descend")
		_vers_la_mer(p)
	elif _quoi == "cale":
		_ouvrir(p)
	else:
		_l_abattre(p)
	return true


func fin(p, _etape: Dictionary) -> void:
	lacher(p)
	if not heros_vivant(p):
		return
	p._noter("navire, étape %s : %s, %d saut(s), %d montée(s) ; %s" % [_quoi, "à bord" if _a_bord(p) else "PAS à bord", _sauts, _montees, chiffres(p)])
	if _quoi != "soeur":
		return
	var depuis: float = p._temps
	while _a_bord(p) and heros_vivant(p) and p._temps - depuis < 20.0:
		_vers_la_mer(p)
		await p.physics_frame
	# De l'eau à la terre ferme, droit vers la côte.
	while heros_vivant(p) and p._joueur.global_position.x < _attente.x and p._temps - depuis < 40.0:
		_marcher(p, p._joueur.global_position + Vector3(10.0, 0.0, 0.0))
		await p.physics_frame
	lacher(p)
	p._noter("navire : descendu en %d s, héros en %s, vie %d / %d" % [roundi(p._temps - depuis), p._arrondi(p._joueur.global_position), vie(p), vie_max(p)])


# --- Monter à bord -----------------------------------------------------------------------

## Il attend à la grève, va au pied du mât, puis remonte le mât vers l'axe du navire, W tenu,
## un saut s'il bute ; un point atteint à 0,8 m près, le suivant.
func _monter(p) -> void:
	var pont: Variant = _navire.get("pont")
	var ici: Vector3 = p._joueur.global_position
	if pont == null or _trop_tard():
		_point = 0
		p._nouveau_a = p._temps  # il attend le navire, comme prévu : ce n'est pas tourner en rond
		_dit_phase(p, "attend le navire à la grève" if pont == null else "deux coups de cloche déjà : il attend le passage suivant")
		# Une minute à attendre : il se soigne de son sort, au lieu de monter à bord à demi mort (049229, 050989).
		if p._part_de_vie() < 0.85 and p._temps - p._coup_recu_a > 2.0 and p._temps - _soin_a > 4.0 and p._joueur.velocity.length() < 0.5:
			_soin_a = p._temps
			barre(p, ["soin", "grand_soin"], "se soigner en attendant le navire")
		if _a_plat(_attente - ici).length() < 2.0:
			aller_dans(p, Vector3.ZERO)
			return
		_marcher(p, p._prochain_pas(_attente) if _a_plat(_attente - ici).length() > 6.0 else _attente)
		return
	var pied := _v(_cale.reglages["navire"]["pied_du_mat"])
	var la: Vector3 = (pont as Node3D).to_local(ici)
	if _point == 0 and _a_plat(la - pied).length() > 15.0 and ici.x > _attente.x + 4.0:
		# Encore loin dans les terres : d'abord la grève, à la hauteur du mât, par les chemins.
		_dit_phase(p, "rejoint la grève, le navire est là")
		var greve := Vector3(_attente.x, 0.0, (pont as Node3D).to_global(pied).z + 6.0)
		_marcher(p, p._prochain_pas(greve))
		return
	var dedans := float(_navire.reglages["navire"]["pont"]["demi_x"]) - 1.1
	var points: Array[Vector3] = [pied, pied - Vector3(3.0, 0.0, 0.0), Vector3(dedans, 0.0, pied.z)]
	if _point > 0 and la.y < 0.5 and _a_plat(la - pied).length() > 4.0:
		_point = 0
		_compter("retombé, recommence au pied")
	if _point < points.size() - 1 and _a_plat(la - points[_point]).length() < 0.8:
		_point += 1
	_dit_phase(p, ["au pied du mât", "sur le mât", "vers le pont"][_point])
	_marcher(p, (pont as Node3D).to_global(points[_point]))


# --- Sur le pont -------------------------------------------------------------------------

func _ouvrir(p) -> void:
	if _sortir_du_rond(p) or _se_battre_sur_place(p):
		return
	var trappe: Variant = _navire.get("trappe")
	if not is_instance_valid(trappe) or (trappe.planches as Array).is_empty():
		_dit_phase(p, "trappe ouverte, il attend")
		aller_dans(p, Vector3.ZERO)
		return
	if bool(trappe.arrache):
		_dit_phase(p, "arrache les planches")
		aller_dans(p, Vector3.ZERO)
		return
	if _aller_a_la_trappe(p):
		return
	aller_dans(p, Vector3.ZERO)
	if p._temps - _f_a > 0.5:
		_f_a = p._temps
		_compter("F")
		p._appuyer(KEY_F)


func _l_abattre(p) -> void:
	if _sortir_du_rond(p) or _se_battre_sur_place(p):
		return
	var elle: Variant = _cale.get("soeur")
	if vivant(elle):
		_dit_phase(p, "cherche la sœur d'Isaure")
		if distance(p, elle) > portee(p) * 0.8 and not _aller_a_la_trappe(p):
			aller_dans(p, elle.global_position - p._joueur.global_position)
		return
	_dit_phase(p, "attend la sœur d'Isaure à la trappe")
	if not _aller_a_la_trappe(p):
		aller_dans(p, Vector3.ZERO)


## Le chemin des captifs à l'envers, point par point ; faux une fois à portée de la trappe.
func _aller_a_la_trappe(p) -> bool:
	var pont: Node3D = _navire.pont
	var trappe: Variant = _navire.get("trappe")
	if is_instance_valid(trappe) and p._joueur.global_position.distance_to(trappe.global_position) < float(_navire.reglages["trappe"]["portee_m"]) * 0.7:
		return false
	var la: Vector3 = pont.to_local(p._joueur.global_position)
	if _point_pont == 0 and la.y > 4.0:
		# Déjà sur le pont arrière : le point le plus proche, pas l'escalier.
		for i in _route.size():
			if _a_plat(_route[i] - la).length() < _a_plat(_route[_point_pont] - la).length():
				_point_pont = i
	if _point_pont >= 3 and la.y < _route[_point_pont].y - 1.6 and p._joueur.is_on_floor():
		# Tombé du haut de l'escalier sur le pont bas : il le reprend du pied, au lieu de pousser contre le mur
		# jusqu'au départ du navire (049229, 051194).
		_point_pont = 0
		_compter("retombé sur le pont bas")
	while _point_pont < _route.size() - 1 and _a_plat(la - _route[_point_pont]).length() < 0.6:
		_point_pont += 1
	_dit_phase(p, "vers la trappe, point %d sur %d" % [_point_pont + 1, _route.size()])
	_marcher(p, pont.to_global(_route[_point_pont]))
	return true


## Un mort du navire proche, ou la sœur : il tire de sa place, tourné vers lui (« rester »), et
## pare le harpon. Reculer ou rouler, ici, c'est tomber à l'eau.
func _se_battre_sur_place(p) -> bool:
	var qui: Node3D = null
	for e: Node in p.get_nodes_in_group(&"ennemis"):
		if not vivant(e) or p._mannequin(e) or not _navire.pont.porte(e) or _laisses.has(e):
			continue
		var limite := portee(p) if e == _cale.get("soeur") else PRES_M
		if distance(p, e) < limite and (qui == null or distance(p, e) < distance(p, qui)):
			qui = e
	if qui == null:
		return false
	rester = true
	_dit_phase(p, "se bat sur le pont")
	aller_dans(p, Vector3.ZERO)
	if qui != cible:
		viser(p, qui, "sur le pont")
	if sans_effet(p):
		return false
	if p._temps - p._annonce_a < 0.9 and p._temps - _garde_a > 1.5:
		_garde_a = p._temps
		barre(p, ["blocage"], "parer un gros coup")
	frapper(p)
	return true


## Le rond d'un gabier qui tombe (chute_du_gabier.gd, sur le pont ; « rayon_m ») : il en sort,
## sans passer par-dessus bord.
func _sortir_du_rond(p) -> bool:
	var dehors: Vector3 = p._sortie_d_annonce()
	for n: Node in _navire.pont.get_children():
		if n.name.begins_with("ChuteDuGabier") and n.get("_mort") == null:
			var ecart := _a_plat(p._joueur.global_position - (n as Node3D).global_position)
			if ecart.length() < float(_navire.reglages["gestes"]["chute"]["rayon_m"]) + 0.5:
				dehors = ecart.normalized() if ecart.length() > 0.1 else Vector3(0.0, 0.0, 1.0)
	if dehors == Vector3.ZERO:
		return false
	var la: Vector3 = _navire.pont.to_local(p._joueur.global_position)
	if (la.x > 1.5 and dehors.x > 0.0) or (la.x < -1.5 and dehors.x < 0.0):
		dehors.x = 0.0  # le bord est là : vers la proue ou la poupe
		if absf(dehors.z) < 0.2:
			dehors.z = 1.0 if la.z < 0.0 else -1.0
	_compter("image hors du rond")
	aller_dans(p, dehors)
	return true


## Descendre : le bastingage où sautent les captifs, puis droit dans l'eau.
func _vers_la_mer(p) -> void:
	var pont: Variant = _navire.get("pont")
	if pont == null:
		aller_dans(p, Vector3.ZERO)
		return
	var chemin: Array = _navire.reglages["captifs"]["chemin"]
	var la: Vector3 = (pont as Node3D).to_local(p._joueur.global_position)
	if _point_mer < 0:
		# Le point du chemin le plus proche ; ensuite, toujours le suivant, jamais en arrière
		# (045123, traite 1 : il revenait sans cesse à la trappe, et le navire l'a emporté).
		_point_mer = 1
		for k in range(1, chemin.size() - 1):
			if _a_plat(_v(chemin[k]) - la).length() < _a_plat(_v(chemin[_point_mer]) - la).length():
				_point_mer = k
	while _point_mer < chemin.size() - 1 and _a_plat(_v(chemin[_point_mer]) - la).length() < 0.7:
		_point_mer += 1
	var but := _v(chemin[_point_mer])
	if _point_mer >= chemin.size() - 1:
		but += Vector3(3.0, 0.0, 0.0)  # au-delà du bastingage, dans l'eau
		if p._temps - _f_a > 0.8:
			_f_a = p._temps
			p._appuyer(KEY_SPACE)  # par-dessus
	_marcher(p, (pont as Node3D).to_global(but))


# --- Marcher ------------------------------------------------------------------------------

## Tourné vers [param but], W tenu ; un saut s'il bute (par rapport au navire, s'il est dessus).
func _marcher(p, but: Vector3) -> void:
	for k: Key in [KEY_S, KEY_Q, KEY_E]:
		tenir(p, k, false)
	var ici: Vector3 = p._joueur.global_position
	var vers := _a_plat(but - ici)
	var tourne: bool = p._orienter(vers)
	tenir(p, KEY_W, tourne or _angle_cap(p, vers) < 0.7)
	var pont: Variant = _navire.get("pont")
	var repere: Vector3 = (pont as Node3D).to_local(ici) if pont != null and _a_bord(p) else ici
	if _bouge == Vector3.INF or repere.distance_to(_bouge) > 0.3:
		_bouge = repere
		_bouge_a = p._temps
	elif p._temps - _bouge_a > BUTE_S:
		_bouge_a = p._temps
		_sauts += 1
		_compter("saut, bute")
		p._appuyer(KEY_SPACE)


func _a_bord(p) -> bool:
	var pont: Variant = _navire.get("pont") if is_instance_valid(_navire) else null
	return pont != null and is_instance_valid(p._joueur) and pont.porte(p._joueur)


func _dit_phase(p, quoi: String) -> void:
	if quoi != _phase:
		_phase = quoi
		p._noter("navire : %s (héros en %s)" % [quoi, p._arrondi(p._joueur.global_position)])


static func _v(l: Array) -> Vector3:
	return Vector3(float(l[0]), float(l[1]), float(l[2]))


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
