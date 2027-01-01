extends "res://scripts/mondes/talos/talos.gd"
## =============================================================================
## chasse.gd — Talos chasse le héros dans les couloirs du labyrinthe (le nouveau combat)
## =============================================================================
## En chantier : « combat » de talos.json le choisit (labyrinthe.gd), /talos chasse l'essaie.
## Il reprend de talos.gd son corps, son éveil sur le parvis, ses coups et l'essai sans perte,
## et change le reste :
##
##   la marche    de case en case, par le chemin des murs (murs.gd, trajet()) ; il pivote sur
##                place avant de repartir ; chaque pied posé s'entend et secoue l'écran de
##                plus en plus fort. Il sait toujours où est le héros : il voit par-dessus
##                les murs.
##   les murs     le fil se rompt à son éveil : ils bougent partout, plus souvent, et
##                s'écartent de lui comme du héros. Un mur qui sort lui coupe la route : il
##                en prend une autre. Il ne traverse jamais un mur debout.
##   le rocher    il ne le lance que s'il voit le héros sans mur entre eux ; le bloc vole
##                droit, et le premier mur sur sa route l'arrête.
##   ses coups    l'écrasement et le balayage, quand rien ne le sépare du héros.
##   les pièges   pieges.gd en pose cinq au début, et en dévoile des neufs quand les murs
##                bougent ; leurs cases ne bougent plus tant qu'ils n'ont pas servi.
##   à genoux     mettre_a_genoux() : un piège l'a pris (piege.gd). « genoux_s » secondes à
##                genoux, le signe blanc « frappe maintenant », les coups comptent en entier.
##                Debout, il encaisse presque tout. Plus de clou, plus de talon, plus de
##                phases : il meurt quand sa vie est vide.
##
## Réglages : « chasse » de data/mondes/labyrinthe/talos.json. Journal : [talos].

signal a_genoux(pourquoi: String)
signal releve

const Murs := preload("res://scripts/mondes/labyrinthe/murs.gd")
const Calques := preload("res://scripts/calques.gd")
const Poussiere := preload("res://scripts/poussiere_de_pierre.gd")
const SigneVulnerable := preload("res://scripts/signe_vulnerable.gd")
const Pieges := preload("res://scripts/mondes/labyrinthe/pieges.gd")
const ROUTE_S := 0.2          # s entre deux regards sur sa route
const ARRIVE := 0.6           # m : à cette distance de son but, il y est
const DROIT := 0.7            # m : aligné sur l'axe d'une case, il peut en sortir sans frôler un pilier
const BLANC := Color(1.0, 1.0, 1.0)

var chasse: Dictionary
var signe: SigneVulnerable
## Les pièges du labyrinthe : c'est par eux qu'il tombe à genoux.
var pieges: Pieges
## Combien de fois il s'est relevé.
var releves := 0
## Pour les essais : le plus long moment resté sur place sans frapper, loin du héros (s).
var plus_long_arret_s := 0.0
## Pour les essais : vrai s'il a un chemin vers le héros en ce moment.
var a_une_route := true

var _murs: Murs
var _temoin: Node3D           # là où il est, pour les murs : ils ne se ferment pas sur lui
var _but := Vector2.ZERO      # vers où il marche
var _face := Vector2.ZERO     # ce qu'il regarde une fois arrivé
var _cap_vers := 0.0
var _pas_duree := 1.0
var _dernier_pied := 1
var _avant_route := 0.0
var _avant_regard := 0.0
var _voit := false
var _arret := 0.0
var _entendu := false
var _rocher_vers := Vector3.ZERO
var _rocher_arrete := false
var _vol_s := 1.0
var _battement := 0.0


func installer(monde: Node3D, anneau: Node3D = null, place: Node3D = null, pierres: Array = []) -> void:
	_murs = monde.murs
	super(monde, anneau, place, pierres)
	_temoin = Node3D.new()
	_temoin.name = "OuIlEst"
	_temoin.set_meta("marge_des_murs", float(chasse["ecart_des_murs_m"]))
	add_child(_temoin)
	signe = SigneVulnerable.new()
	add_child(signe)
	_murs.bouge.connect(_sur_murs)
	pieges = Pieges.new()
	monde.add_child(pieges)
	pieges.preparer(monde, self)
	_cacher_le_clou()
	_noter("la chasse : il poursuivra le héros dans les couloirs (combat en chantier)")


