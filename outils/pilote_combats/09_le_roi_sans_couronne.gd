extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 09_le_roi_sans_couronne.gd — Quête 9 : le roi du tumulus, pour le pilote de l'alpha
## =============================================================================
## « roi » : il entre par le couloir (à pied, W, A, D), prend la couronne sur les genoux du
## roi (F tout près), et joue l'idée du pilote du test (scripts/lieux/tumulus/pilote_tumulus.gd),
## refaite avec les touches seulement : la couronne en main, il la pose sur un tombeau entier
## (F) ; le roi vient l'écraser, son arme reste prise dans la pierre : il est à découvert, on
## le frappe (clic droit sur lui, le tir part seul, la touche 1 et les attaques de la barre).
## Plus de tombeau : il la lance par-dessus le roi (la touche du bouclier, qui lance tant qu'il
## porte). Ce qui s'annonce (le roi, la voûte, les gardes) : il en sort, et pare le coup du
## roi qui se pare (la touche du blocage de la barre). Au deuxième temps, un garde à moins de
## 7 m passe avant le roi, qui ne sent rien derrière sa garde.
## « armee » : le pilote commun (il sort, et se bat contre ceux qui se lèvent).

const Roi := preload("res://scripts/lieux/tumulus/roi.gd")
const Porteur := preload("res://scripts/lieux/porteur.gd")
const MARGE_M := 0.7
const AU_CONTACT_M := 1.9
const PARE_A_S := 0.45
const ATTAQUES := ["foudre", "coup_puissant", "lancer_poignards"]
const ENTREE_S := 90.0

var _lieu: Node3D
var _porteur: Node
var _jetee := false
var _f_a := -100.0
var _vue: Node3D = null      # la cible montrée (clic gauche), pour ne pas recliquer


func debut(p, etape: Dictionary) -> bool:
	au_but = false
	_fuit = false
	combattre_en_chemin = true
	var id := str(etape.get("id", ""))
	if id == "tumulus":
		# Fait à « rayon_m » du milieu du tumulus (aller_au_lieu.gd).
		var lieu := lieu_vivant(p, str(etape.get("lieu_vivant", "tumulus")))
		var point := _point_de(etape)
		if lieu == null and point == Vector3.INF:
			p._noter("tumulus : ni lieu ni point, le pilote commun joue l'étape")
			return false
		aller_au_but(p, lieu, point, float(etape.get("rayon_m", 30.0)) * 0.6, "le tumulus")
		return true
	if id == "armee":
		return await _l_armee(p, etape)
	if id != "roi":
		return false
	_lieu = _le_tumulus(p)
	if _lieu == null:
		p._noter("tumulus : pas de lieu « tumulus » sur la carte, le pilote commun joue l'étape")
		return false
	_porteur = Porteur.de(p._joueur)
	if not _dans_la_salle(p):
		await _entrer(p)
	p._noter("tumulus : héros %s la salle, étape du lieu « %s », engagé %s, roi %s" % ["dans" if _dans_la_salle(p) else "HORS de",
		_lieu.etape, _lieu.engage, _vie_de(_lieu.roi)])
	viser(p, _lieu.roi, "le roi du tumulus")
	return true


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	if au_but:
		_fuir_s_il_le_faut(p)
		return tenir_le_but(p)
	if not heros_vivant(p) or not is_instance_valid(_lieu) or _lieu.etape == "ouvert":
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	var roi: Node = _lieu.cerveau
	if roi == null or not is_instance_valid(_lieu.roi):
		return true  # entre deux rois (la carte, le réveil)
	if not _lieu.engage:
		_prendre_la_couronne(p)
		return true
	var ouvert: bool = roi.a_decouvert() or roi.temps == Roi.Temps.COINCE and roi.acte == 1
	var visee: Node3D = _lieu.roi if ouvert else _la_cible(p, roi)
	if _esquiver(p, roi):
		return true
	if ouvert:
		_frapper(p, visee)
	elif _porteur.porte() != null:
		_appater(p)
	elif not roi.coiffe and _lieu.couronne.libre() and _lieu.couronne.prenable \
			and _lieu.tombeau_sous(_lieu.couronne) == null and not _il_y_va(roi):
		_prendre_la_couronne(p)
	else:
		_frapper(p, visee)
	return true


