extends "res://outils/pilote_combats/commun.gd"
## =============================================================================
## 08_le_chien_de_la_porte.gd — Quête 8 : Garm et sa chaîne, pour le pilote de l'alpha
## =============================================================================
## « garm » : l'arche ouverte devant les ruines (scripts/histoire/acte2a/aux_ruines.gd) mène à
## sa cour, un monde posé loin sur la même carte (passage_monde.gd). Il y marche (A, D, W).
## Là, la façon « tours » du pilote de son test (scripts/mondes/garm/pilote_garm.gd), refaite
## avec les touches seulement : il tourne autour d'un fût dans le sens qui enroule la chaîne,
## Garm derrière lui ; elle se raccourcit et l'étrangle : c'est là qu'on le blesse (clic droit
## sur lui, le tir part seul ; la touche 1). Ce qu'il voit et à quoi il répond, après le temps
## d'un joueur (0,35 s) : la zone d'un bond, d'une griffe ou d'une pierre qui tombe (il en sort
## de côté, l'esquive de la barre si elle est prête), la morsure (le blocage de la barre), la
## chaîne qui fauche (Espace), la glace qui tombe (il s'en va).
## Marcher : W, S, Q et E seuls ou deux à deux, sans tourner (commun.gd, aller_dans) ; A et D
## le gardent tourné vers Garm, pour que le tir parte.
## « ombres » : Garm à terre, il repasse le portail de retour, puis le pilote commun reprend.

const VilleAntique := preload("res://scripts/mondes/garm/ville_antique.gd")
const REACTION := 0.35
const TOUR_M := 4.5
const ATTEND_A_M := 17.0
const DE_JUSTESSE := 0.8
const ARCHE_S := 90.0

var _cour: Node3D
var _garm: Node3D
var _etat := -1
var _vu_a := 0.0
var _sortie := Vector3.INF
var _sens := 1.0
var _pierre := -1
var _ecart_avant := 0.0
var _tour_m := TOUR_M
var _saut := false
var _image := 0


func debut(p, etape: Dictionary) -> bool:
	au_but = false
	match str(etape.get("id", "")):
		"enchanter":
			# Une chose sur le chemin (en_chemin.gd) qui ne retient pas l'histoire : laissée dès que
			# le héros est « à la suite » (« depasse » de la fiche, vers les ruines). Comme un joueur
			# pressé, il va droit aux ruines.
			return _aux_ruines(p, {}, 15.0, "la rune de Mélusine laissée : droit aux ruines")
		"ruines":
			# Fait à « rayon_m » du milieu des ruines (aux_ruines.gd, « arriver ») ; les morts qui
			# grattent la porte se retournent : il les combat.
			return _aux_ruines(p, etape, float(etape.get("rayon_m", 20.0)) * 0.6, "les ruines sous la neige")
		"garm":
			if _la_cour(p) == null:
				var arche := _arche(p)
				if arche == null:
					p._noter("Garm : ni cour ni arche ouverte à portée, le pilote commun joue l'étape")
					return false
				await _traverser(p, arche, "l'arche des ruines")
			_cour = _la_cour(p)
			if _cour == null:
				p._noter("Garm : l'arche passée, toujours pas de cour (héros en %s)" % p._arrondi(p._joueur.global_position))
				return false
			_garm = _cour.combat.garm
			_tour_m = float(_garm.regles["pierre_m"]) + TOUR_M
			viser(p, _garm, "Garm, %s, à %.0f m" % [_garm.Garm.keys()[_garm.fait_quoi], distance(p, _garm)])
			return true
		"ombres":
			var cour := _la_cour(p)
			if cour != null and distance(p, cour) < 200.0:
				var retour := _portail_de_retour(p, cour)
				var depuis: float = p._temps
				while retour != null and bool(retour.get("verrouille")) and p._temps - depuis < 30.0:
					await attendre(p, 0.5)  # le combat gagné, il s'allume
				if retour != null:
					await _traverser(p, retour, "le portail de retour de la cour")
				else:
					p._noter("Garm : pas de portail de retour allumé dans la cour (retour permis : %s)" % cour.retour_permis())
			# La nuit tombe à « approche_m » des ruines (aux_ruines.gd, « nuit ») : il y va et regarde.
			return _aux_ruines(p, etape, float(etape.get("approche_m", 30.0)) * 0.5, "la porte des ruines, la nuit des ombres")
	return false


func _aux_ruines(p, etape: Dictionary, rayon: float, pourquoi: String) -> bool:
	var ruines := noeud_au_script(p, "acte2a/ruines_sous_la_neige.gd")
	var point := Vector3.INF
	if etape.get("lieu") is Array:
		point = Vector3(float(etape["lieu"][0]), 0.0, float(etape["lieu"][2]))
	if ruines == null and point == Vector3.INF:
		p._noter("ruines : ni ruines sur la carte ni point dans la fiche, le pilote commun joue l'étape")
		return false
	aller_au_but(p, ruines, point, rayon, pourquoi)
	return true