func _lire_les_reglages() -> Dictionary:
	var tout: Dictionary = super()
	chasse = tout["chasse"]
	_fondre(tout, chasse["remplace"])
	return tout


static func _fondre(dans: Dictionary, ce_qui_change: Dictionary) -> void:
	for cle: String in ce_qui_change:
		if ce_qui_change[cle] is Dictionary and dans.get(cle) is Dictionary:
			_fondre(dans[cle], ce_qui_change[cle])
		else:
			dans[cle] = ce_qui_change[cle]


# Plus de clou au talon : celui du corps provisoire ne se montre pas.
func _cacher_le_clou() -> void:
	for clou: Node3D in (corps.get("_clous") if corps.get("_clous") != null else []):
		clou.visible = false


## Vrai quand ses coups comptent en entier : à genoux.
func vulnerable() -> bool:
	return etat == Etat.GENOU


## Ce que les murs ménagent (labyrinthe.gd) : ils ne se ferment pas sur lui.
func corps_a_menager() -> Array:
	return [_temoin] if en_cours() and _temoin != null else []


## Les cases dont les murs ne bougent pas pendant la chasse : celles de sa route vers le héros
## et celles des pièges qui n'ont pas servi.
func cases_gelees() -> Dictionary:
	var gelees: Dictionary = pieges.cases_gelees() if pieges != null else {}
	for case in route_gardee():
		gelees[case] = true
	return gelees


## Sa route vers le héros, case par case. Les murs la lui gardent : ailleurs tout le dédale
## est retiré au hasard à chaque mugissement, et sans cela il repartirait chaque fois par un
## autre chemin, sans jamais arriver (« route_gardee », talos.json).
func route_gardee() -> Array[int]:
	var vide: Array[int] = []
	if not en_cours() or _heros == null or not bool(chasse.get("route_gardee", true)):
		return vide
	var heros := _plan(_heros)
	var moi := _murs.case_de(_ici.x, _ici.y)
	var lui := _murs.case_de(heros.x, heros.y)
	if moi < 0:
		moi = _porte_de_la_mer()
	if lui < 0:
		lui = _porte_de_la_mer() if _au_nord(heros) else _case_la_plus_proche(heros)
	return _murs.trajet(moi, lui)


## Ses deux pieds, dans le monde (pour ce qui le fauche).
func pieds() -> Array[Vector3]:
	return [_monde.to_global(_sol(_pieds[0])), _monde.to_global(_sol(_pieds[1]))]


## Ceux de ses pieds qui pèsent sur le sol, tant qu'il est debout : ce qui déclenche une dalle.
func pieds_poses() -> Array[Vector3]:
	var poses: Array[Vector3] = []
	if etat in [Etat.MARCHE, Etat.ANNONCE, Etat.COUP, Etat.REPRISE]:
		for i in 2:
			if _levee[i] <= 0.01:
				poses.append(_monde.to_global(_sol(_pieds[i])))
	return poses


## Une ligne à l'écran, pour le héros.
func dire_au_heros(texte: String, duree: float) -> void:
	_dire(texte, duree)
	_noter("à l'écran : %s" % texte)


func sortir(qui: Node3D) -> void:
	super(qui)
	_finir_la_chasse()
	pieges.tout_retirer()


## Le pose debout à ce point du monde, tourné vers [param cap] (les essais, un retour).
func poser_en(point: Vector2, cap: float) -> void:
	_ici = point
	_cap = cap
	_cap_vers = cap
	var cote := Vector2.from_angle(cap).orthogonal() * float(reglages["corps"]["ecart_m"]) / 2.0
	_pieds = [_ici - cote, _ici + cote]
	_levee = [0.0, 0.0]
	_pas = -1
	_but = _ici
	_avant_route = 0.0
	_poser_le_corps()


