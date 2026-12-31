extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 04_le_phare.gd — Quête 4, « Le phare » : le gardien, pour le pilote de l'alpha
## =============================================================================
## Le feu allumé, le gardien (squelette à la hache) se retourne et remonte : il arrive en haut,
## là où finit la rampe, derrière le héros (scripts/histoire_acte1b/phare.gd, _lever_le_gardien).
## Le héros reste sur la dalle du sommet : il ne marche pas vers lui (au bord, un pas de trop et
## c'est la chute de quinze mètres). Tourné vers lui (A, D), un clic droit pour l'engager, la
## touche 1, jusqu'à ce qu'il tombe.
## L'étape « sommet » (« Il ne reste que la rampe du dehors. Monte. ») : la rampe lue dans le
## phare (son rayon, ses tours, son départ, la hauteur de la tour) ; il fait le tour au large
## jusqu'à son pied, puis la monte, un peu devant lui sur l'hélice, jusqu'au palier. Qui le
## touche ou s'approche à moins de 6 m, il le combat d'abord (sur la rampe, sans marcher vers
## lui). Les autres étapes : le pilote commun (la porte, le feu).

const AU_LARGE_M := 9.0      # le cercle où il tourne autour du phare, loin de la rampe basse
const DEVANT_RAD := 0.55     # sur la rampe : où il vise, en avant sur l'hélice
const MENACE_M := 6.0
const RIPOSTE_M := 40.0
const TOUCHE_S := 3.0

var _phare: Node3D
var _monte := false
var _allume := false
var _f_a := -100.0
var _geste_dit := ""
var _pv := -1
var _touche_a := -100.0
var _dit := ""
var _jusqu_au_pied := false
var _pied_atteint := false
var _sans_arret := false


func debut(p, etape: Dictionary) -> bool:
	var id := str(etape.get("id", ""))
	if id == "sommet":
		_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
		if _phare == null or not (_phare.get("reglages") is Dictionary) or not _phare.reglages.has("rampe"):
			p._noter("phare, sommet : pas de phare ou pas de rampe lue, le pilote commun joue l'étape")
			return false
		_monte = true
		_pv = vie(p)
		_debut = p._temps
		_pv_debut = _pv
		_pv_min = _pv
		var r: Dictionary = _phare.reglages["rampe"]
		p._noter("phare, sommet : la rampe lue (rayon %.1f m, %.1f tours depuis %d°, tour de %.1f m) ; héros à %.1f m du phare" % [
			float(r["rayon_m"]), float(r["tours"]), int(r["depart_deg"]), float(_phare.hauteur), _a_plat(_ici(p)).length()])
		await _se_preparer(p)
		return true
	_monte = false
	_allume = false
	if id == "allumer":
		_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
		if _phare == null or _phare.get("foyer") == null:
			p._noter("phare, allumer : pas de phare ou pas de foyer, le pilote commun joue l'étape")
			return false
		_allume = true
		_sans_arret = true
		_pv = vie(p)
		_debut = p._temps
		_pv_debut = _pv
		_pv_min = _pv
		var foyer: Node3D = _phare.foyer
		p._noter("phare, allumer : le foyer à %.1f m (le geste à moins de %.1f m, tenu %.0f s) ; héros à %.1f m de haut" % [
			p._joueur.global_position.distance_to(foyer.global_position), float(foyer.portee_m), float(foyer.duree_s), _ici(p).y])
		return true
	if id != "gardien":
		return false
	_phare = noeud_au_script(p, "histoire_acte1b/phare.gd")
	if _phare == null:
		p._noter("phare, gardien : pas de phare sur la carte, le pilote commun joue l'étape")
		return false
	# Il se retourne quand l'étape commence (phare.gd, deux fois par seconde) : 10 s au plus.
	var depuis: float = p._temps
	while not vivant(_phare.get("gardien")) and p._temps - depuis < 10.0:
		await attendre(p, 0.25)
	if not vivant(_phare.get("gardien")):
		p._noter("phare, gardien : pas levé en %d s, le pilote commun joue l'étape" % roundi(p._temps - depuis))
		return false
	var la: Vector3 = _phare.to_local(p._joueur.global_position)
	rester = la.y > float(_phare.hauteur) - 1.5
	viser(p, _phare.gardien, "le gardien du phare, levé ; héros à %.1f m de haut (sommet à %.1f)" % [la.y, float(_phare.hauteur)])
	return true


func image(p, _etape: Dictionary) -> bool:
	if not _monte:
		battement(p, "le combat de l'étape")
	if _monte:
		return _monter(p)
	if _allume:
		return _allumer(p)
	return frapper(p)