func image(p, _etape: Dictionary) -> bool:
	battement(p, "le combat de l'étape")
	if au_but:
		return tenir_le_but(p)
	_image += 1
	if not is_instance_valid(_garm) or not heros_vivant(p):
		lacher(p)
		return false
	var lui := _garm
	if lui.fait_quoi == lui.Garm.TOMBE:
		lacher(p)
		return false
	_pv_min = mini(_pv_min, vie(p))
	if _saut and p._joueur.is_on_floor() and p._temps - _vu_a > 0.2:
		_saut = false
		p._touche(KEY_SPACE, false)
	if lui.fait_quoi != _etat:
		_etat = lui.fait_quoi
		if _etat != lui.Garm.BOND:
			_vu_a = p._temps
			_sortie = Vector3.INF
		_ecart_avant = 0.0
	# Toujours tourné vers lui : le tir part seul quand il est engagé et à portée.
	p._orienter(lui.global_position - p._joueur.global_position)
	_engager(p, lui)
	if lui.fait_quoi == lui.Garm.DORT:
		_vers(p, lui.global_position)
		return true
	var vu: bool = p._temps - _vu_a >= REACTION
	if vu and lui.fait_quoi in [lui.Garm.RAMASSE, lui.Garm.BOND, lui.Garm.CHUTE, lui.Garm.GRIFFE] and _sortir_de_la_zone(p, lui):
		return true
	if _sortir_de_la_glace(p):
		return true
	if lui.fait_quoi == lui.Garm.MORD and vu:
		_bloquer(p)
		aller_dans(p, Vector3.ZERO)
		return true
	if lui.fait_quoi == lui.Garm.FAUCHE:
		_sauter_la_chaine(p, lui)
	if lui.part_qui_passe() >= 1.0:
		_tirer(p, lui)
	else:
		_tourner(p, lui)
	return true


func fin(p, _etape: Dictionary) -> void:
	lacher(p)
	if au_but:
		p._noter("ruines, au but : %s" % chiffres(p))
		return
	var dit := "Garm %s ; %s ; fait : %s" % ["à terre" if is_instance_valid(_garm) and _garm.fait_quoi == _garm.Garm.TOMBE else "debout",
		chiffres(p), JSON.stringify(_faits)]
	if is_instance_valid(_cour) and _cour.combat != null:
		dit += " ; combat : %s" % _cour.combat.resume()
	p._noter("Garm : " + dit)


# --- Ce qu'il fait -------------------------------------------------------------------


## Engagé (clic droit sur lui) : le tir part seul. Reclique toutes les 2 s s'il ne l'est plus.
func _engager(p, lui: Node3D) -> void:
	var t: float = p._temps
	if t - _clic_a <= CLIC_S or _engagee(p):
		return
	_clic_a = t
	_clics += 1
	var ecran: Vector3 = lui.global_position + Vector3.UP * 2.0
	if not p._camera.is_position_behind(ecran):
		p._clic(p._camera.unproject_position(ecran), MOUSE_BUTTON_RIGHT)


## Étranglé ou à découvert : il s'arrête à portée et tire (1 de temps en temps).
func _tirer(p, lui: Node3D) -> void:
	var loin: float = lui.distance_bord(p._joueur.global_position)
	if loin > portee(p) * 0.8:
		_vers(p, _autour_des_pierres(p, lui.global_position))
	else:
		aller_dans(p, Vector3.ZERO)
	if not attaquer_de_la_barre(p) and p._temps - _un_a > TOUCHE_1_S:
		_un_a = p._temps
		p._appuyer(KEY_1)