func fin(p, _etape: Dictionary) -> void:
	lacher(p)
	if au_but:
		p._noter("tumulus, au but%s : %s ; fait : %s" % [" (il a fui)" if _fuit else "", chiffres(p), JSON.stringify(_faits)])
		return
	var roi: Node = _lieu.cerveau if is_instance_valid(_lieu) else null
	p._noter("tumulus, roi : %s ; étape du lieu « %s », acte %s ; fait : %s" % [chiffres(p), _lieu.etape if is_instance_valid(_lieu) else "?",
		roi.acte if roi != null else "?", JSON.stringify(_faits)])


# --- L'armée : sortir, se battre, fuir ----------------------------------------------------
# l_armee_se_reveille.gd : elle se lève quand il est sorti (« sortie_m ») ; l'étape est faite
# quand tous sont tombés, ou qu'il est à « fuite_m » du tumulus. Il sort par le couloir, va au
# repère du but (« lieu »), combat ceux qui se lèvent ; sous FUIR_SOUS de sa vie, il fuit au-delà
# de « fuite_m », comme un joueur qui ne veut pas mourir.

const FUIR_SOUS := 0.35

var _fuit := false
var _fuite_m := 95.0


static func _point_de(etape: Dictionary) -> Vector3:
	if etape.get("lieu") is Array:
		return Vector3(float(etape["lieu"][0]), 0.0, float(etape["lieu"][2]))
	return Vector3.INF


func _l_armee(p, etape: Dictionary) -> bool:
	_lieu = _le_tumulus(p)
	var point := _point_de(etape)
	if _lieu == null or point == Vector3.INF:
		p._noter("tumulus, armée : ni tumulus ni repère, le pilote commun joue l'étape")
		return false
	_fuite_m = float(etape.get("fuite_m", 95.0))
	var dedans := _a_plat(_lieu.to_local(p._joueur.global_position)).length() < float(_lieu.fiche["butte"]["seuil_m"][0][0]) - 0.5
	if dedans:
		await _sortir(p)
	aller_au_but(p, null, point, 2.5, "l'armée du tumulus : dehors, au repère")
	return true


func _sortir(p) -> void:
	var depuis: float = p._temps
	var seuil: Array = _lieu.fiche["butte"]["seuil_m"]
	var repere: Node3D = _lieu.get("butte") if _lieu.get("butte") is Node3D else _lieu
	for local: Vector3 in [Vector3(0.0, 0.0, float(seuil[1][0])), Vector3(0.0, 0.0, float(seuil[0][0])),
			Vector3(0.0, 0.0, float(seuil[0][0]) + 4.0)]:
		var point: Vector3 = repere.to_global(local)
		while heros_vivant(p) and p._temps - depuis < ENTREE_S and _a_plat(point - p._joueur.global_position).length() > 1.2:
			var vers: Vector3 = point - p._joueur.global_position
			p._orienter(vers)
			tenir(p, KEY_W, absf(angle_difference(float(p._joueur.get("cap")), atan2(vers.x, vers.z))) < 0.8)
			await p.physics_frame
	lacher(p)
	p._noter("tumulus : sorti par le couloir en %d s, héros à %.0f m du milieu" % [roundi(p._temps - depuis),
		_a_plat(p._joueur.global_position - _lieu.global_position).length()])


func _fuir_s_il_le_faut(p) -> void:
	if _fuit or not is_instance_valid(_lieu) or not heros_vivant(p) or vie(p) >= vie_max(p) * FUIR_SOUS:
		return
	_fuit = true
	combattre_en_chemin = false
	lacher(p)
	cible = null
	var loin := _a_plat(p._joueur.global_position - _lieu.global_position)
	var sens := loin.normalized() if loin.length() > 1.0 else Vector3.BACK
	_but = null
	_but_point = _lieu.global_position + sens * (_fuite_m + 15.0)
	_but_m = 5.0
	_compter("fuite")
	p._noter("tumulus, armée : vie %d / %d, il fuit à %.0f m du tumulus" % [vie(p), vie_max(p), _fuite_m + 15.0])


# --- Entrer -----------------------------------------------------------------------------

func _le_tumulus(p) -> Node3D:
	for n: Node in p.get_nodes_in_group(&"lieux_vivants"):
		if str(n.get("id")) == "tumulus" and (n as Node3D).is_inside_tree():
			return n
	return null