func fin(p, _etape: Dictionary) -> void:
	if _allume:
		lacher(p)
		p._noter("phare, allumer : %s ; feu %s ; fait : %s" % [chiffres(p), "allumé" if is_instance_valid(_phare) and _phare.allume else "éteint",
			JSON.stringify(_faits)])
		return
	if _monte:
		lacher(p)
		var la := _ici(p) if is_instance_valid(_phare) and heros_vivant(p) else Vector3(0, -1, 0)
		p._noter("phare, sommet : %s ; héros à %.1f m de haut, %.1f m de l'axe" % [chiffres(p), la.y, _a_plat(la).length()])
		return
	var haut := _phare.to_local(p._joueur.global_position).y if is_instance_valid(_phare) and heros_vivant(p) else -1.0
	p._noter("phare, gardien : %s ; héros à %.1f m de haut" % [chiffres(p), haut])


# --- Le feu -----------------------------------------------------------------------
# En haut, le foyer (un geste tenu, geste_tenu.gd) : à moins de « portee_m », F, et il ne bouge
# plus tant que le geste dure ; un coup reçu ou un pas de trop l'arrête. Tombé de la dalle, il
# remonte par la rampe.

func _allumer(p) -> bool:
	if not heros_vivant(p) or not is_instance_valid(_phare):
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	var la := _ici(p)
	var foyer: Node3D = _phare.foyer
	battement(p, "phare, allumer : %.1f m de haut, %.1f m du foyer, geste %s" % [la.y, p._joueur.global_position.distance_to(foyer.global_position),
		"en cours" if foyer.en_cours else "pas commencé"])
	if bool(_phare.allume) or bool(foyer.fini):
		lacher(p)
		return true
	if la.y < float(_phare.hauteur) - 1.2 and not _phare.au_sommet(la):
		_geste("tombé de la dalle, il remonte")
		_monter(p)
		return true
	if bool(foyer.en_cours):
		_geste("le geste est commencé, il ne bouge plus")
		aller_dans(p, Vector3.ZERO)
		return true
	var vers: Vector3 = foyer.global_position - p._joueur.global_position
	vers.y = 0.0
	if foyer.a_portee():
		aller_dans(p, Vector3.ZERO)
		if p._temps - _f_a > 1.2:
			_f_a = p._temps
			_compter("F au foyer")
			_geste("à portée du foyer, F")
			p._appuyer(KEY_F)
		return true
	_geste("vers le foyer")
	var tourne: bool = p._orienter(vers)
	if tourne or _angle_au_cap(p, vers) < 0.5:
		aller_dans(p, vers)
	else:
		aller_dans(p, Vector3.ZERO)
	return true


func _geste(quoi: String) -> void:
	if quoi != _geste_dit:
		_geste_dit = quoi
		_compter(quoi)


# --- Avant de monter --------------------------------------------------------------
# Les arbalétriers de la grève tirent de plus loin que son arbalète, et sur la rampe il ne peut
# ni les chercher ni s'abriter. Comme un joueur : au pied de la rampe, il abat d'abord ce qui
# est éveillé à moins de NETTOIE_M de là, mange s'il le faut (le sac, comme après un combat),
# puis monte sans s'arrêter.

const NETTOIE_M := 30.0
const PIED_S := 90.0
const NETTOIE_S := 180.0


func _se_preparer(p) -> void:
	_sans_arret = false
	_jusqu_au_pied = true
	_pied_atteint = false
	var depuis: float = p._temps
	if _ici(p).y > 0.6:
		_sans_arret = true  # déjà sur la rampe : il continue
		return
	while heros_vivant(p) and is_instance_valid(_phare) and not _pied_atteint and p._temps - depuis < PIED_S and _ici(p).y <= 0.6:
		_monter(p)
		await p.physics_frame
	_jusqu_au_pied = false
	lacher(p)
	if not heros_vivant(p) or not is_instance_valid(_phare):
		return
	var pied: Vector3 = _phare.to_global(_le_pied_de_derriere())
	p._noter("phare, sommet : %s le pied de la rampe en %d s ; il nettoie à %d m de là" % ["devant" if _pied_atteint else "PAS devant",
		roundi(p._temps - depuis), roundi(NETTOIE_M)])
	if p.has_method("_manger_s_il_faut"):
		await p._manger_s_il_faut()  # rien d'éveillé tout près, et la vie basse : il mange d'abord
	depuis = p._temps
	var abattus := 0
	while heros_vivant(p) and p._temps - depuis < NETTOIE_S:
		battement(p, "phare, il nettoie le pied de la rampe, %d abattus" % abattus)
		if vivant(cible) and _a_plat(p._joueur.global_position - pied).length() > NETTOIE_M + 10.0:
			_laisses[cible] = true  # il fuit : il ne le suit pas loin du phare
			p._noter("combat : « %s » laissé, il l'aurait suivi à plus de %d m du pied de la rampe" % [_nom(cible), roundi(NETTOIE_M + 10.0)])
			lacher(p)
			cible = null
		elif vivant(cible) and not sans_effet(p):
			rester = false
			frapper(p)
		else:
			if cible != null and not vivant(cible) and not _laisses.has(cible):
				abattus += 1
			cible = null
			var lui := ennemi_menacant(p, NETTOIE_M, false, pied)
			if lui == null:
				break
			viser(p, lui, "au pied de la rampe, éveillé à %.0f m d'elle" % (lui.global_position - pied).length())
		await p.physics_frame
	lacher(p)
	cible = null
	p._noter("phare, sommet : pied nettoyé en %d s, %d abattus, %d laissés ; vie %d / %d" % [roundi(p._temps - depuis), abattus,
		_laisses.size(), vie(p), vie_max(p)])
	if heros_vivant(p) and p.has_method("_manger_s_il_faut"):
		await p._manger_s_il_faut()
	_pv = vie(p)
	_sans_arret = true