# Il prend la pierre que la chaîne touche déjà, sinon la plus proche ; il en fait le tour
# dans le sens qui enroule, le chien derrière lui (pilote_garm.gd, _tourner).
func _tourner(p, lui: Node3D) -> void:
	var heros: Vector3 = p._joueur.global_position
	if lui.fait_quoi == lui.Garm.SECOUE:
		_vers(p, _autour_des_pierres(p, lui.global_position))
		return
	if not lui.ficelle.contacts.is_empty() and _a_plat(lui.global_position - heros).length() > _attend_a(lui):
		aller_dans(p, Vector3.ZERO)  # semé de trop loin : il l'attend
		return
	var ficelle: RefCounted = lui.ficelle
	var ici := Vector2(heros.x, heros.z)
	if not ficelle.contacts.is_empty():
		if _pierre != ficelle.derniere():
			_compter("tour")
		_pierre = ficelle.derniere()
		_sens = ficelle.contacts.back().sens
	elif not ficelle.pierres.has(_pierre):
		_pierre = -1
		for i: int in ficelle.pierres:
			if _pierre < 0 or ici.distance_to(ficelle.pierres[i]) < ici.distance_to(ficelle.pierres[_pierre]):
				_pierre = i
		_sens = 1.0 if (_image / 60) % 2 == 0 else -1.0
	if _pierre < 0:
		_vers(p, lui.global_position)
		return
	var centre: Vector2 = ficelle.pierres[_pierre]
	var ecart := ici - centre
	var loin := ecart.length()
	var devant := ecart.normalized().rotated(_sens * (0.7 if loin < _tour_m + 2.0 else acos(clampf(_tour_m / loin, 0.0, 1.0)))) * _tour_m
	_vers(p, Vector3(centre.x + devant.x, heros.y, centre.y + devant.y))


func _attend_a(lui: Node3D) -> float:
	return minf(ATTEND_A_M, float(lui.regles["phases"][lui._phase].get("se_deroule_a_m", INF)) - DE_JUSTESSE)


func _mal_place(point: Vector3) -> bool:
	return _a_plat(point - _cour.global_position).length() > minf(VilleAntique.DEMI.x, VilleAntique.DEMI.y) + 2.0 \
		or _garm.ficelle.pierres.values().any(func(centre: Vector2) -> bool: return centre.distance_to(Vector2(point.x, point.z)) < _garm.ficelle.rayon + 1.0)


## La zone annoncée (bond, griffe, pierre qui tombe) contient-elle ce point ? La règle de
## garm.gd (_est_dans_la_zone), lue pour un point au lieu du héros.
func _dans_la_zone(lui: Node3D, point: Vector3) -> bool:
	var coup: Dictionary = lui.coup
	if coup.is_empty() or not lui.fait_quoi in [lui.Garm.RAMASSE, lui.Garm.BOND, lui.Garm.CHUTE, lui.Garm.GRIFFE]:
		return false
	var pied: Vector3 = lui._pied
	var sens: Vector3 = lui._sens
	var vers := (point - pied) * Vector3(1, 0, 1)
	if coup["forme"] == "cone":
		return vers.length() <= float(coup["portee_m"]) + 0.3 and absf(point.y - pied.y) < 2.2 \
			and (vers.length() < 0.8 or rad_to_deg(sens.angle_to(vers)) <= float(coup["demi_angle_deg"]) + 4.0)
	var long := vers.dot(sens)
	var bord := 0.0 if lui.fait_quoi == lui.Garm.CHUTE else 0.5
	return long >= -bord and long <= float(coup["portee_m"]) + bord \
		and absf(vers.dot(sens.cross(Vector3.UP))) <= float(coup["largeur_m"]) / 2.0 and absf(point.y - pied.y) < 2.2


func _sortir_de_la_zone(p, lui: Node3D) -> bool:
	var heros: Vector3 = p._joueur.global_position
	if not _dans_la_zone(lui, heros):
		if _sortie == Vector3.INF:
			return false
		aller_dans(p, Vector3.ZERO)  # dehors : il s'arrête au bord
		return true
	var coup: Dictionary = lui.coup
	var sens: Vector3 = lui._sens
	var pied: Vector3 = lui._pied
	if _sortie == Vector3.INF:
		_compter("esquive")
		if coup["forme"] == "cone" and float(coup["portee_m"]) > 6.0 and float(coup["demi_angle_deg"]) < 30.0:
			var cote: Vector3 = sens.cross(Vector3.UP)
			var ecart: float = (heros - pied).dot(cote)
			var bord := _a_plat(heros - pied).length() * tan(deg_to_rad(float(coup["demi_angle_deg"]))) + 1.5
			_sortie = heros + cote * ((bord if ecart >= 0.0 else -bord) - ecart)
			if _mal_place(_sortie):
				_sortie = heros + cote * ((-bord if ecart >= 0.0 else bord) - ecart)
		elif coup["forme"] == "cone":
			var ecart := _a_plat(heros - pied)
			var dos: Vector3 = ecart.normalized() if ecart.length() > 0.3 else sens
			_sortie = heros + dos * (float(coup["portee_m"]) + 1.2 - ecart.length())
			if _mal_place(_sortie):
				_sortie = heros + sens.cross(Vector3.UP) * 3.5
		else:
			var cote: Vector3 = sens.cross(Vector3.UP)
			var ecart: float = (heros - pied).dot(cote)
			var bord: float = float(coup["largeur_m"]) / 2.0 + 1.2
			_sortie = heros + cote * ((bord if ecart >= 0.0 else -bord) - ecart)
			if _mal_place(_sortie):
				_sortie = heros + cote * ((-bord if ecart >= 0.0 else bord) - ecart)
	aller_dans(p, _sortie - heros)
	if float(lui._reste) < 0.3:
		barre(p, ["dash", "roulade"], "esquive de la barre")
	return true