func _remettre_a_neuf() -> void:
	super()
	releves = 0
	_but = _ici
	_face = _centre
	_cap_vers = _cap
	_dernier_pied = 1
	_avant_route = 0.0
	_arret = 0.0
	_entendu = false
	if signe != null:
		signe.fermer()
		_blanchir(0.0)
		_cacher_le_clou()


func _finir_la_chasse() -> void:
	_monde.rythme_des_murs = 0.0
	signe.fermer()
	_blanchir(0.0)


# --- L'éveil ---------------------------------------------------------------------------

func _s_eveiller() -> void:
	super()
	_monde.rompre_le_fil()
	_dire("Talos s'éveille. Le fil s'est rompu : les murs bougent partout.", 7.0)


func _commencer() -> void:
	super()
	_monde.rythme_des_murs = float(chasse["murs_toutes_les_s"])
	_monde.rompre_le_fil()
	pieges.recommencer()
	dire_au_heros(str(pieges.reglages["textes"]["debut"]), 9.0)


func _dire(texte: String, duree: float) -> void:
	if _heros != null and _heros.has_node("Ciblage"):
		_heros.get_node("Ciblage").message(texte, duree)


# --- Chaque image ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	super(delta)
	if _temoin == null or _heros == null:
		return
	_temoin.global_position = _monde.to_global(_sol(_ici))
	if etat == Etat.GENOU:
		signe.global_position = corps.bassin - Vector3.UP * 2.0
		signe.suivre(_duree - _temps, delta)
		_battement = fmod(_battement + delta / maxf(signe.periode, 0.05), 1.0)
		_blanchir(0.25 + 0.75 * (0.5 + 0.5 * cos(TAU * _battement)))
	_mesurer_l_arret(delta)
	_ecouter()
	_passer_la_porte()


# Sur place, sans frapper, loin du héros : ce qu'un essai ne doit jamais voir durer.
func _mesurer_l_arret(delta: float) -> void:
	var loin := _plan(_heros).distance_to(_ici) > float(reglages["marche"]["loin_m"]) + 4.0
	if etat == Etat.MARCHE and _pas < 0 and loin and _ici.distance_to(_but) <= ARRIVE:
		_arret += delta
		plus_long_arret_s = maxf(plus_long_arret_s, _arret)
	else:
		_arret = 0.0


# Une ligne au journal quand on commence à l'entendre, pas à chaque pas.
func _ecouter() -> void:
	if not en_cours():
		return
	var loin := _plan(_heros).distance_to(_ici)
	var portee := float(chasse["pas"]["entendu_m"])
	if not _entendu and loin < portee:
		_entendu = true
		_noter("ses pas s'entendent : il est à %.0f m du héros" % loin)
	elif _entendu and loin > portee * 1.3:
		_entendu = false
		_noter("ses pas ne s'entendent plus : il est à %.0f m du héros" % loin)


# Plus haut que le linteau de la porte de la mer : il l'arrache en passant.
func _passer_la_porte() -> void:
	var porte := _murs.milieu(_porte_de_la_mer()) + Vector2(0.0, -_murs.pas / 2.0)
	if en_cours() and _ici.distance_to(porte) < 7.0 and _monde.decor.linteau_debout():
		_monde.decor.briser_le_linteau()
		SecousseCamera.secouer(get_tree(), 0.3)
		_noter("il passe la porte de la mer : le linteau tombe en poussière")


# Il marche les mains devant lui : elles passent entre les murs.
func _poser_le_corps() -> void:
	super()
	if etat != Etat.MARCHE:
		return
	var sens := Vector2.from_angle(_cap)
	var avant := Vector3(sens.x, 0.0, sens.y)
	var cote := avant.cross(Vector3.UP).normalized()
	var haut := float(reglages["corps"]["hanche_m"]) + float(chasse["mains"]["haut_m"])
	for i in 2:
		corps.mains[i] = _monde.to_global(_sol(_ici) + Vector3.UP * haut + avant * float(chasse["mains"]["devant_m"])
			+ cote * (-1.0 if i == 0 else 1.0) * float(chasse["mains"]["ecart_m"]) / 2.0)


# --- Sa route ------------------------------------------------------------------------------