func _le_pied_de_derriere() -> Vector3:
	var depart := deg_to_rad(float(_phare.reglages["rampe"]["depart_deg"]))
	var pied := Vector3(cos(depart), 0.0, sin(depart)) * float(_phare.reglages["rampe"]["rayon_m"])
	return pied - Vector3(-sin(depart), 0.0, cos(depart)) * 3.0


# --- La rampe ---------------------------------------------------------------------

func _ici(p) -> Vector3:
	return _phare.to_local(p._joueur.global_position)


func _monter(p) -> bool:
	if not heros_vivant(p) or not is_instance_valid(_phare):
		lacher(p)
		return false
	var v := vie(p)
	if v < _pv:
		_touche_a = p._temps
	_pv = v
	_pv_min = mini(_pv_min, v)
	var la := _ici(p)
	var r_: Dictionary = _phare.reglages["rampe"]
	var sur_la_rampe := la.y > 0.6 and absf(_a_plat(la).length() - float(r_["rayon_m"])) < float(r_["largeur_m"]) / 2.0 + 0.8
	battement(p, "phare, sommet : %.1f m de haut, %.1f m de l'axe, %s" % [la.y, _a_plat(la).length(), _dit])
	if (not _sans_arret or not sur_la_rampe) and _se_defendre(p, sur_la_rampe):
		return true
	if vivant(cible):
		lacher(p)
		cible = null
	var r: Dictionary = _phare.reglages["rampe"]
	var R := float(r["rayon_m"])
	var depart := deg_to_rad(float(r["depart_deg"]))
	var fin_a := depart + float(r["tours"]) * TAU
	var k := float(_phare.hauteur) / (fin_a - depart)
	var vise: Vector3
	if sur_la_rampe:
		var a := _sur_l_helice(la, depart, fin_a, k)
		if a >= fin_a - 0.05:
			_dire(p, "sur le palier, vers la dalle")
			vise = Vector3(cos(fin_a + 0.25), 0.0, sin(fin_a + 0.25)) * (R - 1.5) + Vector3.UP * la.y
		else:
			_dire(p, "monte la rampe")
			var b := minf(a + DEVANT_RAD, fin_a + 0.25)
			vise = Vector3(cos(b), 0.0, sin(b)) * R + Vector3.UP * ((b - depart) * k)
	else:
		# Au pied : il arrive par derrière son départ, dans le sens de la montée.
		var pied := Vector3(cos(depart), 0.0, sin(depart)) * R
		var montee := Vector3(-sin(depart), 0.0, cos(depart))  # le sens de l'hélice, à son départ
		var avant := pied - montee * 3.0
		var angle := atan2(la.z, la.x)
		var angle_avant := atan2(avant.z, avant.x)
		var ecart := wrapf(angle_avant - angle, -PI, PI)
		var loin := _a_plat(la).length()
		var dedans := loin < float(_phare.reglages["tour"]["rayon_m"]) and la.y < 1.5
		if dedans:
			# Dans la tour (entré en se battant) : la porte, vers +x, d'abord en face, puis dehors. Il
			# visait la rampe à travers le mur (045526, traite 1, quinze minutes).
			_dire(p, "dans la tour, il ressort par la porte")
			vise = Vector3(2.0, 0.0, 0.0) if absf(la.z) > 0.3 and la.x < 2.6 else Vector3(float(_phare.reglages["tour"]["rayon_m"]) + 3.5, 0.0, 0.0)
		elif _jusqu_au_pied and _a_plat(la - avant).length() < 2.0:
			_pied_atteint = true
			lacher(p)
			return true
		if dedans:
			pass
		elif _a_plat(la - avant).length() < 1.2 or (_a_plat(la - avant).dot(montee) > -0.3 and _a_plat(la - pied).length() < 3.5):
			_dire(p, "au pied de la rampe, il y monte")
			vise = pied + montee * 3.0
		elif absf(ecart) < 0.35 and loin < AU_LARGE_M + 1.0:
			_dire(p, "derrière le pied de la rampe")
			vise = avant
		elif loin > AU_LARGE_M + 3.0:
			_dire(p, "vers le phare")
			vise = Vector3(cos(angle), 0.0, sin(angle)) * AU_LARGE_M
		else:
			_dire(p, "tourne au large du phare")
			var pas := clampf(ecart, -0.6, 0.6)
			vise = Vector3(cos(angle + pas), 0.0, sin(angle + pas)) * AU_LARGE_M
			if absf(ecart) < 0.6:
				vise = avant
	var vers: Vector3 = _phare.to_global(vise) - p._joueur.global_position
	vers.y = 0.0
	var tourne: bool = p._orienter(vers)
	# Sur la rampe, il ne marche que tourné à peu près dans le bon sens : un pas de travers, et
	# c'est le vide.
	# (Seulement W, S, Q, E lâchés : lacher() lâcherait aussi A et D, qu'_orienter vient de tenir,
	# et il ne tournerait jamais.)
	if sur_la_rampe and not tourne and _angle_au_cap(p, vers) > 0.6:
		aller_dans(p, Vector3.ZERO)
	else:
		aller_dans(p, vers)
	_coince(p, la, vise)
	return true