func _sortir_de_la_glace(p) -> bool:
	var heros: Vector3 = p._joueur.global_position
	for bloc: Node3D in p.get_nodes_in_group("blocs_de_garm"):
		var ecart := _a_plat(heros - bloc.global_position)
		if float(bloc._temps) < REACTION or ecart.length() > float(bloc.rayon()) + 0.4:
			continue
		var cap: float = float(p._joueur.get("cap"))
		aller_dans(p, ecart if ecart.length() > 0.3 else Vector3(sin(cap), 0.0, cos(cap)))
		return true
	return false


func _sauter_la_chaine(p, lui: Node3D) -> void:
	var ecart: float = absf(lui._angle_du_heros())
	var vite := (_ecart_avant - ecart) * 60.0
	_ecart_avant = ecart
	if vite <= 0.0:
		return
	if ecart / vite < 0.3 and p._joueur.is_on_floor() and not _saut:
		_saut = true
		_compter("saut")
		p._touche(KEY_SPACE, true)


func _bloquer(p) -> void:
	var combat: Node = p._joueur.get_node("CombatJoueur")
	if combat.bouclier_leve():
		return
	if barre(p, ["blocage"], "morsure"):
		_compter("blocage")


func _autour_des_pierres(p, point: Vector3) -> Vector3:
	var heros: Vector3 = p._joueur.global_position
	var ici := Vector2(heros.x, heros.z)
	var la := Vector2(point.x, point.z)
	for centre: Vector2 in _garm.ficelle.pierres.values():
		var proche := Geometry2D.get_closest_point_to_segment(centre, ici, la)
		var rayon: float = _garm.ficelle.rayon
		if proche.distance_to(centre) > rayon + 0.5 or proche.distance_to(ici) < 0.05:
			continue
		var cote := (proche - centre).normalized() if proche.distance_to(centre) > 0.05 else (la - ici).normalized().orthogonal()
		var bord := centre + cote * (rayon + 1.5)
		return Vector3(bord.x, point.y, bord.y)
	return point


func _vers(p, point: Vector3) -> void:
	aller_dans(p, point - p._joueur.global_position)


static func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# --- Entrer, sortir -------------------------------------------------------------------

func _la_cour(p) -> Node3D:
	return noeud_au_script(p, "mondes/garm/cour_de_garm.gd")


## L'arche des ruines, celle que l'étape a ouverte (aux_ruines.gd).
func _arche(p) -> Node3D:
	var etape := noeud_du_script(p, "histoire/acte2a/aux_ruines.gd")
	var arche: Variant = etape.get("_arche") if etape != null else null
	if is_instance_valid(arche) and arche is Node3D and (arche as Node3D).is_inside_tree():
		return arche
	return null


## Le portail de retour du monde où il est (passage_monde.gd, « portail »).
func _portail_de_retour(p, _cour_ici: Node3D) -> Node3D:
	var passage := noeud_du_script(p, "mondes/passage_monde.gd")
	var portail: Variant = passage.get("portail") if passage != null else null
	return portail if is_instance_valid(portail) and portail is Node3D else null


## À pied jusque dans [param passage] (A, D, W), jusqu'à ce qu'il ait traversé (signal
## « traverse ») ou ARCHE_S secondes.
func _traverser(p, passage: Node3D, nom: String) -> void:
	var passe := [false]
	var sur_passage := func(_joueur: Node3D) -> void: passe[0] = true
	passage.traverse.connect(sur_passage, CONNECT_ONE_SHOT)
	var depuis: float = p._temps
	var de: Vector3 = p._joueur.global_position
	p._noter("Garm : il va à %s, à %.0f m" % [nom, distance(p, passage)])
	while not passe[0] and is_instance_valid(passage) and heros_vivant(p) and p._temps - depuis < ARCHE_S:
		var vers: Vector3 = passage.global_position - p._joueur.global_position
		p._orienter(vers)
		tenir(p, KEY_W, true)
		await p.physics_frame
	lacher(p)
	if is_instance_valid(passage) and passage.traverse.is_connected(sur_passage):
		passage.traverse.disconnect(sur_passage)
	for i in 120:  # le voile, puis l'autre monde
		await p.physics_frame
	p._noter("Garm : %s %s en %d s ; héros de %s à %s" % [nom, "traversé" if passe[0] else "PAS traversé", roundi(p._temps - depuis),
		p._arrondi(de), p._arrondi(p._joueur.global_position)])