func _marcher(delta: float) -> void:
	var heros := _plan(_heros)
	_avant_route -= delta
	if _avant_route <= 0.0:
		_avant_route = ROUTE_S
		_but = _viser(heros)
		_face = heros
	_avant_regard -= delta
	if _avant_regard <= 0.0:
		_avant_regard = float(chasse["rocher"]["regard_s"])
		_voit = _voit_le_heros()
	_cap = rotate_toward(_cap, _cap_vers, deg_to_rad(float(chasse["tourne_deg_s"])) * delta)
	_avant_coup -= delta
	if _pas >= 0:
		return
	# Entre deux pas : frapper s'il le peut, sinon un pas de plus.
	if _avant_coup <= 0.0:
		_choisir(heros, heros.distance_to(_ici))
	if attaque != "":
		_levee = [0.0, 0.0]  # il s'arrête net pour frapper
	else:
		_un_pas_de_plus()


# Vers où marcher maintenant, pour rejoindre le héros par les passages ouverts.
func _viser(heros: Vector2) -> Vector2:
	var moi := _murs.case_de(_ici.x, _ici.y)
	var lui := _murs.case_de(heros.x, heros.y)
	var porte := _porte_de_la_mer()
	var devant := _murs.milieu(porte) + Vector2(0.0, -_murs.pas / 2.0 - float(chasse["seuil_m"]))
	a_une_route = true
	if moi < 0:
		# Sur le parvis : droit sur le héros s'il y est aussi, sinon par la porte de la mer.
		if lui < 0 and _au_nord(heros):
			# Entre la porte et le parvis, il finit de sortir avant de tourner.
			return devant if _ici.y > devant.y + ARRIVE else _pres_de(_sur_le_parvis(heros))
		if absf(_ici.x - devant.x) < DROIT and _ici.y > devant.y - ARRIVE:
			return _murs.milieu(porte)
		return devant
	if lui < 0:
		if _au_nord(heros):
			if moi == porte:
				return devant if absf(_ici.x - devant.x) < DROIT else _murs.milieu(porte)
			lui = porte
		else:
			lui = _case_la_plus_proche(heros)  # dehors, ailleurs : il ne sort pas, il s'en approche
	if moi == lui:
		return _dans_la_case(moi, _pres_de(_murs.serrer(heros, float(chasse["large_m"]) / 2.0)))
	var route := _murs.trajet(moi, lui, true)
	if route.size() < 2:
		# Un mur rentre encore sous terre, ou le héros est dans la case de la tour : il attend
		# au milieu de sa case, le temps que la route s'ouvre.
		a_une_route = _murs.trajet(moi, lui).size() >= 2
		return _murs.milieu(moi)
	return _dans_la_case(moi, _murs.milieu(route[1]), route[1])


# Il garde le héros sous lui : arrivé assez près, il ne bouge plus.
func _pres_de(point: Vector2) -> Vector2:
	return _ici if point.distance_to(_ici) <= float(reglages["marche"]["loin_m"]) else point


# Dans une case à piliers, on ne coupe pas les coins : d'abord le milieu, puis l'axe.
func _dans_la_case(case: int, vers: Vector2, suivante := -1) -> Vector2:
	if _murs.salle(case) != "" and (suivante < 0 or _murs.salle(suivante) == _murs.salle(case)):
		return vers
	var milieu := _murs.milieu(case)
	var a := _ici - milieu
	var b := vers - milieu
	if absf(a.y) <= DROIT and absf(b.y) <= DROIT or absf(a.x) <= DROIT and absf(b.x) <= DROIT:
		return vers
	return milieu


func _porte_de_la_mer() -> int:
	@warning_ignore("integer_division")
	return _murs.case_en(_murs.large / 2, 0)


func _au_nord(point: Vector2) -> bool:
	return point.y < -_murs.long * _murs.pas / 2.0


func _sur_le_parvis(point: Vector2) -> Vector2:
	var p: Array = chasse["parvis"]
	return Vector2(clampf(point.x, float(p[0]), float(p[2])), clampf(point.y, float(p[1]), float(p[3])))