## Devant le couloir, puis dedans, jusqu'au milieu de la salle. Le couloir part vers +z de la
## butte (butte.gd) ; ses bouts : « seuil_m » de la fiche du lieu ([z, y] dehors, puis dedans).
func _entrer(p) -> void:
	var depuis: float = p._temps
	var butte: Dictionary = _lieu.fiche["butte"]
	var seuil: Array = butte["seuil_m"]
	var dehors := float(seuil[0][0]) + 3.0
	var etapes: Array[Vector3] = [Vector3(0.0, 0.0, dehors), Vector3(0.0, 0.0, float(seuil[1][0])),
		Vector3(0.0, 0.0, float(butte["salle_m"]) * 0.4)]
	var repere: Node3D = _lieu.get("butte") if _lieu.get("butte") is Node3D else _lieu
	for local: Vector3 in etapes:
		var point: Vector3 = repere.to_global(local)
		while heros_vivant(p) and p._temps - depuis < ENTREE_S and _a_plat(point - p._joueur.global_position).length() > 1.2:
			var vers: Vector3 = point - p._joueur.global_position
			if local.z >= dehors and vers.length() > 12.0:
				vers = p._prochain_pas(point) - p._joueur.global_position  # par les chemins, jusqu'au seuil
			p._orienter(vers)
			tenir(p, KEY_W, absf(angle_difference(float(p._joueur.get("cap")), atan2(vers.x, vers.z))) < 0.8)
			await p.physics_frame
	lacher(p)
	p._noter("tumulus : entré par le couloir en %d s, héros en %s (%s la salle)" % [roundi(p._temps - depuis),
		p._arrondi(p._joueur.global_position), "dans" if _dans_la_salle(p) else "HORS de"])


# --- Ce qu'il fait ----------------------------------------------------------------------


func _la_cible(p, roi: Node) -> Node3D:
	if roi.acte != 2:
		return _lieu.roi
	var pres: Node3D = _lieu.roi
	var loin := 7.0
	for garde: Node3D in p.get_nodes_in_group(Roi.GARDES):
		var ici := garde.global_position.distance_to(p._joueur.global_position)
		if garde.est_vivant() and ici < loin:
			loin = ici
			pres = garde
	return pres


func _il_y_va(roi: Node) -> bool:
	return roi.acte == 3 and _jetee and roi.temps in [Roi.Temps.CHERCHE, Roi.Temps.RAMASSE]


func _prendre_la_couronne(p) -> void:
	_jetee = false
	if _aller_vers(p, _lieu.couronne.global_position, 2.0):
		_f(p, "prendre la couronne")


func _dangers(p, roi: Node) -> Array:
	var tous := [roi, roi.voute]
	for garde: Node3D in p.get_nodes_in_group(Roi.GARDES):
		if garde.est_vivant() and garde.has_node("CoupDeGarde"):
			tous.append(garde.get_node("CoupDeGarde"))
	return tous


func _esquiver(p, roi: Node) -> bool:
	var vus := []
	var reste := INF
	for danger: Node in _dangers(p, roi):
		var dans: float = danger.tombe_dans()
		if dans == INF:
			continue
		vus.append(danger)
		reste = minf(reste, dans)
	if vus.is_empty():
		return false
	var combat: Node = p._joueur.get_node("CombatJoueur")
	if roi in vus and roi.se_pare():
		if roi.tombe_dans() <= PARE_A_S and not combat.bouclier_leve() and _porteur.porte() == null \
				and float(combat.recharge_restante("blocage")) <= 0.0:
			aller_dans(p, Vector3.ZERO)
			if barre(p, ["blocage"], "parer le roi"):
				_compter("parade")
		if combat.bouclier_leve():
			aller_dans(p, Vector3.ZERO)
			return true
	if not _dessous(vus, p._joueur.global_position):
		return false
	_compter("esquive")
	aller_dans(p, _sortie(p, vus))
	if reste < 0.35:
		barre(p, ["dash", "roulade"], "esquive")
	return true


func _dessous(vus: Array, point: Vector3) -> bool:
	for sens: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		if vus.any(func(d: Node) -> bool: return d.touche(point + sens * MARGE_M)):
			return true
	return false


func _sortie(p, vus: Array) -> Vector3:
	var cap: float = float(p._joueur.get("cap"))
	var choix := Vector3(sin(cap), 0.0, cos(cap))
	var mieux := INF
	var ici: Vector3 = p._joueur.global_position
	var libre_des := 1 if _praticable(ici) else 4
	for i in 16:
		var sens := Vector3.BACK.rotated(Vector3.UP, i * TAU / 16.0)
		for pas in range(1, 14):
			var la: Vector3 = ici + sens * (pas * 0.5)
			if not _praticable(la):
				if pas >= libre_des:
					break
				continue
			if not _dessous(vus, la):
				if pas < mieux:
					mieux = pas
					choix = sens
				break
	return choix