## Coincé sur la rampe (moins de 0,3 m en COINCE_RAMPE_S) : ce qu'il voit au journal, une fois,
## puis un saut en avançant, comme un joueur.
const COINCE_RAMPE_S := 3.0
var _bouge_de := Vector3.INF
var _bouge_a := 0.0


func _coince(p, la: Vector3, vise: Vector3) -> void:
	var ici: Vector3 = p._joueur.global_position
	if _bouge_de == Vector3.INF or ici.distance_to(_bouge_de) > 0.3:
		_bouge_de = ici
		_bouge_a = p._temps
		return
	if p._temps - _bouge_a < COINCE_RAMPE_S:
		return
	_bouge_a = p._temps
	_compter("coincé, saute")
	p._noter("phare, sommet : coincé %d s en %s (local %s, %.2f m de l'axe), vise %s, écart au cap %.2f rad, touches %s, au sol %s ; il saute" % [
		roundi(COINCE_RAMPE_S), p._arrondi(ici), la.snappedf(0.01), _a_plat(la).length(), vise.snappedf(0.01),
		_angle_au_cap(p, _phare.to_global(vise) - ici), JSON.stringify(_tenues), p._joueur.is_on_floor()])
	p._appuyer(KEY_SPACE)


## Le point de l'hélice où il se tient : l'angle de son tour (il y en a un par tour) dont la
## hauteur est la plus proche de la sienne.
func _sur_l_helice(la: Vector3, depart: float, fin_a: float, k: float) -> float:
	var angle := fposmod(atan2(la.z, la.x) - depart, TAU) + depart
	var meilleur := angle
	var a := angle
	while a <= fin_a + 0.3:
		if absf((a - depart) * k - la.y) < absf((meilleur - depart) * k - la.y):
			meilleur = a
		a += TAU
	return minf(meilleur, fin_a)


func _angle_au_cap(p, vers: Vector3) -> float:
	var cap: float = float(p._joueur.get("cap")) if p._joueur.get("cap") != null else 0.0
	var devant := Vector3(sin(cap), 0.0, cos(cap))
	return devant.angle_to(Vector3(vers.x, 0.0, vers.z).normalized())


## Qui l'a touché il y a peu, ou s'approche : il le combat. Au pied et bas sur la rampe (moins
## de HAUT_M), il marche vers lui (les arbalétriers de la grève tirent de plus loin que son
## arbalète) ; plus haut, il ne bouge pas et ne vise que ce qui est à sa portée : un pas de
## travers, c'est la chute, et en haut l'étape est faite.
const HAUT_M := 3.0


func _se_defendre(p, _sur_la_rampe: bool) -> bool:
	var haut := _ici(p).y > HAUT_M
	var touche: bool = p._temps - _touche_a < TOUCHE_S
	if vivant(cible) and distance(p, cible) < RIPOSTE_M and not (haut and distance(p, cible) > portee(p)) and not sans_effet(p):
		rester = haut
		frapper(p)
		return true
	var lui: Node3D = ennemi_menacant(p, MENACE_M)
	if lui == null and touche:
		lui = ennemi_menacant(p, portee(p) if haut else RIPOSTE_M)
	if lui == null:
		return false
	lacher(p)
	rester = haut
	viser(p, lui, "sur le chemin du sommet, il %s" % ("le touche" if touche else "approche"))
	_dit = ""
	frapper(p)
	return true


func _dire(p, quoi: String) -> void:
	if quoi != _dit:
		_dit = quoi
		p._noter("phare, sommet : %s (%.1f m de haut)" % [quoi, _ici(p).y])


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