func _case_la_plus_proche(point: Vector2) -> int:
	var demi := Vector2(_murs.large, _murs.long) * _murs.pas / 2.0 - Vector2.ONE * 0.5
	var dedans := point.clamp(-demi, demi)
	return _murs.case_de(dedans.x, dedans.y)


# Rien ne barre entre ces deux points : dans l'enclos, sur le parvis, ou par la porte de la mer.
func _libre(de: Vector2, vers: Vector2) -> bool:
	var a := _murs.case_de(de.x, de.y)
	var b := _murs.case_de(vers.x, vers.y)
	if a < 0 and b < 0:
		return _au_nord(de) == _au_nord(vers)
	if a < 0 or b < 0:
		var dehors := de if a < 0 else vers
		return (b if a < 0 else a) == _porte_de_la_mer() and _au_nord(dehors) and absf(dehors.x) < _murs.pas / 2.0 - _murs.epais
	return _murs.libre_entre(de, vers)


# --- Ses pas -------------------------------------------------------------------------------

# Le pied resté en arrière passe devant l'autre ; trop tourné, il pivote d'abord sur place.
func _un_pas_de_plus() -> void:
	var vers := _but - _ici
	var arrive := vers.length() <= ARRIVE
	var regarde := _face - _ici if arrive else vers
	if regarde.length() < 0.5:
		return
	var ecart := angle_difference(_cap_vers, regarde.angle())
	var demi := float(reglages["corps"]["ecart_m"]) / 2.0
	if absf(ecart) > deg_to_rad(float(chasse["pivot_deg"])):
		var tour := deg_to_rad(float(chasse["pivot_pas_deg"]))
		_cap_vers = wrapf(_cap_vers + clampf(ecart, -tour, tour), -PI, PI)
		var lequel := 1 - _dernier_pied
		var cote := Vector2.from_angle(_cap_vers).orthogonal() * demi
		_partir_du_pied(lequel, _ici + (-cote if lequel == 0 else cote), float(chasse["pivot_s"]))
		return
	_cap_vers = regarde.angle()
	if arrive:
		return
	var sens := vers.normalized()
	var cote := sens.orthogonal() * demi
	var avance := [(_pieds[0] - _ici).dot(sens), (_pieds[1] - _ici).dot(sens)]
	var lequel := 1 - _dernier_pied if is_equal_approx(avance[0], avance[1]) else (0 if avance[0] < avance[1] else 1)
	var le_long := minf(avance[1 - lequel] + float(reglages["corps"]["pas_m"]), 2.0 * vers.length() - avance[1 - lequel])
	var pose := _ici + sens * le_long + (-cote if lequel == 0 else cote)
	if pose.distance_to(_pieds[lequel]) < 0.3:
		return
	_partir_du_pied(lequel, pose, float(reglages["corps"]["pas_s"]) / _allure())


func _partir_du_pied(lequel: int, pose: Vector2, duree: float) -> void:
	_pas = lequel
	_pas_de = _pieds[lequel]
	_pas_vers = pose
	_pas_t = 0.0
	_pas_duree = maxf(duree, 0.1)


func _avancer_le_pas(delta: float) -> void:
	if _pas < 0:
		return
	_pas_t += delta / _pas_duree
	var t := minf(_pas_t, 1.0)
	_pieds[_pas] = _pas_de.lerp(_pas_vers, smoothstep(0.0, 1.0, t))
	_levee[_pas] = sin(t * PI) * float(reglages["corps"]["leve_m"])
	if t >= 1.0:
		_levee[_pas] = 0.0
		_dernier_pied = _pas
		_pas = -1
		_pied_pose(_pieds[_dernier_pied])
	_ici = (_pieds[0] + _pieds[1]) / 2.0


# On l'entend et on le sent venir : le pas sonne là où il tombe, l'écran tremble selon la distance.
func _pied_pose(ou: Vector2) -> void:
	_compter("pas")
	var fiche: Dictionary = chasse["pas"]
	var pres := clampf(1.0 - _plan(_heros).distance_to(ou) / float(fiche["portee_m"]), 0.0, 1.0)
	if pres > 0.0:
		SecousseCamera.secouer(get_tree(), float(fiche["secousse_m"]) * pres * pres)
	get_node("/root/Sons").jouer(str(fiche["son"]), _monde.to_global(_sol(ou)))