func _praticable(point: Vector3) -> bool:
	var ici: Vector3 = _lieu.to_local(point)
	if Vector2(ici.x, ici.z).length() > float(_lieu.fiche["butte"]["salle_m"]) - 1.2 or ici.z < -5.6 and absf(ici.x) < 1.6:
		return false
	return _lieu.tombeaux.all(func(t: Node3D) -> bool:
		return Vector2(t.global_position.x - point.x, t.global_position.z - point.z).length() > 1.7)


func _appater(p) -> void:
	var entiers: Array = _lieu.tombeaux.filter(func(t: Node3D) -> bool: return t.tient())
	if entiers.is_empty():
		_jeter_derriere_lui(p)
		return
	entiers = entiers.filter(func(t: Node3D) -> bool: return not t.garde_debout())
	if entiers.is_empty():
		_frapper(p, _la_cible(p, _lieu.cerveau))
		return
	var ici: Vector3 = p._joueur.global_position
	entiers.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(ici) < b.global_position.distance_to(ici))
	if _aller_vers(p, entiers[0].global_position, 2.0) and _porteur.support_a_portee() != null:
		if _f(p, "poser la couronne sur un tombeau"):
			_compter("tombeau")


func _jeter_derriere_lui(p) -> void:
	var vers: Vector3 = _a_plat(_lieu.roi.global_position - p._joueur.global_position)
	if vers.length() > 4.0:
		_aller_vers(p, _lieu.roi.global_position, 3.6)
		return
	aller_dans(p, Vector3.ZERO)
	if p._orienter(vers) and barre(p, ["blocage"], "lancer la couronne par-dessus le roi"):
		_jetee = true
		_compter("lancer")


func _frapper(p, qui: Node3D) -> void:
	if not vivant(qui):
		return
	var loin := distance(p, qui)
	var portee_ici := minf(portee(p) * 0.8, 6.0)  # dans la salle : jamais loin
	if loin > portee_ici:
		_aller_vers(p, qui.global_position, portee_ici)
	else:
		aller_dans(p, Vector3.ZERO)
	var tourne: bool = p._orienter(qui.global_position - p._joueur.global_position)
	if not tourne:
		return
	if qui != cible or not _engagee(p):
		if p._temps - _clic_a > CLIC_S:
			_clic_a = p._temps
			_clics += 1
			cible = qui
			var ecran: Vector3 = qui.global_position + Vector3.UP
			if not p._camera.is_position_behind(ecran):
				p._clic(p._camera.unproject_position(ecran), MOUSE_BUTTON_RIGHT)
	var combat: Node = p._joueur.get_node("CombatJoueur")
	if p._temps - _barre_a > 0.5 and not combat.en_action():
		for id: String in ATTAQUES:
			if id == "foudre" and _lieu.cerveau.temps != Roi.Temps.COINCE:
				continue
			if barre(p, [id], "frapper"):
				_barre_a = p._temps
				return
		if p._temps - _un_a > TOUCHE_1_S:
			_un_a = p._temps
			p._appuyer(KEY_1)


## F, au plus une fois par seconde (porteur.gd : prendre, ou poser sur le support à portée).
func _f(p, pourquoi: String) -> bool:
	if p._temps - _f_a < 1.0:
		return false
	_f_a = p._temps
	_compter("F : " + pourquoi)
	p._appuyer(KEY_F)
	return true


## Vers [param point] (W, S, Q, E sans tourner), un tombeau en travers contourné ; vrai s'il y est.
func _aller_vers(p, point: Vector3, pres: float) -> bool:
	var vers := _a_plat(point - p._joueur.global_position)
	if vers.length() <= pres:
		aller_dans(p, Vector3.ZERO)
		return true
	var sens := vers.normalized()
	if vers.length() > 2.6 and _dans_la_salle(p):
		for angle: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.5, -1.5]:
			var essai := sens.rotated(Vector3.UP, angle)
			if _praticable(p._joueur.global_position + essai * 1.4):
				sens = essai
				break
	aller_dans(p, sens)
	return false


func _dans_la_salle(p) -> bool:
	var ici: Vector3 = _lieu.to_local(p._joueur.global_position)
	return Vector2(ici.x, ici.z).length() < float(_lieu.fiche["butte"]["salle_m"]) - 1.3


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