# Un mur vient de sortir sur sa route : le pied en l'air ne se pose pas de l'autre côté.
func _sur_murs(_combien: int) -> void:
	_avant_route = 0.0
	if _pas >= 0 and etat == Etat.MARCHE and not _libre(_ici, _pas_vers):
		_pas_vers = _pas_de
		_noter("un mur sort devant lui : il repose le pied et change de route")


# Plus vite à chaque fois qu'il se relève, si la colère est allumée (elle ne l'est pas).
func _allure() -> float:
	var colere: Dictionary = chasse["colere"]
	return 1.0 + float(colere["allure_par_releve"]) * releves if colere["allumee"] else 1.0


# --- Ses coups -----------------------------------------------------------------------------

func _choisir(heros: Vector2, loin: float) -> void:
	var coups := _coups()
	var a := reglages["attaques"] as Dictionary
	if "rocher" in coups and loin > float(reglages["marche"]["rocher_m"]) and _voit and _reposee("rocher"):
		_lancer("rocher")
	elif not _libre(_ici, heros):
		return
	elif "brulant" in coups and _reposee("brulant") and loin < float(a["brulant"]["rayon_m"]) and tirage.randf() < 0.5:
		_lancer("brulant")
	elif "balayage" in coups and _reposee("balayage") and loin < float(a["balayage"]["rayon_m"]) - 1.0 and tirage.randf() < 0.45:
		_lancer("balayage")
	elif "main" in coups and _reposee("main") and _devant(heros) and loin > 3.0 and tirage.randf() < 0.4:
		_lancer("main")
	elif "ecrasement" in coups and loin < float(reglages["marche"]["loin_m"]) + 3.0:
		_lancer("ecrasement")


func _coups() -> Array:
	var coups: Array = (chasse["coups"] as Array).duplicate()
	var colere: Dictionary = chasse["colere"]
	if colere["allumee"]:
		for k in mini(releves, (colere["coups_par_releve"] as Array).size()):
			coups.append_array(colere["coups_par_releve"][k])
	return coups


# Le pied qui écrase suit le héros là où rien ne les sépare, jamais à travers un mur.
func _dans_le_parvis(point: Vector2) -> Vector2:
	if _murs.case_de(point.x, point.y) < 0:
		return _sur_le_parvis(point) if _libre(_ici, point) else _vise
	return _murs.serrer(point, 1.0) if _libre(_ici, point) else _vise


# Derrière un mur, le héros est à l'abri de ses coups.
func _heros_sous_le_coup() -> Vector2:
	var heros := _plan(_heros)
	if attaque != "rocher" and not _libre(_ici, heros):
		_evite = "à l'abri d'un mur"
		return Vector2.INF
	return heros


func _ouvrir_le_talon(_lequel: int, _pourquoi: String) -> void:
	pass  # plus de talon : ses coups n'ouvrent rien


func _sur_coup_recu(_degats: int) -> void:
	_compter("coups reçus")


func _sur_pv(pv: int, _pv_max: int) -> void:
	barre.actualiser(pv)  # plus de phases : il meurt quand sa vie est vide


# --- Le rocher, que les murs arrêtent ---------------------------------------------------------

# Vrai si rien ne se dresse entre ses yeux et le héros.
func _voit_le_heros() -> bool:
	var de := _monde.to_global(_sol(_ici) + Vector3.UP * float(chasse["rocher"]["yeux_m"]))
	return _premier_obstacle(de, _heros.global_position + Vector3.UP).is_empty()


func _premier_obstacle(de: Vector3, vers: Vector3) -> Dictionary:
	var rayon := PhysicsRayQueryParameters3D.create(de, vers, Calques.DECOR)
	rayon.exclude = [_heros.get_rid()]
	return _heros.get_world_3d().direct_space_state.intersect_ray(rayon)


func _jeter_un_rocher() -> void:
	super()
	var fiche: Dictionary = reglages["attaques"]["rocher"]
	var arrivee := _sol(_vise)
	var touche := _premier_obstacle(_monde.to_global(_rocher_de), _monde.to_global(arrivee + Vector3.UP * 0.6))
	_rocher_arrete = not touche.is_empty() and _monde.to_local(touche["position"]).distance_to(arrivee) > float(fiche["rayon_m"])
	_rocher_vers = _monde.to_local(touche["position"]) if _rocher_arrete else arrivee
	_vol_s = float(fiche["vol_s"]) * maxf(_rocher_de.distance_to(_rocher_vers) / maxf(_rocher_de.distance_to(arrivee), 0.1), 0.15)
	if _rocher_arrete:
		_effacer_l_annonce()  # rien ne tombera aux pieds du héros


func _frapper(delta: float) -> void:
	if attaque != "rocher":
		super(delta)
		return
	var part := clampf(_temps / _vol_s, 0.0, 1.0)
	if is_instance_valid(_rocher):
		_rocher.position = _rocher_de.lerp(_rocher_vers, part) + Vector3.UP * sin(part * PI) * float(chasse["rocher"]["cloche_m"])
	if is_instance_valid(_effet):
		_effet.suivre(part)
	if part < 1.0:
		return
	if _rocher_arrete:
		_rocher_sur_un_mur()
	else:
		_coup()


func _rocher_sur_un_mur() -> void:
	_compter("rocher arrêté")
	_evite = "un mur l'arrête"
	Poussiere.souffler(_monde, _rocher_vers, Vector3(1.2, 1.2, 1.2), 18, 2.2)
	get_node("/root/Sons").jouer("rocher_casse", _monde.to_global(_rocher_vers))
	_jeter_le_rocher()
	_noter("le rocher se brise sur un mur, en (%.1f, %.1f)" % [_rocher_vers.x, _rocher_vers.z])
	_clore(false)
	_duree = float(reglages["attaques"]["rocher"]["reprise_s"])
	_passer(Etat.REPRISE)


# --- À genoux --------------------------------------------------------------------------------

## Un piège l'a pris : à genoux « genoux_s » secondes, ses coups comptent en entier. Faux s'il
## ne peut pas tomber maintenant (au repos, déjà à genoux, mort).
func mettre_a_genoux(pourquoi: String) -> bool:
	if etat in [Etat.ATTEND, Etat.EVEIL, Etat.GENOU, Etat.MORT]:
		return false
	_effacer_l_annonce()
	if attaque != "":
		_clore(false)
	_jeter_le_rocher()
	_pas = -1
	_levee = [0.0, 0.0]
	_ici = (_pieds[0] + _pieds[1]) / 2.0
	_duree = float(chasse["genoux_s"])
	_compter("genoux")
	_passer(Etat.GENOU)
	signe.global_position = corps.bassin
	signe.ouvrir()
	_battement = 0.0
	SecousseCamera.secouer(get_tree(), 0.4)
	_noter("%s : il tombe à genoux, %.0f s ; les coups comptent en entier" % [pourquoi, _duree])
	_dire(str(pieges.reglages["textes"]["sous_talos"]), 4.0)
	decouvert.emit("genoux")
	a_genoux.emit(pourquoi)
	return true


func _se_relever() -> void:
	releves += 1
	corps.genoux = 0.0
	signe.fermer()
	_blanchir(0.0)
	_avant_coup = 0.6
	_avant_route = 0.0
	_cap_vers = _cap
	_passer(Etat.MARCHE)
	_noter("il se relève (%d), à %d %% de vie%s" % [releves, roundi(_part_de_vie() * 100.0),
		" ; sa colère monte" if chasse["colere"]["allumee"] else ""])
	_dire(str(pieges.reglages["textes"]["releve"]), 5.0)
	releve.emit()


# Le signe commun « frappe maintenant » est blanc : le bronze provisoire bat avec lui.
func _blanchir(part: float) -> void:
	var bronze: Variant = corps.get("_bronze")
	if bronze is StandardMaterial3D:
		(bronze as StandardMaterial3D).emission = BLANC * part * 0.9


func _refroidir(delta: float) -> void:
	if etat != Etat.GENOU:
		super(delta)


func _mourir() -> void:
	super()
	_finir_la_chasse()
